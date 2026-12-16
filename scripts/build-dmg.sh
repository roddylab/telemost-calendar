#!/usr/bin/env bash
# Собирает «Интеграция Яндекс Телемост в календарь MacOS» в DMG: build/release/TelemostCalendar.dmg.
#
# Выпуск (так его запускает .github/workflows/release.yml), нужен сертификат Developer ID Application:
#   VERSION=1.2.0 BUILD_NUMBER=42 scripts/build-dmg.sh
# Без профилей Developer ID токен хранится в файле в контейнере группы приложений. С профилями
# он хранится в общей Связке ключей:
#   APP_PROFILE="…" EXTENSION_PROFILE="…" scripts/build-dmg.sh
#
# Проверки без Developer ID:
#   scripts/build-dmg.sh --local   подпись Apple Development, запускается только на своём Mac
#   scripts/build-dmg.sh --adhoc   подпись ad-hoc, проверка сборки в CI без секретов
#
# Нужны Xcode и dmgbuild (pipx install dmgbuild).
#
# Переменные окружения:
#   VERSION            версия (по умолчанию MARKETING_VERSION из Config/Shared.xcconfig)
#   BUILD_NUMBER       номер сборки (по умолчанию 1)
#   SIGN_IDENTITY      сертификат (по умолчанию "Developer ID Application")
#   APP_PROFILE        имя профиля Developer ID приложения (необязательно)
#   EXTENSION_PROFILE  имя профиля Developer ID расширения (необязательно)
#   TEAM_ID            команда (по умолчанию DEVELOPMENT_TEAM из Config/Shared.xcconfig)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

MODE=release
case "${1:-}" in
  --local) MODE=local ;;
  --adhoc) MODE=adhoc ;;
  "") ;;
  *) echo "Неизвестный параметр: $1" >&2; exit 2 ;;
esac

setting() { grep -E "^$1 *=" Config/Shared.xcconfig | head -1 | sed -E 's/^[^=]+= *//'; }

VERSION="${VERSION:-$(setting MARKETING_VERSION)}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
TEAM_ID="${TEAM_ID:-$(setting DEVELOPMENT_TEAM)}"
BUNDLE_ID_BASE="$(setting BUNDLE_ID_BASE)"
OUT="$ROOT/build/release"
# Имя бандла: PRODUCT_NAME приложения в project.yml.
APP_NAME="Интеграция Яндекс Телемост в календарь MacOS"
ARCHIVE="$OUT/TelemostCalendar.xcarchive"
EXPORT="$OUT/export"
DMG="$OUT/TelemostCalendar.dmg"
VERSION_SETTINGS=(MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER")

rm -rf "$OUT"
mkdir -p "$EXPORT"

echo "==> Версия $VERSION ($BUILD_NUMBER), команда $TEAM_ID, режим $MODE"

case $MODE in
local)
  SIGN_IDENTITY="${SIGN_IDENTITY:-Apple Development}"
  xcodebuild build \
    -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release \
    -derivedDataPath "$OUT/DerivedData" -quiet "${VERSION_SETTINGS[@]}"
  cp -R "$OUT/DerivedData/Build/Products/Release/$APP_NAME.app" "$EXPORT/"
  ;;

adhoc)
  SIGN_IDENTITY="-"
  xcodebuild build \
    -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release \
    -derivedDataPath "$OUT/DerivedData" -quiet "${VERSION_SETTINGS[@]}" \
    DEVELOPMENT_TEAM="$TEAM_ID" TM_KEYCHAIN_SHARING=NO CODE_SIGN_IDENTITY=-
  cp -R "$OUT/DerivedData/Build/Products/Release/$APP_NAME.app" "$EXPORT/"
  ;;

release)
  SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
  if [[ -n "${APP_PROFILE:-}" && -n "${EXTENSION_PROFILE:-}" ]]; then
    KEYCHAIN_SHARING=YES
    echo "==> Профили Developer ID есть: токен в общей Связке ключей"
  else
    KEYCHAIN_SHARING=NO APP_PROFILE="" EXTENSION_PROFILE=""
    echo "==> Профилей нет: токен в файле в контейнере группы приложений"
  fi

  echo "==> Архив"
  xcodebuild archive \
    -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release \
    -archivePath "$ARCHIVE" -quiet "${VERSION_SETTINGS[@]}" \
    DEVELOPMENT_TEAM="$TEAM_ID" TM_KEYCHAIN_SHARING="$KEYCHAIN_SHARING" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
    TM_APP_PROFILE="$APP_PROFILE" TM_EXTENSION_PROFILE="$EXTENSION_PROFILE" \
    OTHER_CODE_SIGN_FLAGS="--timestamp"

  if [[ $KEYCHAIN_SHARING == YES ]]; then
    echo "==> Экспорт с подписью Developer ID"
    cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>manual</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingCertificate</key><string>$SIGN_IDENTITY</string>
  <key>provisioningProfiles</key>
  <dict>
    <key>$BUNDLE_ID_BASE</key><string>$APP_PROFILE</string>
    <key>$BUNDLE_ID_BASE.conference</key><string>$EXTENSION_PROFILE</string>
  </dict>
</dict>
</plist>
PLIST
    xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT/ExportOptions.plist" \
      -exportPath "$EXPORT" -quiet
  else
    # Без профилей экспорт ничего не меняет: архив уже подписан нужным сертификатом
    # с hardened runtime и меткой времени, как того требует нотаризация.
    cp -R "$ARCHIVE/Products/Applications/$APP_NAME.app" "$EXPORT/"
  fi
  ;;
esac

APP="$EXPORT/$APP_NAME.app"
echo "==> Проверка подписи приложения"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -dvv "$APP" 2>&1 | grep -E '^(Authority|TeamIdentifier|Signature|Timestamp)=' || true
codesign -d --entitlements - "$APP/Contents/PlugIns/ConferenceExtension.appex" >/dev/null

echo "==> DMG"
DMGBUILD="${DMGBUILD:-$(command -v dmgbuild || true)}"
[[ -n "$DMGBUILD" ]] || { echo "Нужен dmgbuild: pipx install dmgbuild (или pip3 install dmgbuild)" >&2; exit 1; }
"$DMGBUILD" -s scripts/dmg/settings.py -D app="$APP" -D assets="$ROOT/scripts/dmg" "$APP_NAME" "$DMG"
if [[ $MODE != adhoc ]]; then
  codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
  codesign --verify --verbose=2 "$DMG"
fi

(cd "$OUT" && shasum -a 256 TelemostCalendar.dmg > TelemostCalendar.dmg.sha256)
echo "==> Готово: $DMG"
cat "$OUT/TelemostCalendar.dmg.sha256"

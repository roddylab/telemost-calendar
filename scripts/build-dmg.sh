#!/usr/bin/env bash
# Собирает «Телемост для Календаря» в подписанный DMG: build/release/TelemostCalendar.dmg.
#
# Релиз (так его запускает .github/workflows/release.yml):
#   VERSION=1.2.0 BUILD_NUMBER=42 \
#   APP_PROFILE="Telemost Calendar Developer ID" EXTENSION_PROFILE="Telemost Calendar Extension Developer ID" \
#   scripts/build-dmg.sh
#
# Нужны Xcode и dmgbuild (pipx install dmgbuild).
#
# Проверка на своём Mac без Developer ID: сборка Release, подписанная Apple Development,
# в том же DMG. Gatekeeper на другом Mac такой DMG не пропустит.
#   scripts/build-dmg.sh --local
#
# Переменные окружения:
#   VERSION            версия (по умолчанию MARKETING_VERSION из Config/Shared.xcconfig)
#   BUILD_NUMBER       номер сборки (по умолчанию 1)
#   SIGN_IDENTITY      сертификат (по умолчанию "Developer ID Application")
#   APP_PROFILE        имя профиля Developer ID приложения
#   EXTENSION_PROFILE  имя профиля Developer ID расширения
#   TEAM_ID            команда (по умолчанию DEVELOPMENT_TEAM из Config/Shared.xcconfig)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LOCAL=0
[[ "${1:-}" == "--local" ]] && LOCAL=1

setting() { grep -E "^$1 *=" Config/Shared.xcconfig | head -1 | sed -E 's/^[^=]+= *//'; }

VERSION="${VERSION:-$(setting MARKETING_VERSION)}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
TEAM_ID="${TEAM_ID:-$(setting DEVELOPMENT_TEAM)}"
BUNDLE_ID_BASE="$(setting BUNDLE_ID_BASE)"
OUT="$ROOT/build/release"
ARCHIVE="$OUT/TelemostCalendar.xcarchive"
EXPORT="$OUT/export"
DMG="$OUT/TelemostCalendar.dmg"

rm -rf "$OUT"
mkdir -p "$EXPORT"

echo "==> Версия $VERSION ($BUILD_NUMBER), команда $TEAM_ID"

if [[ $LOCAL == 1 ]]; then
  SIGN_IDENTITY="${SIGN_IDENTITY:-Apple Development}"
  xcodebuild build \
    -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release \
    -derivedDataPath "$OUT/DerivedData" \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" -quiet
  cp -R "$OUT/DerivedData/Build/Products/Release/TelemostCalendar.app" "$EXPORT/"
else
  SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
  : "${APP_PROFILE:?Укажите APP_PROFILE: имя профиля Developer ID приложения}"
  : "${EXTENSION_PROFILE:?Укажите EXTENSION_PROFILE: имя профиля Developer ID расширения}"

  echo "==> Архив"
  xcodebuild archive \
    -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release \
    -archivePath "$ARCHIVE" -quiet \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
    TM_APP_PROFILE="$APP_PROFILE" TM_EXTENSION_PROFILE="$EXTENSION_PROFILE" \
    OTHER_CODE_SIGN_FLAGS="--timestamp"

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
fi

APP="$EXPORT/TelemostCalendar.app"
echo "==> Проверка подписи приложения"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -d --entitlements - "$APP/Contents/PlugIns/ConferenceExtension.appex" >/dev/null

echo "==> DMG"
DMGBUILD="${DMGBUILD:-$(command -v dmgbuild || true)}"
[[ -n "$DMGBUILD" ]] || { echo "Нужен dmgbuild: pipx install dmgbuild (или pip3 install dmgbuild)" >&2; exit 1; }
"$DMGBUILD" -s scripts/dmg/settings.py -D app="$APP" -D assets="$ROOT/scripts/dmg" "Телемост для Календаря" "$DMG"
codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
codesign --verify --verbose=2 "$DMG"

(cd "$OUT" && shasum -a 256 TelemostCalendar.dmg > TelemostCalendar.dmg.sha256)
echo "==> Готово: $DMG"
cat "$OUT/TelemostCalendar.dmg.sha256"

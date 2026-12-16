#!/usr/bin/env bash
# Нотаризует и проверяет DMG: notarytool submit --wait, stapler staple, spctl.
#
#   ASC_KEY_ID=ABC123 ASC_ISSUER_ID=uuid ASC_KEY_PATH=~/.appstoreconnect/private_keys/AuthKey_ABC123.p8 \
#   scripts/notarize.sh build/release/TelemostCalendar.dmg
#
# Нужен ключ App Store Connect API (Users and Access → Integrations) с ролью Developer или выше.
set -euo pipefail

DMG="${1:-build/release/TelemostCalendar.dmg}"
: "${ASC_KEY_ID:?Укажите ASC_KEY_ID}"
: "${ASC_ISSUER_ID:?Укажите ASC_ISSUER_ID}"
: "${ASC_KEY_PATH:?Укажите ASC_KEY_PATH: путь к файлу .p8}"

echo "==> Отправка в нотаризацию: $DMG"
xcrun notarytool submit "$DMG" \
  --key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" \
  --wait --timeout 30m --output-format json | tee "$DMG.notarization.json"

STATUS=$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["status"])' "$DMG.notarization.json")
if [[ "$STATUS" != "Accepted" ]]; then
  ID=$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$DMG.notarization.json")
  echo "Нотаризация не прошла ($STATUS). Журнал:" >&2
  xcrun notarytool log "$ID" --key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" >&2 || true
  exit 1
fi

echo "==> Прикрепление билета"
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"

echo "==> Проверка Gatekeeper"
spctl -a -t open --context context:primary-signature -vv "$DMG"
MOUNT=$(mktemp -d)
hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT" "$DMG" >/dev/null
trap 'hdiutil detach "$MOUNT" -quiet || true' EXIT
APP=$(find "$MOUNT" -maxdepth 1 -name "*.app" -print -quit)
spctl -a -t exec -vv "$APP"

(cd "$(dirname "$DMG")" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
echo "==> Готово"

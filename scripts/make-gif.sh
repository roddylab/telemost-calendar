#!/usr/bin/env bash
# Делает docs/demo.gif из записи экрана для README.
#
# 1. Cmd+Shift+5, «Записать выбранную часть» вокруг окна Календаря. В кадре только
#    демонстрационный календарь, без настоящих имён и почт.
# 2. Новое событие → поле «Место или видеовызов» → «Яндекс Телемост» → ссылка → «Открыть».
# 3. scripts/make-gif.sh ~/Desktop/Запись\ экрана.mov
#
# Ширина 1440 пикселей (чётко на Retina), 15 кадров в секунду, палитра под кадр; файл до 8 МБ.
set -euo pipefail

INPUT="${1:?Укажите файл записи экрана (.mov)}"
OUTPUT="${2:-docs/demo.gif}"
WIDTH="${WIDTH:-1440}"
FPS="${FPS:-15}"
LIMIT=$((8 * 1024 * 1024))

command -v ffmpeg >/dev/null || { echo "Нужен ffmpeg: brew install ffmpeg" >&2; exit 1; }
PALETTE="$(mktemp -t palette).png"
trap 'rm -f "$PALETTE"' EXIT

make_gif() {
  local width="$1"
  local filters="fps=$FPS,scale=$width:-1:flags=lanczos"
  ffmpeg -loglevel error -y -i "$INPUT" -vf "$filters,palettegen=stats_mode=diff" "$PALETTE"
  ffmpeg -loglevel error -y -i "$INPUT" -i "$PALETTE" \
    -lavfi "$filters [x]; [x][1:v] paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" "$OUTPUT"
}

make_gif "$WIDTH"
SIZE=$(stat -f %z "$OUTPUT")
if (( SIZE > LIMIT )); then
  echo "GIF $((SIZE / 1024)) КБ больше 8 МБ, уменьшаю ширину до 1200"
  make_gif 1200
  SIZE=$(stat -f %z "$OUTPUT")
fi
echo "Готово: $OUTPUT, $((SIZE / 1024)) КБ"

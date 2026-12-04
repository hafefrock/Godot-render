#!/usr/bin/env bash
# Pemakaian: bash render.sh [adegan.json] [hasil.mp4]
# Variabel opsional:
#   SCENE_JSON kode scene (JSON) yang ditempel; kalau diisi, dipakai sebagai adegan
#   STORY      cerita; kalau diisi, adegan dibuat AI (butuh GEMINI_API_KEY)
#   NARRATION  "ya" untuk suara narasi (item dengan "narrate": true)
#   FPS, GODOT
set -euo pipefail

SCENE="${1:-res://scene.json}"
OUT="${2:-out.mp4}"
FPS="${FPS:-30}"
GODOT="${GODOT:-godot}"
NARRATION="${NARRATION:-tidak}"
STORY="${STORY:-}"
SCENE_JSON="${SCENE_JSON:-}"

rm -rf frames build
mkdir frames build

# 1. Adegan: dari kode yang ditempel, dari cerita (AI), atau dari file di repo.
if [ -n "$SCENE_JSON" ]; then
  SCENE_JSON="$SCENE_JSON" python3 - <<'PY'
import json, os, re, sys
raw = os.environ["SCENE_JSON"].strip()
# Buang pagar kode markdown (```json ... ```) bila ikut tersalin.
raw = re.sub(r"^```[a-zA-Z]*\s*", "", raw)
raw = re.sub(r"\s*```$", "", raw).strip()
try:
    data = json.loads(raw)
except Exception as e:
    sys.exit(f"Kode scene bukan JSON yang valid: {e}")
if not isinstance(data, dict) or not isinstance(data.get("items"), list):
    sys.exit('Kode scene harus berupa objek JSON yang punya daftar "items".')
with open("build/scene.json", "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False)
print(f"Kode scene valid: {len(data['items'])} item")
PY
  SCENE_FILE="build/scene.json"
elif [ -n "$STORY" ]; then
  python3 tools/make_scene.py "$STORY" build/scene.json
  SCENE_FILE="build/scene.json"
else
  SCENE_FILE="${SCENE#res://}"
fi
[ -f "$SCENE_FILE" ] || { echo "File adegan tidak ada: $SCENE_FILE"; exit 1; }

# 2. Waktu adegan. Item "narrate": true diberi waktu otomatis.
#    NARRATION=ya  -> ada suara (bila gagal, tetap jalan tanpa suara)
#    selain itu    -> tanpa suara, waktu diperkirakan dari panjang teks
AUDIO=""
if [ "$NARRATION" = "ya" ]; then export NARRATE_AUDIO=1; else export NARRATE_AUDIO=0; fi
python3 tools/narrate.py "$SCENE_FILE" build/scene_timed.json build/narration.wav
SCENE_FILE="build/scene_timed.json"
[ -f build/narration.wav ] && AUDIO="build/narration.wav"

# 3. Siapkan cache proyek (boleh gagal, tidak fatal).
"$GODOT" --headless --path . --import || true

# 4. Render lewat layar virtual, langsung ke satu file AVI (MJPEG).
xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path . \
  --rendering-driver opengl3 --audio-driver Dummy \
  --write-movie "$PWD/frames/out.avi" --fixed-fps "$FPS" \
  -- --scene="$PWD/$SCENE_FILE"

echo "Hasil Godot: $(ls -la frames/out.avi)"

# 5. Ubah AVI (MJPEG) jadi mp4 (H.264), dengan suara narasi bila ada.
#    Suara bawaan AVI dari Godot (hening) dibuang.
if [ -n "$AUDIO" ]; then
  ffmpeg -y -i frames/out.avi -i "$AUDIO" -map 0:v:0 -map 1:a:0 \
    -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -c:a aac -b:a 160k \
    -af apad -shortest -movflags +faststart "$OUT"
else
  ffmpeg -y -i frames/out.avi -an \
    -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p \
    -movflags +faststart "$OUT"
fi

echo "Selesai: $OUT"

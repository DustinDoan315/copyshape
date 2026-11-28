#!/bin/zsh
# Renders docs/demo.gif from demo.html.
#
# 1. Makes the QR code and measures where the paragraph and the code sit on the page.
# 2. Renders the slide at 2× (like a Retina screen) and runs the real Recognize + FormatEngine
#    pipeline on each capture zone, so the popups and the pasted text show actual output.
# 3. Screenshots every frame and encodes the GIF with ffmpeg.
#
# Needs Brave or Chrome, ffmpeg and Swift. Usage: docs/demo/render.sh
set -euo pipefail
cd "${0:A:h}"

BROWSER="${BROWSER:-/Applications/Brave Browser.app/Contents/MacOS/Brave Browser}"
[[ -x "$BROWSER" ]] || BROWSER="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
FPS=15
SECONDS_LONG=13
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PAGE="file://${PWD// /%20}/demo.html"
shot() { # shot <query> <out.png> <scale>
  "$BROWSER" --headless=new --disable-gpu --hide-scrollbars --no-first-run --allow-file-access-from-files \
    --force-device-scale-factor="$3" --window-size=960,600 --virtual-time-budget=1500 \
    --screenshot="$2" "$PAGE?$1" >/dev/null 2>&1
}

echo "Building the OCR tool…"
swift build -c release --package-path ocrtool >/dev/null
OCR="$(swift build -c release --package-path ocrtool --show-bin-path)/ocrtool"

"$OCR" qr "https://github.com/DustinDoan315/copyshape" qr.png 8
rm -f output.js

echo "Measuring…"
RECTS="$("$BROWSER" --headless=new --disable-gpu --allow-file-access-from-files --window-size=960,600 \
  --virtual-time-budget=1500 --dump-dom "$PAGE?measure=1&t=0" 2>/dev/null \
  | sed -nE 's/.*<pre id="measure">([^<]*)<\/pre>.*/\1/p' | sed 's/&quot;/"/g')"
[[ -n "$RECTS" ]] || { echo "Couldn't measure the page."; exit 1; }

# Capture zones: the paragraph and the QR code, with a little room around each.
ZONES="$(python3 -c '
import json, sys
r = json.loads(sys.argv[1])
pad = lambda b, p: {"x": round(b["x"] - p), "y": round(b["y"] - p), "w": round(b["w"] + 2 * p), "h": round(b["h"] + 2 * p)}
print(json.dumps({"zoneText": pad(r["para"], 10), "zoneQR": pad(r["qr"], 10)}))' "$RECTS")"

echo "Running OCR on the capture zones…"
shot "t=0.2" "$WORK/text.png" 2
shot "t=7.0" "$WORK/qr.png" 2
crop() { python3 -c 'import json,sys; z=json.loads(sys.argv[1])[sys.argv[2]]; print(z["x"]*2, z["y"]*2, z["w"]*2, z["h"]*2)' "$ZONES" "$1"; }
TEXT="$("$OCR" ocr "$WORK/text.png" ${=$(crop zoneText)})"
QR="$("$OCR" ocr "$WORK/qr.png" ${=$(crop zoneQR)})"
python3 -c '
import json, sys
zones = json.loads(sys.argv[1])
demo = {**zones, "text": json.loads(sys.argv[2]), "qr": json.loads(sys.argv[3])}
open("output.js", "w").write("// Written by render.sh: real Copyshape Community output for demo.html.\nwindow.DEMO = " + json.dumps(demo, indent=2, ensure_ascii=False) + ";\n")' "$ZONES" "$TEXT" "$QR"
cat output.js

echo "Rendering $(( FPS * SECONDS_LONG )) frames…"
mkdir -p "$WORK/frames"
# One browser at a time: parallel headless instances stall. About a second per frame.
typeset -i i=0 total=$(( FPS * SECONDS_LONG ))
while (( i < total )); do
  shot "t=$(python3 -c "print($i / $FPS)")" "$WORK/frames/$(printf %04d $i).png" 1
  i+=1
done
[[ $(ls "$WORK/frames" | wc -l) -eq $total ]] || { echo "Some frames failed to render."; exit 1; }

echo "Encoding…"
ffmpeg -loglevel error -y -framerate $FPS -i "$WORK/frames/%04d.png" \
  -vf "scale=800:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=160:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle" \
  -loop 0 ../demo.gif
ls -lh ../demo.gif

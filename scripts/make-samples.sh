#!/bin/bash
# Generate sample media into samples/ for manual testing (colour-tinted test patterns, distinct tones).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p samples; cd samples
q="-loglevel error -y"
colors=(red green blue orange purple)
for i in 1 2 3 4 5; do
  size=1920x1080; rate=30
  [ $i = 5 ] && size=1280x720 && rate=25
  ffmpeg $q -f lavfi -i "testsrc2=size=$size:rate=$rate:duration=6" \
    -f lavfi -i "sine=frequency=$((300+i*100)):duration=6" \
    -vf "drawbox=x=0:y=0:w=iw:h=ih:color=${colors[$((i-1))]}@0.45:t=fill" \
    -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest clip$i.mp4
done
for i in 1 2 3; do
  ffmpeg $q -f lavfi -i "color=c=${colors[$((i-1))]}:size=1920x1080" -frames:v 1 img$i.png
done
ffmpeg $q -f lavfi -i "sine=frequency=440:duration=30" -f lavfi -i "sine=frequency=660:duration=30" \
  -filter_complex amix=inputs=2 -c:a aac music1.m4a
TMP="${TMPDIR:-/tmp}/wsshow-mkpdf.swift"
cat > "$TMP" <<'SW'
import PDFKit
import AppKit
let doc = PDFDocument()
for (i, n) in ["img1.png", "img2.png", "img3.png"].enumerated() {
    if let img = NSImage(contentsOfFile: n), let p = PDFPage(image: img) { doc.insert(p, at: i) }
}
doc.write(toFile: "quiz.pdf")
SW
swiftc "$TMP" -o "${TMP%.swift}" && "${TMP%.swift}"
ls

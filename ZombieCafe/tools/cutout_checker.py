import sys
import numpy as np
from PIL import Image, ImageFilter
from collections import deque

src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
a = np.asarray(im).astype(np.int16)
h, w, _ = a.shape
mx = a.max(axis=2); mn = a.min(axis=2)
lum = a.mean(axis=2)
# Hintergrund-Kandidaten: graues Schachbrett (unbunt, mittlere Helligkeit)
cand = ((mx - mn) < 20) & (lum > 105) & (lum < 190)
bg = np.zeros((h, w), bool)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        if cand[y, x] and not bg[y, x]:
            bg[y, x] = True; q.append((y, x))
for y in range(h):
    for x in (0, w - 1):
        if cand[y, x] and not bg[y, x]:
            bg[y, x] = True; q.append((y, x))
# Zusätzliche Startpunkte für eingeschlossene Hintergrundflächen (z. B. Henkel-Öffnungen)
for arg in sys.argv[3:]:
    if arg.startswith("--seeds="):
        for pair in arg[len("--seeds="):].split(";"):
            sx, sy = (int(v) for v in pair.split(","))
            if cand[sy, sx] and not bg[sy, sx]:
                bg[sy, sx] = True; q.append((sy, sx))
while q:
    y, x = q.popleft()
    for ny, nx in ((y+1, x), (y-1, x), (y, x+1), (y, x-1)):
        if 0 <= ny < h and 0 <= nx < w and cand[ny, nx] and not bg[ny, nx]:
            bg[ny, nx] = True; q.append((ny, nx))
# Optional: zweiter Durchgang für dunkleren Schlagschatten (unbunt, Helligkeit 75..190),
# wächst nur vom bereits gefundenen Hintergrund aus und stoppt an der dunklen Kontur
if "--shadow" in sys.argv:
    cand2 = ((mx - mn) < 30) & (lum > 75) & (lum < 190)
    q = deque(zip(*np.nonzero(bg)))
    while q:
        y, x = q.popleft()
        for ny, nx in ((y+1, x), (y-1, x), (y, x+1), (y, x-1)):
            if 0 <= ny < h and 0 <= nx < w and cand2[ny, nx] and not bg[ny, nx]:
                bg[ny, nx] = True; q.append((ny, nx))
alpha = Image.fromarray(np.where(bg, 0, 255).astype(np.uint8))
# Kante leicht glätten (Antialiasing), Motiv minimal schrumpfen gegen grauen Saum
alpha = alpha.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
out = im.convert("RGBA"); out.putalpha(alpha)
bbox = out.getbbox()
out = out.crop(bbox)
# quadratisch mit etwas Rand, 512x512 (reicht für Roblox, kleiner Upload)
side = max(out.size); pad = int(side * 0.03)
canvas = Image.new("RGBA", (side + 2 * pad, side + 2 * pad), (0, 0, 0, 0))
canvas.paste(out, ((canvas.width - out.width) // 2, (canvas.height - out.height) // 2), out)
canvas = canvas.resize((512, 512), Image.LANCZOS)
canvas.save(dst)
print("bg pixels:", bg.mean().round(3), "bbox:", bbox, "->", dst)

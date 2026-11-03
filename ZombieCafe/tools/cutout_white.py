import sys
import numpy as np
from PIL import Image, ImageFilter
from collections import deque

src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
a = np.asarray(im).astype(np.int16)
h, w, _ = a.shape
mn = a.min(axis=2); mx = a.max(axis=2)
# Hintergrund: fast weiß und unbunt, vom Rand aus zusammenhängend
cand = (mn > 228) & ((mx - mn) < 22)
bg = np.zeros((h, w), bool)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        if cand[y, x]:
            bg[y, x] = True; q.append((y, x))
for y in range(h):
    for x in (0, w - 1):
        if cand[y, x] and not bg[y, x]:
            bg[y, x] = True; q.append((y, x))
while q:
    y, x = q.popleft()
    for ny, nx in ((y+1, x), (y-1, x), (y, x+1), (y, x-1)):
        if 0 <= ny < h and 0 <= nx < w and cand[ny, nx] and not bg[ny, nx]:
            bg[ny, nx] = True; q.append((ny, nx))
alpha = np.where(bg, 0, 255).astype(np.uint8)
# weiche Kante: 1 px Übergang
mask = Image.fromarray(alpha).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
out = im.convert("RGBA")
out.putalpha(mask)
bbox = mask.point(lambda v: 255 if v > 20 else 0).getbbox()
if bbox:
    l, t, r, b = bbox
    pad = 12
    side = max(r - l, b - t) + pad * 2
    cx, cy = (l + r) // 2, (t + b) // 2
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(out.crop((l, t, r, b)), (cx - l - (cx - side // 2) - (r - l) // 2 + (r - l) // 2 - (cx - l) + side // 2 - (r - l) // 2 + (cx - l) - side // 2 + 0, 0) if False else (side // 2 - (cx - l), side // 2 - (cy - t)))
    out = canvas
out = out.resize((512, 512), Image.LANCZOS)
out.save(dst)
print(dst, "bg%", round(bg.mean() * 100, 1))

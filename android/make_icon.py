#!/usr/bin/env python3
"""Generate the HK Rail ETA launcher icon (simple train front) + repo icon-512.png.
Usage: python3 make_icon.py [repo_root]"""
import os, sys
from PIL import Image, ImageDraw

root = sys.argv[1] if len(sys.argv) > 1 else '.'
S = 960
img = Image.new('RGB', (S, S))
px = img.load()
# deep teal -> navy gradient background
for y in range(S):
    for x in range(S):
        t = (x + y) / (2 * S)
        px[x, y] = (int(6 + 10 * t), int(84 - 30 * t), int(110 - 40 * t))
d = ImageDraw.Draw(img, 'RGBA')

# track lines
for gx in (0.30, 0.70):
    d.line([S * gx, S * 0.86, S * (0.5 + (gx - 0.5) * 0.35), S * 1.0], fill=(200, 210, 220, 160), width=int(S * 0.012))

# train body: rounded rectangle
bx0, by0, bx1, by1 = S * 0.20, S * 0.14, S * 0.80, S * 0.88
d.rounded_rectangle([bx0, by0, bx1, by1], radius=int(S * 0.09), fill=(238, 242, 245))
# red stripe (MTR accent)
d.rounded_rectangle([bx0, by0, bx1, by0 + S * 0.13], radius=int(S * 0.09), fill=(215, 40, 50))
d.rectangle([bx0, by0 + S * 0.06, bx1, by0 + S * 0.13], fill=(215, 40, 50))
# windshield
d.rounded_rectangle([S * 0.27, S * 0.34, S * 0.73, S * 0.56], radius=int(S * 0.05), fill=(28, 52, 74))
d.line([S * 0.50, S * 0.34, S * 0.50, S * 0.56], fill=(238, 242, 245), width=int(S * 0.012))
# lower panel + doors seam
d.line([S * 0.50, S * 0.62, S * 0.50, S * 0.88], fill=(170, 182, 192), width=int(S * 0.010))
# headlights
for hx in (0.335, 0.665):
    r = S * 0.045
    d.ellipse([S * hx - r, S * 0.70 - r, S * hx + r, S * 0.70 + r], fill=(255, 214, 90))
    d.ellipse([S * hx - r, S * 0.70 - r, S * hx + r, S * 0.70 + r], outline=(190, 160, 60), width=int(S * 0.008))

resdir = os.path.join(root, 'android', 'res')
for name, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    out = os.path.join(resdir, f'mipmap-{name}')
    os.makedirs(out, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(os.path.join(out, 'ic_launcher.png'))
    img.resize((size, size), Image.LANCZOS).save(os.path.join(out, 'ic_launcher_round.png'))
img.resize((512, 512), Image.LANCZOS).save(os.path.join(root, 'icon-512.png'))
print('icon ok')

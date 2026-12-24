#!/usr/bin/env python3
"""Generate launcher icons from the 番茄仔 mascot art (android/mascot.png).
Usage: python3 make_icon.py [repo_root]"""
import os, sys
from PIL import Image, ImageDraw

root = sys.argv[1] if len(sys.argv) > 1 else '.'
src_path = os.path.join(root, 'android', 'mascot.png')
img = Image.open(src_path).convert('RGB')

def round_icon(size):
    m = img.resize((size, size), Image.LANCZOS)
    mask = Image.new('L', (size, size), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, size, size], fill=255)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.paste(m, (0, 0), mask)
    return out

resdir = os.path.join(root, 'android', 'res')
for name, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    out = os.path.join(resdir, f'mipmap-{name}')
    os.makedirs(out, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(os.path.join(out, 'ic_launcher.png'))
    round_icon(size).save(os.path.join(out, 'ic_launcher_round.png'))
img.resize((512, 512), Image.LANCZOS).save(os.path.join(root, 'icon-512.png'))
print('icon ok')

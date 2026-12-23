#!/usr/bin/env python3
"""Draws the Neon Agent launcher icon (navy tile, cyan→purple ring, bolt) at every mipmap size."""
from PIL import Image, ImageDraw, ImageFilter
import os
S = 1024
def icon():
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, S - 1, S - 1], radius=230, fill=(10, 15, 31, 255))
    # gradient disc
    g = Image.new('RGBA', (S, S))
    gd = ImageDraw.Draw(g)
    for y in range(S):
        t = y / S
        c = (int(34 + (167 - 34) * t), int(211 + (139 - 211) * t), int(238 + (250 - 238) * t), 255)
        gd.line([(0, y), (S, y)], fill=c)
    mask = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mask).ellipse([170, 170, S - 170, S - 170], fill=255)
    glow = mask.filter(ImageFilter.GaussianBlur(60))
    im.paste(Image.new('RGBA', (S, S), (34, 211, 238, 110)), (0, 0), glow)
    im.paste(g, (0, 0), mask)
    bolt = [(560, 250), (350, 560), (500, 560), (450, 780), (680, 450), (525, 450), (600, 250)]
    ImageDraw.Draw(im).polygon(bolt, fill=(4, 16, 24, 255))
    return im
base = icon()
base.save('assets/icon/neon_agent_icon.png')
res = 'android/app/src/main/res'
for name, px in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    base.resize((px, px), Image.LANCZOS).save(f'{res}/mipmap-{name}/ic_launcher.png')
print('ok')

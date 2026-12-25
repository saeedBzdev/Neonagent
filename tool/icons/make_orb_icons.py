#!/usr/bin/env python3
"""Builds every launcher / splash asset from the orb (tool/icons/orb_source.png, 1024 px, transparent).

  python3 tool/icons/make_orb_icons.py   (run from the repo root)

- Adaptive icon (API 26+): foreground = orb inside the 66 dp safe zone of the
  108 dp canvas; background = @color/ic_launcher_background (#05060B);
  monochrome = res/drawable/ic_launcher_monochrome.xml (hand-drawn vector).
- Legacy mipmaps (API 24-25): orb on a near-black disc, every density.
- Splash (Android 12 windowSplashScreenAnimatedIcon + legacy launch_background):
  240 dp canvas, orb 152 dp (inside the 160 dp visible circle) = kLaunchOrbSize.
- Flutter intro asset: assets/brand/orb.webp (512 px).
"""
from PIL import Image, ImageDraw
SRC = Image.open('tool/icons/orb_source.png').convert('RGBA')
RES = 'android/app/src/main/res'
DENS = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
BG = (5, 6, 11, 255)
ORB_SPLASH_DP, SPLASH_DP = 152, 240


def orb(px):
    return SRC.resize((px, px), Image.LANCZOS)


def canvas(size, orb_px, bg=None, disc=False):
    im = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    if bg and disc:
        m = Image.new('L', (size * 4, size * 4), 0)
        ImageDraw.Draw(m).ellipse([0, 0, size * 4 - 1, size * 4 - 1], fill=255)
        im.paste(Image.new('RGBA', (size, size), bg), (0, 0), m.resize((size, size), Image.LANCZOS))
    o = orb(orb_px)
    off = (size - orb_px) // 2
    im.alpha_composite(o, (off, off))
    return im


def webp(im, path):
    im.save(path, 'WEBP', quality=92, method=6)


for d, k in DENS.items():
    # adaptive foreground: 108 dp canvas, orb diameter = 66 dp safe zone
    webp(canvas(round(108 * k), round(66 * k)), f'{RES}/mipmap-{d}/ic_launcher_foreground.webp')
    legacy = canvas(round(48 * k), round(44 * k), BG, disc=True)
    webp(legacy, f'{RES}/mipmap-{d}/ic_launcher.webp')
    webp(legacy, f'{RES}/mipmap-{d}/ic_launcher_round.webp')
    webp(canvas(round(SPLASH_DP * k), round(ORB_SPLASH_DP * k)), f'{RES}/drawable-{d}/splash_orb.webp')
webp(orb(512), 'assets/brand/orb.webp')
# README / store icon: orb on the adaptive background, squircle-ish
store = Image.new('RGBA', (512, 512), (0, 0, 0, 0))
m = Image.new('L', (512, 512), 0)
ImageDraw.Draw(m).rounded_rectangle([0, 0, 511, 511], radius=112, fill=255)
store.paste(Image.new('RGBA', (512, 512), BG), (0, 0), m)
store.alpha_composite(orb(round(512 * 66 / 108 * 1.25)), ((512 - round(512 * 66 / 108 * 1.25)) // 2,) * 2)
store.save('assets/icon/neon_agent_icon.png', optimize=True)
print('ok')

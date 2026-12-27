#!/usr/bin/env python3
"""Launcher icons from the reference glass tile (0.2.1+).

  python3 tool/icons/make_tile_icons.py <reference.png>   (run from the repo root)

The reference is the whole light glass rounded-square tile with the orb, on
white. The tile is cut out with a superellipse mask fitted to its outline
(the drop shadow outside the tile is dropped) and saved as
tool/icons/tile_source.png (1024 px, transparent). Then:

- Adaptive icon (API 26+): foreground = the whole tile at TILE_DP (72 dp,
  full bleed: it fills the visible viewport, the launcher mask cuts the
  glass frame's corners to its own shape, no white margin);
  background = @color/ic_launcher_background (#FFE2E9F3, the frame colour);
  monochrome = res/drawable/ic_launcher_monochrome.xml (unchanged).
- Legacy ic_launcher / ic_launcher_round (API 24-25): the whole tile on
  transparent, 48 dp at every density.
Splash assets are not touched (make_orb_icons.py).
"""
import os
import sys

from PIL import Image, ImageDraw

RES = 'android/app/src/main/res'
DENS = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
# Tile outline in the 684x733 reference (outer edge of its thin border).
BOX = (58.5, 89.5, 646.0, 678.0)
EXP = 4.8  # superellipse exponent fitted to the corners
SS = 4  # mask supersampling
TILE_DP = 72.0  # tile size on the 108 dp adaptive canvas (72 = visible viewport)


def cut_tile(ref_path):
    ref = Image.open(ref_path).convert('RGBA')
    x0, y0, x1, y1 = BOX
    cx, cy, a, b = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    W, H = ref.size
    m = Image.new('L', (W * SS, H * SS), 0)
    px = m.load()
    for yy in range(int(y0 * SS) - 2, int(y1 * SS) + 3):
        dy = abs((yy + .5) / SS - cy) / b
        if dy > 1:
            continue
        half = a * (1 - dy ** EXP) ** (1 / EXP)
        for xx in range(int((cx - half) * SS), int((cx + half) * SS) + 1):
            px[xx, yy] = 255
    m = m.resize((W, H), Image.LANCZOS)
    out = ref.copy()
    out.putalpha(m)
    tile = out.crop((int(x0) - 1, int(y0) - 1, int(x1) + 2, int(y1) + 2))
    side = max(tile.size)
    sq = Image.new('RGBA', (side, side), (0, 0, 0, 0))
    sq.paste(tile, ((side - tile.size[0]) // 2, (side - tile.size[1]) // 2))
    return sq.resize((1024, 1024), Image.LANCZOS)


def max_radius(img):
    """Farthest opaque pixel from the centre, as a fraction of the side."""
    a = img.getchannel('A')
    w, h = a.size
    px = a.load()
    r = 0.0
    for y in range(0, h, 2):
        for x in range(0, w, 2):
            if px[x, y] > 24:
                r = max(r, ((x - w / 2) ** 2 + (y - h / 2) ** 2) ** .5)
    return r / w


def place(tile, canvas_px, tile_px):
    im = Image.new('RGBA', (canvas_px, canvas_px), (0, 0, 0, 0))
    t = tile.resize((tile_px, tile_px), Image.LANCZOS)
    o = (canvas_px - tile_px) // 2
    im.alpha_composite(t, (o, o))
    return im


def main():
    tile = cut_tile(sys.argv[1]) if len(sys.argv) > 1 else Image.open('tool/icons/tile_source.png').convert('RGBA')
    tile.save('tool/icons/tile_source.png', optimize=True)
    # Full-bleed (0.2.1+15, user's choice): the tile fills the 72 dp visible
    # viewport of the 108 dp canvas, so the launcher mask shapes the glass
    # frame itself and no white margin shows. Background = the frame colour.
    tile_dp = TILE_DP
    print(f'{tile_dp} dp tile in the 108 dp foreground (full bleed)')
    for d, f in DENS.items():
        folder = f'{RES}/mipmap-{d}'
        for old in ('ic_launcher.webp', 'ic_launcher_round.webp', 'ic_launcher_foreground.webp'):
            if os.path.exists(f'{folder}/{old}'):
                os.remove(f'{folder}/{old}')
        fg = round(108 * f)
        place(tile, fg, round(tile_dp * f)).save(f'{folder}/ic_launcher_foreground.png', optimize=True)
        leg = round(48 * f)
        legacy = place(tile, leg, leg)
        legacy.save(f'{folder}/ic_launcher.png', optimize=True)
        legacy.save(f'{folder}/ic_launcher_round.png', optimize=True)


if __name__ == '__main__':
    main()

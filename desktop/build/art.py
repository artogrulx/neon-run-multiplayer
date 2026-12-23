# Draws the icon and installer pictures (our own artwork). Run: python3 art.py
from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
here = Path(__file__).resolve().parent
def font(size):
    for f in ('/usr/share/fonts/truetype/dejavu/DejaVuSans-BoldOblique.ttf', 'C:/Windows/Fonts/segoeuiz.ttf'):
        try: return ImageFont.truetype(f, size)
        except OSError: pass
    return ImageFont.load_default(size)
def sky(w, h):
    img = Image.new('RGB', (w, h)); d = ImageDraw.Draw(img)
    stops = [(0, (10, 18, 44)), (.6, (66, 45, 112)), (1, (255, 92, 150))]
    for y in range(h):
        t = y / max(1, h - 1)
        (a, c1), (b, c2) = (stops[0], stops[1]) if t <= stops[1][0] else (stops[1], stops[2])
        k = (t - a) / (b - a)
        d.line([(0, y), (w, y)], fill=tuple(int(c1[i] + (c2[i] - c1[i]) * k) for i in range(3)))
    return img, d
def city(d, w, base, scale):
    heights = [44, 70, 36, 92, 58, 120, 50, 82, 40, 66]
    bw = w / len(heights)
    for i, h in enumerate(heights):
        x = i * bw; top = base - h * scale
        d.rectangle([x, top, x + bw - 2, base], fill=(12, 20, 46))
        step = max(5, int(11 * scale))
        for wy in range(int(top) + step // 2, int(base) - step, step):
            for wx in range(int(x) + 3, int(x + bw) - 6, step):
                if (wx * 7 + wy * 3) % 5 < 2: d.rectangle([wx, wy, wx + step // 3, wy + step // 3], fill=(120, 240, 230))
def car(d, x, y, s):
    d.polygon([(x, y), (x + 8*s, y - 10*s), (x + 28*s, y - 12*s), (x + 40*s, y - 24*s), (x + 66*s, y - 23*s), (x + 80*s, y - 11*s), (x + 100*s, y - 7*s), (x + 102*s, y)], fill=(87, 243, 225))
    d.polygon([(x + 36*s, y - 12*s), (x + 44*s, y - 21*s), (x + 62*s, y - 20*s), (x + 72*s, y - 12*s)], fill=(16, 40, 70))
    for cx in (x + 22*s, x + 80*s):
        d.ellipse([cx - 9*s, y - 9*s, cx + 9*s, y + 9*s], fill=(10, 12, 24)); d.ellipse([cx - 4*s, y - 4*s, cx + 4*s, y + 4*s], fill=(230, 240, 255))
icon, d = sky(256, 256); city(d, 256, 190, 1.0)
d.rectangle([0, 190, 256, 256], fill=(14, 22, 48)); car(d, 26, 204, 2.0)
d.text((128, 52), 'CR', font=font(78), anchor='mm', fill=(255, 255, 255), stroke_width=4, stroke_fill=(255, 112, 178))
mask = Image.new('L', (256, 256), 0); ImageDraw.Draw(mask).rounded_rectangle([0, 0, 255, 255], 52, fill=255)
rgba = icon.convert('RGBA'); rgba.putalpha(mask)
rgba.save(here / 'icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
side, d = sky(164, 314); city(d, 164, 262, .9)
d.rectangle([0, 262, 164, 314], fill=(14, 22, 48)); car(d, 30, 282, 1.0)
d.text((82, 44), 'CITY', font=font(36), anchor='mm', fill=(255, 255, 255)); d.text((82, 84), 'RUN', font=font(36), anchor='mm', fill=(87, 243, 225))
d.text((82, 114), '3 D', font=font(15), anchor='mm', fill=(255, 160, 200))
side.save(here / 'installerSidebar.bmp')
head, d = sky(150, 57); d.text((75, 28), 'CITY RUN 3D', font=font(17), anchor='mm', fill=(255, 255, 255))
head.save(here / 'installerHeader.bmp')


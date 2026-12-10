"""Rasteriza o ícone e a abertura do MAUI (APP/SistemaPersonal/Resources/AppIcon e Splash) em PNG.

Mesmo desenho dos SVGs: a linha de pulso em areia e o pico em terracota (clip do polígono),
traço 18 com ponta reta e junção miter (bevel acima do limite 4 do SVG), fundo #3A332E.
Saída em assets/brand/ para o flutter_launcher_icons e o flutter_native_splash:

    python tool/gen_brand_png.py
    dart run flutter_launcher_icons && dart run flutter_native_splash:create
"""
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

POINTS = [(32, 196), (84, 196), (106, 212), (128, 168), (172, 262), (208, 54), (232, 196), (288, 196)]
PEAK = [(208.21, 0), (242.65, 0), (242.65, 320), (152.83, 320)]
STROKE, MITER_LIMIT = 18, 4
SAND, TERRACOTTA, BACKGROUND = (0xC9, 0xB8, 0xA5), (0xAB, 0x47, 0x26), (0x3A, 0x33, 0x2E)
OUT = Path(__file__).resolve().parent.parent / 'assets' / 'brand'


def _stroke_polygons(points, w):
    h = w / 2
    polys = []
    normals = []
    for (x1, y1), (x2, y2) in zip(points, points[1:]):
        dx, dy = x2 - x1, y2 - y1
        n = math.hypot(dx, dy)
        nx, ny = -dy / n * h, dx / n * h
        normals.append((nx, ny, dx / n, dy / n))
        polys.append([(x1 + nx, y1 + ny), (x2 + nx, y2 + ny), (x2 - nx, y2 - ny), (x1 - nx, y1 - ny)])
    for i in range(1, len(points) - 1):
        px, py = points[i]
        n1x, n1y, d1x, d1y = normals[i - 1]
        n2x, n2y, d2x, d2y = normals[i]
        cross = d1x * d2y - d1y * d2x
        if abs(cross) < 1e-9:
            continue
        s = -1 if cross > 0 else 1  # lado de fora da curva
        a = (px + s * n1x, py + s * n1y)
        b = (px + s * n2x, py + s * n2y)
        cos_t = max(-1.0, min(1.0, -(d1x * d2x + d1y * d2y)))
        theta = math.acos(cos_t)  # ângulo interno entre os segmentos
        ratio = 1 / math.sin(theta / 2) if theta > 1e-9 else math.inf
        if ratio <= MITER_LIMIT:
            bx, by = (a[0] + b[0]) / 2 - px, (a[1] + b[1]) / 2 - py
            bl = math.hypot(bx, by)
            tip = (px + bx / bl * h * ratio, py + by / bl * h * ratio)
            polys.append([(px, py), a, tip, b])
        else:
            polys.append([(px, py), a, b])
    return polys


def render(size, scale, background):
    """`scale`: fração do quadro que os 320 px do SVG ocupam (centralizado)."""
    ss = 4
    big = size * ss
    k = big * scale / 320
    off = big * (1 - scale) / 2
    tr = lambda pts: [(off + x * k, off + y * k) for x, y in pts]

    line = Image.new('L', (big, big), 0)
    d = ImageDraw.Draw(line)
    for poly in _stroke_polygons(POINTS, STROKE):
        d.polygon(tr(poly), fill=255)
    clip = Image.new('L', (big, big), 0)
    ImageDraw.Draw(clip).polygon(tr(PEAK), fill=255)
    peak = ImageChops.multiply(line, clip)

    img = Image.new('RGBA', (big, big), (*BACKGROUND, 255) if background else (0, 0, 0, 0))
    img.paste(Image.new('RGBA', (big, big), (*SAND, 255)), mask=line)
    img.paste(Image.new('RGBA', (big, big), (*TERRACOTTA, 255)), mask=peak)
    img = img.resize((size, size), Image.LANCZOS)
    return img.convert('RGB') if background else img


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    render(1024, 1.0, True).save(OUT / 'icon.png')            # ícone quadrado (iOS e Android antigo)
    render(1024, 1.0, False).save(OUT / 'icon_fg.png')  # frente do adaptativo, no quadro inteiro como o MAUI
    render(512, 1.0, False).save(OUT / 'splash.png')  # abertura: 512 px = 128 dp em @4x, o BaseSize do MAUI
    render(1152, 0.6, False).save(OUT / 'splash_android12.png')  # Android 12+: ícone no círculo de 192 dp
    print('ok', OUT)

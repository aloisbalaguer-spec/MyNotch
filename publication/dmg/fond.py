"""Dessine le fond de la fenêtre du .dmg (halos Glacier + flèche), en 1x et 2x."""
import sys
from PIL import Image, ImageDraw, ImageFilter

W, H = 560, 340
HALOS = [((40, 10), 210, (106, 168, 255), 95), ((540, 70), 190, (76, 125, 224), 70), ((300, 350), 170, (150, 140, 255), 45)]


def fond(k):
    im = Image.new("RGB", (W * k, H * k), "white")
    for (x, y), r, couleur, force in HALOS:
        m = Image.new("L", im.size, 0)
        ImageDraw.Draw(m).ellipse([(x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k], fill=force)
        im.paste(Image.new("RGB", im.size, couleur), mask=m.filter(ImageFilter.GaussianBlur(70 * k)))
    g = Image.new("L", (W * k * 4, H * k * 4), 0)
    d, s = ImageDraw.Draw(g), k * 4
    pts = [(254, 145), (306, 145)], [(292, 132), (306, 145), (292, 158)]
    for p in pts:
        q = [(x * s, y * s) for x, y in p]
        d.line(q, fill=150, width=5 * s, joint="curve")
        for x, y in q:
            d.ellipse([x - 2.5 * s, y - 2.5 * s, x + 2.5 * s, y + 2.5 * s], fill=150)
    im.paste(Image.new("RGB", im.size, (45, 108, 196)), mask=g.resize(im.size, Image.LANCZOS))
    return im


for k, nom in ((1, "fond.png"), (2, "fond@2x.png")):
    fond(k).save(f"{sys.argv[1]}/{nom}", dpi=(72 * k, 72 * k))

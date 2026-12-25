"""Dessine le fond de la fenêtre du .dmg (bleu de l'icône vers noir + flèche), en 1x et 2x."""
import sys
from PIL import Image, ImageDraw

W, H = 560, 340
DEGRADE = [(0, (63, 105, 175)), (0.45, (34, 56, 106)), (1, (0, 0, 0))]
# Le Finder écrit les noms en noir ou en blanc selon le Mac : ce bleu moyen laisse lire les deux.
ETIQUETTE = (74, 122, 194)
NOMS = [(150, 84), (410, 104)]  # centre, largeur
FLECHE = (220, 229, 246)


def couleur(t):
    for (a, ca), (b, cb) in zip(DEGRADE, DEGRADE[1:]):
        if t <= b:
            k = (t - a) / (b - a)
            return tuple(round(x + (y - x) * k) for x, y in zip(ca, cb))
    return DEGRADE[-1][1]


def fond(k):
    im = Image.new("RGB", (W * k, H * k))
    d = ImageDraw.Draw(im)
    for y in range(H * k):
        d.line([(0, y), (W * k, y)], fill=couleur(y / (H * k - 1)))
    s = k * 4
    etiquettes = Image.new("L", (W * s, H * s), 0)
    d = ImageDraw.Draw(etiquettes)
    for x, large in NOMS:
        d.rounded_rectangle([(x - large / 2) * s, 205 * s, (x + large / 2) * s, 229 * s], 12 * s, fill=255)
    im.paste(ETIQUETTE, mask=etiquettes.resize(im.size, Image.LANCZOS))
    fleche = Image.new("L", (W * s, H * s), 0)
    d = ImageDraw.Draw(fleche)
    for p in ([(254, 145), (306, 145)], [(292, 132), (306, 145), (292, 158)]):
        q = [(x * s, y * s) for x, y in p]
        d.line(q, fill=220, width=5 * s, joint="curve")
        for x, y in q:
            d.ellipse([x - 2.5 * s, y - 2.5 * s, x + 2.5 * s, y + 2.5 * s], fill=220)
    im.paste(FLECHE, mask=fleche.resize(im.size, Image.LANCZOS))
    return im


for k, nom in ((1, "fond.png"), (2, "fond@2x.png")):
    fond(k).save(f"{sys.argv[1]}/{nom}", dpi=(72 * k, 72 * k))

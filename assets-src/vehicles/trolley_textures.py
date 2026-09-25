"""Paint the trolley atlas: albedo, normal (flat), ORM (AO R, roughness G, metallic B), emissive.

Run with system python3 (PIL). Flat colour blocks with crisp procedural trim, drawn at 4x and
downsampled, so pinstripes and lettering stay clean at 1024 px. Original lettering in Fraunces (OFL).
"""
from pathlib import Path
import sys
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, str(Path(__file__).resolve().parent))
import trolley_layout as L

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'game/assets/v2/vehicles'
FONT = ROOT / 'game/ui/fonts/fraunces/Fraunces.ttf'
SANS = ROOT / 'game/ui/fonts/sourcesans3/SourceSans3.ttf'
SS = 4
N = L.SIZE * SS

INKS = dict(L.SWATCHES)
INKS.update({
    'gold_leaf': ((222, 180, 86), .35, .7, None),
    'gold_shadow': ((14, 19, 36), .6, 0, None),
    'pin_cream': ((240, 228, 196), .5, 0, None),
    'board': ((18, 16, 14), .5, 0, (6, 4, 2)),
    'board_text': ((250, 196, 92), .3, 0, (255, 176, 60)),
    'board_frame': ((170, 132, 60), .35, .7, None),
    'navy_pict': ((31, 42, 74), .5, 0, None),
})


class Painter:
    def __init__(self):
        self.alb = Image.new('RGB', (N, N), (128, 128, 128))
        self.orm = Image.new('RGB', (N, N), (255, 140, 0))
        self.emi = Image.new('RGB', (N, N), (0, 0, 0))
        self.d = [ImageDraw.Draw(im) for im in (self.alb, self.orm, self.emi)]

    def cols(self, ink):
        c, r, m, e = INKS[ink]
        return c, (255, int(r * 255), int(m * 255)), (e or (0, 0, 0))

    def rect(self, box, ink, radius=0, outline=None, width=0):
        box = [int(v * SS) for v in box]
        for dr, col in zip(self.d, self.cols(ink)):
            if outline:
                dr.rounded_rectangle(box, radius * SS, outline=col, width=int(width * SS))
            elif radius:
                dr.rounded_rectangle(box, radius * SS, fill=col)
            else:
                dr.rectangle(box, fill=col)

    def outline(self, box, ink, width, radius=0):
        self.rect(box, ink, radius, outline=True, width=width)

    def ellipse(self, box, ink, width=0):
        box = [int(v * SS) for v in box]
        for dr, col in zip(self.d, self.cols(ink)):
            if width:
                dr.ellipse(box, outline=col, width=int(width * SS))
            else:
                dr.ellipse(box, fill=col)

    def poly(self, pts, ink):
        pts = [(x * SS, y * SS) for x, y in pts]
        for dr, col in zip(self.d, self.cols(ink)):
            dr.polygon(pts, fill=col)

    def text(self, xy, s, size, ink, font=FONT, weight='Bold', anchor='mm', spacing=0.0, shadow=None, sx=1.0):
        """Centered text; spacing adds tracking in em; sx squashes horizontally (panel aspect)."""
        f = ImageFont.truetype(str(font), int(size * SS))
        try:
            f.set_variation_by_name(weight)
        except Exception:
            pass
        widths = [f.getlength(ch) for ch in s]
        track = spacing * size * SS
        total = sum(widths) + track * (len(s) - 1)
        # render into a temp mask then paste scaled horizontally
        h = int(size * SS * 1.6)
        mask = Image.new('L', (int(total + 4 * SS), h), 0)
        md = ImageDraw.Draw(mask)
        x = 2 * SS
        for ch, w in zip(s, widths):
            md.text((x, h / 2), ch, font=f, fill=255, anchor='lm')
            x += w + track
        if sx != 1.0:
            mask = mask.resize((max(1, int(mask.width * sx)), mask.height), Image.LANCZOS)
        cx, cy = xy[0] * SS, xy[1] * SS
        ox, oy = int(cx - mask.width / 2), int(cy - h / 2 + size * SS * 0.02)
        if shadow:
            sink, off = shadow
            for im, col in zip((self.alb, self.orm, self.emi), self.cols(sink)):
                im.paste(col, (ox + int(off * SS), oy + int(off * SS)), mask)
        for im, col in zip((self.alb, self.orm, self.emi), self.cols(ink)):
            im.paste(col, (ox, oy), mask)

    def save(self):
        size = (L.SIZE, L.SIZE)
        self.alb.resize(size, Image.LANCZOS).save(OUT / 'trolley_albedo.png', optimize=True)
        self.orm.resize(size, Image.LANCZOS).save(OUT / 'trolley_orm.png', optimize=True)
        self.emi.resize(size, Image.LANCZOS).save(OUT / 'trolley_emissive.png', optimize=True)
        Image.new('RGB', size, (128, 128, 255)).save(OUT / 'trolley_normal.png', optimize=True)


def side_lower(p, side):
    x0, y0, x1, y1 = L.PANELS['side_lower_' + side]
    ya, yb = L.PANEL_Y
    za, zb = L.PANEL_Z
    def X(y):  # metres along the body -> px; left side runs front (+Y) -> back
        t = (y - ya) / (yb - ya)
        return x0 + (t if side == 'R' else 1 - t) * (x1 - x0)
    def Z(z):
        return y1 - (z - za) / (zb - za) * (y1 - y0)
    def box(ya_, yb_, za_, zb_):
        a, b = sorted((X(ya_), X(yb_)))
        return (a, Z(zb_), b, Z(za_))
    p.rect((x0, y0, x1, y1), 'navy')
    p.rect(box(ya, yb, za, 0.66), 'navy_dark')                 # skirt band
    p.rect(box(ya, yb, 0.665, 0.680), 'gold_leaf')             # skirt pinstripe
    p.rect(box(ya, yb, 1.470, 1.482), 'pin_cream')             # belt pinstripes
    p.rect(box(ya, yb, 1.500, 1.522), 'gold_leaf')
    # moulded panels between the arches, gold outline with an inner cream hairline
    panels = [(-1.80, 2.08), (-4.08, -3.32)] + ([(3.62, 4.16)] if side == 'L' else [])
    for a, b in panels:
        bx = box(a, b, 0.78, 1.40)
        p.outline(bx, 'gold_leaf', 2.2, radius=5)
        p.outline((bx[0] + 5, bx[1] + 5, bx[2] - 5, bx[3] - 5), 'pin_cream', 0.8, radius=3)
        if b - a < 1:  # small end panels get a gold diamond ornament
            cx, cy = (bx[0] + bx[2]) / 2, (bx[1] + bx[3]) / 2
            p.poly([(cx, cy - 13), (cx + 9, cy), (cx, cy + 13), (cx - 9, cy)], 'gold_leaf')
            p.poly([(cx, cy - 7), (cx + 4.5, cy), (cx, cy + 7), (cx - 4.5, cy)], 'navy')
            for dx in (-22, 22):
                p.ellipse((cx + dx - 2.5, cy - 2.5, cx + dx + 2.5, cy + 2.5), 'gold_leaf')
    bx = box(-1.80, 2.08, 0.78, 1.40)
    cx, cy = (bx[0] + bx[2]) / 2, (bx[1] + bx[3]) / 2
    p.text((cx, cy + 1), 'GREENVILLE', 42, 'gold_leaf', weight='SemiBold', spacing=0.14, shadow=('gold_shadow', 1.6), sx=0.98)
    for dx in (-205, 205):  # small flourishes either side of the lettering
        p.rect((cx + dx - 14, cy - 1, cx + dx + 14, cy + 1), 'gold_leaf')
        p.ellipse((cx + dx - 3, cy - 3, cx + dx + 3, cy + 3), 'gold_leaf')


def side_band(p):
    x0, y0, x1, y1 = L.PANELS['side_band']
    za, zb = L.BAND_Z
    def Z(z):
        return y1 - (z - za) / (zb - za) * (y1 - y0)
    p.rect((x0, y0, x1, y1), 'red')
    p.rect((x0, Z(2.715), x1, Z(2.700)), 'pin_cream')
    p.rect((x0, Z(2.440), x1, Z(2.428)), 'pin_cream')
    p.text(((x0 + x1) / 2, (y0 + y1) / 2 + 0.5), 'DOWNTOWN  LOOP', 17, 'gold_leaf', weight='SemiBold', spacing=0.22,
           shadow=('red_dark', 0.8))
    for dx in (-150, 150):
        c = (x0 + x1) / 2 + dx
        p.poly([(c, 255), (c + 5, 260), (c, 265), (c - 5, 260)], 'gold_leaf')


def dest(p, key, words, size):
    x0, y0, x1, y1 = L.PANELS[key]
    p.rect((x0, y0, x1, y1), 'board_frame')
    p.rect((x0 + 6, y0 + 6, x1 - 6, y1 - 6), 'board', radius=4)
    p.text(((x0 + x1) / 2, (y0 + y1) / 2 + 1), words, size, 'board_text', weight='Bold', spacing=0.08)


def end_lower(p, key, crest, lamps_x):
    x0, y0, x1, y1 = L.PANELS[key]
    za, zb = L.PANEL_Z
    def Z(z):
        return y1 - (z - za) / (zb - za) * (y1 - y0)
    p.rect((x0, y0, x1, y1), 'navy')
    p.rect((x0, Z(0.66), x1, y1), 'navy_dark')
    p.rect((x0, Z(0.680), x1, Z(0.665)), 'gold_leaf')
    p.rect((x0, Z(1.482), x1, Z(1.470)), 'pin_cream')
    p.rect((x0, Z(1.522), x1, Z(1.500)), 'gold_leaf')
    cx, cy = (x0 + x1) / 2, Z(1.10)
    p.ellipse((cx - 26, cy - 26, cx + 26, cy + 26), 'gold_leaf')
    p.ellipse((cx - 22, cy - 22, cx + 22, cy + 22), 'navy')
    p.ellipse((cx - 19, cy - 19, cx + 19, cy + 19), 'pin_cream', width=0.8)
    p.text((cx, cy + 1), crest, 22, 'gold_leaf', weight='SemiBold')


def stop_blade(p):
    x0, y0, x1, y1 = L.PANELS['stop_blade']
    w, h = x1 - x0, y1 - y0
    p.rect((x0, y0, x1, y1), 'gold_leaf')
    p.rect((x0 + 5, y0 + 5, x1 - 5, y1 - 5), 'cream', radius=6)
    p.rect((x0 + 9, y0 + 9, x1 - 9, y0 + 62), 'red', radius=4)
    p.text((x0 + w / 2, y0 + 36), 'TROLLEY', 34, 'pin_cream', weight='Bold', spacing=0.10)
    p.rect((x0 + 9, y1 - 62, x1 - 9, y1 - 9), 'navy', radius=4)
    p.text((x0 + w / 2, y1 - 35), 'STOP', 38, 'gold_leaf', weight='Bold', spacing=0.18)
    # pictogram: heritage trolley in side view, red top / navy bottom
    cx, cy = x0 + w / 2, y0 + h / 2
    bw, top, belt, bot = 150, cy - 34, cy + 2, cy + 26
    p.rect((cx - bw / 2 + 8, top - 10, cx + bw / 2 - 8, top + 2), 'red_dark', radius=6)   # roof
    p.rect((cx - bw / 2, top, cx + bw / 2, belt), 'red', radius=3)
    p.rect((cx - bw / 2, belt, cx + bw / 2, bot), 'navy', radius=3)
    for i in range(5):
        wx = cx - bw / 2 + 12 + i * 27
        p.rect((wx, top + 8, wx + 19, belt - 3), 'cream', radius=2)
    p.rect((cx - bw / 2, belt - 1, cx + bw / 2, belt + 2), 'gold_leaf')
    for wx in (cx - 40, cx + 42):
        p.ellipse((wx - 13, bot - 11, wx + 13, bot + 15), 'black')
        p.ellipse((wx - 5, bot - 3, wx + 5, bot + 7), 'steel')
    p.ellipse((cx + bw / 2 - 20, top - 20, cx + bw / 2 - 10, top - 10), 'gold_leaf')  # bell


def glass_pane(p):
    x0, y0, x1, y1 = L.PANELS['glass_pane']
    h = y1 - y0
    for i in range(h):   # sky tint: lighter at the top
        k = i / h
        c = tuple(int(a + (b - a) * k) for a, b in zip((120, 150, 164), (58, 82, 98)))
        INKS['_g'] = (c, .06, 0, None)
        p.rect((x0, y0 + i, x1, y0 + i + 1), '_g')
    INKS['_hl'] = ((196, 216, 222), .05, 0, None)
    w = x1 - x0
    p.poly([(x0 + .18 * w, y1), (x0 + .34 * w, y1), (x0 + .78 * w, y0), (x0 + .62 * w, y0)], '_hl')
    p.poly([(x0 + .42 * w, y1), (x0 + .47 * w, y1), (x0 + .91 * w, y0), (x0 + .86 * w, y0)], '_hl')


def stop_info(p):
    x0, y0, x1, y1 = L.PANELS['stop_info']
    w = x1 - x0
    p.rect((x0, y0, x1, y1), 'navy')
    p.outline((x0 + 6, y0 + 6, x1 - 6, y1 - 6), 'gold_leaf', 2, radius=4)
    p.text((x0 + w / 2, y0 + 40), 'FREE', 40, 'gold_leaf', weight='Bold', spacing=0.12)
    p.rect((x0 + 30, y0 + 70, x1 - 30, y0 + 72), 'gold_leaf')
    for i, line in enumerate(['Downtown Loop', 'Main Street', 'Falls Park', 'Unity Park']):
        p.text((x0 + w / 2, y0 + 100 + i * 30), line, 20, 'pin_cream', font=SANS, weight='SemiBold')


def main():
    p = Painter()
    for name in L.SWATCHES:
        p.rect(L.swatch_rect(name), name)
    side_lower(p, 'R')
    side_lower(p, 'L')
    side_band(p)
    dest(p, 'dest_front', 'DOWNTOWN LOOP', 38)
    dest(p, 'dest_rear', 'GREENVILLE', 44)
    end_lower(p, 'front_lower', '7', 0.85)
    end_lower(p, 'rear_lower', '7', 0.90)
    stop_blade(p)
    stop_info(p)
    glass_pane(p)
    p.save()
    print('wrote trolley_{albedo,normal,orm,emissive}.png')


if __name__ == '__main__':
    main()

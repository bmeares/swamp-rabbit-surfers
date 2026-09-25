"""Compose the app icons from the transparent rabbit render (system python + PIL + numpy).

  RABBIT_TRANSPARENT=1 OCIO=assets-src/preview.ocio blender -b -P assets-src/icon/make_rabbit_icon.py -- final /tmp/rabbit/fg_rgba.png
  python3 assets-src/icon/make_adaptive_icons.py /tmp/rabbit/fg_rgba.png

Writes (game/):
  icon.png            1024 RGB, brighter trail-green gradient, rabbit at ~68% width (iOS / circle safe)
  icon_fg_432.png     Android adaptive foreground, rabbit + soft shadow on alpha, inside the 264 px safe circle
  icon_bg_432.png     Android adaptive background, trail-green gradient with a soft glow
  icon_mono_432.png   Android 13 themed-icon monochrome layer (white silhouette)
and assets-src/icon/rabbit_icon_512.png, plus previews in assets-src/icon/preview_*.png
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
GAME, SRC = ROOT / 'game', ROOT / 'assets-src' / 'icon'
C_IN, C_OUT, GLOW = (0x2E, 0x7D, 0x4F), (0x1B, 0x5A, 0x38), (0x3F, 0x94, 0x63)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def background(n, glow_c=(0.5, 0.52), glow_r=0.30):
    yy, xx = (np.mgrid[0:n, 0:n] + 0.5) / n
    r = np.hypot(xx - 0.5, yy - 0.5) / 0.7071
    base = np.array(C_IN) * (1 - smooth(0.0, 1.0, r))[..., None] + np.array(C_OUT) * smooth(0.0, 1.0, r)[..., None]
    g = np.exp(-(np.hypot(xx - glow_c[0], yy - glow_c[1]) / glow_r) ** 2) * 0.55
    img = base * (1 - g[..., None]) + np.array(GLOW) * g[..., None]
    rng = np.random.default_rng(3)
    img = img + rng.normal(0, 0.6, img.shape)  # dither against banding
    return np.clip(img, 0, 255)


def load_rabbit(path):
    im = np.asarray(Image.open(path).convert('RGBA')).astype(np.float64) / 255.0
    rgb, a = im[..., :3], im[..., 3]
    body = (a > 0.5).astype(np.uint8) * 255
    near = Image.fromarray(body).filter(ImageFilter.MaxFilter(61)).filter(ImageFilter.GaussianBlur(28))
    near = np.clip(np.asarray(near) / 255.0 * 1.6, 0, 1)
    # catcher also picks up faint sky occlusion over the whole floor: keep only the shadow near the rabbit
    a = a * near
    a = np.where(a < 0.03, 0.0, a)
    rabbit = a * smooth(0.015, 0.06, rgb.max(-1))  # the shadow is black; fur never is
    # lift the fur's midtones so the brown reads against the brighter green (whites stay white)
    rgb = np.clip(1.07 * rgb ** 0.88, 0, 1)
    return rgb, a, rabbit


def premul_resize(rgb, a, scale):
    h, w = a.shape
    size = (max(1, round(w * scale)), max(1, round(h * scale)))
    out = []
    for ch in [rgb[..., i] * a for i in range(3)] + [a]:
        out.append(np.asarray(Image.fromarray(ch.astype(np.float32)).resize(size, Image.LANCZOS)))
    pa = np.clip(out[3], 0, 1)
    prgb = np.stack(out[:3], -1)
    col = np.where(pa[..., None] > 1e-4, prgb / np.maximum(pa[..., None], 1e-4), 0)
    return np.clip(col, 0, 1), pa


def place(rgb, a, n, scale, anchor, at):
    """Resize the rabbit by `scale`, put source point `anchor` at canvas point `at` on an n x n canvas."""
    c, pa = premul_resize(rgb, a, scale)
    canvas_c = np.zeros((n, n, 3)); canvas_a = np.zeros((n, n))
    ox = int(round(at[0] - anchor[0] * scale)); oy = int(round(at[1] - anchor[1] * scale))
    h, w = pa.shape
    x0, y0 = max(0, ox), max(0, oy); x1, y1 = min(n, ox + w), min(n, oy + h)
    canvas_c[y0:y1, x0:x1] = c[y0 - oy:y1 - oy, x0 - ox:x1 - ox]
    canvas_a[y0:y1, x0:x1] = pa[y0 - oy:y1 - oy, x0 - ox:x1 - ox]
    return canvas_c, canvas_a


def enclosing(mask):
    ys, xs = np.nonzero(mask)
    best = None
    cx0, cy0 = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    for dx in np.linspace(-60, 60, 25):
        for dy in np.linspace(-60, 60, 25):
            r = np.hypot(xs - (cx0 + dx), ys - (cy0 + dy)).max()
            if best is None or r < best[0]:
                best = (r, cx0 + dx, cy0 + dy)
    return best


def over(bg, c, a):
    return bg * (1 - a[..., None]) + c * 255 * a[..., None]


def save_rgb(arr, path):
    Image.fromarray(np.clip(arr + 0.5, 0, 255).astype(np.uint8)).save(path, optimize=True)


def main(src):
    rgb, a, rabbit = load_rabbit(src)
    # --- Android adaptive foreground: whole rabbit inside the 264 px safe circle with ~10 px margin
    r, cx, cy = enclosing(rabbit > 0.25)
    scale = (132 - 10) / r
    fc, fa = place(rgb, a, 432, scale, (cx, cy), (216, 216))
    yy, xx = np.mgrid[0:432, 0:432] + 0.5
    circ = smooth(132, 118, np.hypot(xx - 216, yy - 216))
    shadow_only = np.clip(fa - place(rgb, rabbit, 432, scale, (cx, cy), (216, 216))[1], 0, 1)
    fa = np.clip(fa - shadow_only * (1 - circ), 0, 1)  # shadow fades out before the mask edge
    fg = np.dstack([fc * 255, fa * 255])
    Image.fromarray(np.clip(fg + 0.5, 0, 255).astype(np.uint8)).save(GAME / 'icon_fg_432.png', optimize=True)
    _, ma = place(rgb, rabbit, 432, scale, (cx, cy), (216, 216))
    mono = np.dstack([np.full((432, 432, 3), 255.0), ma * 255])
    Image.fromarray(np.clip(mono + 0.5, 0, 255).astype(np.uint8)).save(GAME / 'icon_mono_432.png', optimize=True)
    bg432 = background(432)
    save_rgb(bg432, GAME / 'icon_bg_432.png')

    # --- iOS / legacy icon: rabbit at ~68% width, centred, same background
    ys, xs = np.nonzero(rabbit > 0.5)
    w = xs.max() - xs.min()
    s2 = 0.68 * 1024 / w
    ctr = ((xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2)
    ic, ia = place(rgb, a, 1024, s2, ctr, (512, 500))
    icon = over(background(1024), ic, ia)
    save_rgb(icon, GAME / 'icon.png')
    Image.open(GAME / 'icon.png').resize((512, 512), Image.LANCZOS).save(SRC / 'rabbit_icon_512.png', optimize=True)

    # --- previews: adaptive layers masked to a circle (visible 72dp = inner 288 px), icon.png masks
    comp = over(bg432, fc, fa)[72:360, 72:360]
    tiles = []
    def masked(img, shape):
        n = img.shape[0]
        yy, xx = np.mgrid[0:n, 0:n] + 0.5
        if shape == 'circle':
            m = np.hypot(xx - n / 2, yy - n / 2) <= n / 2
        else:  # iOS-ish rounded square, corner radius 22%
            rr = 0.22 * n
            qx = np.maximum(np.abs(xx - n / 2) - (n / 2 - rr), 0); qy = np.maximum(np.abs(yy - n / 2) - (n / 2 - rr), 0)
            m = np.hypot(qx, qy) <= rr
        out = np.where(m[..., None], img, 245.0)
        return out
    for img, shape in ((comp, 'circle'), (icon, 'circle'), (icon, 'square')):
        im = Image.fromarray(np.clip(masked(img, shape), 0, 255).astype(np.uint8))
        tiles.append(im)
    strip = Image.new('RGB', (3 * 48 + 40, 68), (245, 245, 245))
    big = Image.new('RGB', (3 * 288 + 40, 308), (245, 245, 245))
    for i, t in enumerate(tiles):
        strip.paste(t.resize((48, 48), Image.LANCZOS), (10 + i * 58, 10))
        big.paste(t.resize((288, 288), Image.LANCZOS), (10 + i * 298, 10))
    strip.save(SRC / 'preview_48.png'); big.save(SRC / 'preview_288.png')
    print('fit radius', round(r, 1), 'scale', round(scale, 3), 'icon scale', round(s2, 3))


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else '/tmp/rabbit/fg_rgba.png')

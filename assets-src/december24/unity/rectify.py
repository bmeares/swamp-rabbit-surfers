"""Turn a game picture taken with `cam NAME x,y,z>tx,ty,tz:fov` into a map view of the ground at one height (for planning only).
    rectify.py IN.jpg OUT.jpg x,y,z tx,ty,tz fov ground_y x0,z0,x1,z1 [pixels per metre]"""
import sys, numpy as np
from PIL import Image, ImageDraw
src, out = sys.argv[1:3]
eye, tgt = (np.array([float(v) for v in a.split(",")]) for a in sys.argv[3:5])
fov, gy = float(sys.argv[5]), float(sys.argv[6])
x0, z0, x1, z1 = (float(v) for v in sys.argv[7].split(","))
k = float(sys.argv[8]) if len(sys.argv) > 8 else 14
im = np.asarray(Image.open(src).convert("RGB")); H, W = im.shape[:2]
f = tgt-eye; f /= np.linalg.norm(f); r = np.cross(f, (0, 1, 0)); r /= np.linalg.norm(r); u = np.cross(r, f)
X, Z = np.meshgrid(np.arange(x0, x1, 1/k), np.arange(z0, z1, 1/k))
d = np.stack([X-eye[0], np.full_like(X, gy-eye[1]), Z-eye[2]], -1)
w = d@f; s = (H/2)/np.tan(np.radians(fov/2))
px, py = W/2+d@r/w*s, H/2-d@u/w*s
ok = (w > .1) & (px >= 0) & (px < W-1) & (py >= 0) & (py < H-1)
o = np.zeros(X.shape+(3,), np.uint8); o[ok] = im[py[ok].astype(int), px[ok].astype(int)]
o = Image.fromarray(o); g = ImageDraw.Draw(o)
for v in range(int(np.ceil(x0/5)*5), int(x1), 5): g.line([((v-x0)*k, 0), ((v-x0)*k, o.height)], fill=(255, 60, 60)); g.text(((v-x0)*k+2, 2), str(v), fill=(255, 255, 0))
for v in range(int(np.ceil(z0/5)*5), int(z1), 5): g.line([(0, (v-z0)*k), (o.width, (v-z0)*k)], fill=(255, 60, 60)); g.text((2, (v-z0)*k+2), str(v), fill=(255, 255, 0))
o.save(out, quality=90)

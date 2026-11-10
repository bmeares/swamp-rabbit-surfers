# b40 CHAR: the character kit's parts (body, outfits, heads/faces, hair, props), built for one rig.
# Measurements come from the rig's rest bones (Rig), so the same code dresses the NPC adult / child / elder rigs
# and the rider wardrobe rigs. lod=1 is the cheap version drawn beyond 40 m.
import math
from mathutils import Vector, Matrix
from kit_geo import (Part, Paint, SKIN, HAIR, tube, ellipsoid, box, disk, Surface, strip, hexcol,
                     CH_NONE, CH_OUTFIT, CH_SKIN, CH_HAIR, CH_ACCENT)


def lerp(a, b, t):
    return a + (b - a) * t


def V(*a):
    return Vector(a)


class Rig:
    def __init__(self, arm, kind, sex, build="average"):
        mw = arm.matrix_world
        B = {b.name: (mw @ b.head_local, mw @ b.tail_local) for b in arm.data.bones}
        self.rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
        self.B = B
        self.kind, self.sex, self.build = kind, sex, build
        self.hips = B["hips"][0]
        self.neck0 = B["neck"][0]          # spine top / neck base
        self.neck1 = B["head"][0]          # neck top
        self.sh = {s: B["upper_arm." + s][0] for s in "LR"}
        self.el = {s: B["forearm." + s][0] for s in "LR"}
        self.wr = {s: B["hand." + s][0] for s in "LR"}
        self.ht = {s: B["hand." + s][1] for s in "LR"}
        self.hip = {s: B["thigh." + s][0] for s in "LR"}
        self.kn = {s: B["shin." + s][0] for s in "LR"}
        self.an = {s: B["foot." + s][0] for s in "LR"}
        self.ball = {s: B["toe." + s][0] for s in "LR"}
        self.toe = {s: B["toe." + s][1] for s in "LR"}
        h = self.neck1.z
        self.scale = h / 1.457
        self.hr = 0.150 * (self.scale ** 0.55) * (1.04 if sex == "male" else 1.0)  # head radius (stylised: big heads)
        self.hc = Vector((0, self.neck1.y + 0.012, self.neck1.z + self.hr * 0.86))  # elder rig: neck leans forward
        self.w = {"slim": 0.92, "average": 1.0, "athletic": 1.06}.get(build, 1.0)
        self.child = kind == "child"
        self.elder = kind == "elder"

    def lean(self, z):
        hz, st = self.hips.z, self.neck0.z
        return self.neck0.y * max(0.0, min(1.0, (z - hz) / max(0.01, st - hz))) ** 1.5


# ------------------------------------------------------------------------------------------------ head
HEAD_SHAPES = {
    # (rx, ry, rz) scale, jaw taper, squareness, cheek fullness
    "oval": (0.93, 1.0, 1.06, 0.20, 0.0, 0.0),
    "round": (1.0, 1.0, 0.99, 0.08, 0.0, 0.06),
    "angular": (0.95, 0.98, 1.06, 0.10, 0.45, 0.0),
}


def head_shape(kind):
    if kind == "envelope":  # b40 POLISH2: the outside of every head shape (a hair part is worn over any face part)
        fns = [head_shape(k) for k in HEAD_SHAPES]

        def env(d):
            qs = [fn(d) for fn in fns]
            return max(qs, key=lambda q: q.length)
        return env
    sx, sy, sz, jaw, sq, full = HEAD_SHAPES[kind]

    def f(d):
        p = Vector(d)
        if sq > 0:
            m = max(abs(p.x), abs(p.y), abs(p.z), 1e-6)
            c = p / m
            c = c.normalized() * (1.0 + 0.0)
            p = p.lerp(Vector((c.x * 0.88, c.y * 0.9, c.z * 0.92)), sq)
        if p.z < 0:
            k = 1.0 - jaw * min(1.0, -p.z * 1.3)
            p.x *= k
            p.y = p.y * (1.0 - jaw * 0.3 * min(1.0, -p.z)) + (0.04 * -p.z if p.y > 0 else 0)
        if full and p.y > 0 and -0.6 < p.z < 0.2:
            p.x *= 1.0 + full
        if p.y < 0 and p.z > -0.3:  # cranium a touch fuller behind
            p.y *= 1.06
        return Vector((p.x * sx, p.y * sy, p.z * sz))
    return f


def dirv(az, el):
    az, el = math.radians(az), math.radians(el)
    return Vector((math.cos(el) * math.sin(az), math.cos(el) * math.cos(az), math.sin(el)))


def head(rig, face, lod):
    """face_<face>: head shape + features. face in oval, round, angular, freckles, glasses, beard."""
    shape_kind = {"freckles": "oval", "glasses": "oval", "beard": "angular", "stubble": "angular"}.get(face, face)
    manly = face == "stubble"  # b40 CHAR2: square jaw, heavy straight brows, no blush, stubble shadow (Steve: long hair, still a man)
    if rig.child:
        shape_kind = "round" if face in ("round", "freckles") else "oval"
    p = Part("face_" + face)
    hr = rig.hr
    shp = head_shape(shape_kind)
    c = rig.hc
    W = {"head": 1.0}
    blush = Paint("#FFD9D2", CH_SKIN)
    useg, vseg = (14, 10) if lod == 0 else (8, 5)

    def skin_paint(d):
        return SKIN
    head_faces = ellipsoid(p, c, (hr, hr, hr), useg, vseg, skin_paint, W, shape=shp)
    import bmesh
    bmesh.ops.recalc_face_normals(p.bm, faces=head_faces)
    surf = Surface(p)
    # ears (both LODs: they make the head read as a head at distance)
    for sx in (-1, 1):
        q, n = surf.at(c, dirv(90 * sx, -4))
        ell = ellipsoid(p, q + n * 0.004, (0.016, 0.026, 0.034) if lod == 0 else (0.016, 0.024, 0.032), 6 if lod == 0 else 4, 4 if lod == 0 else 2,
                        lambda d: SKIN.darker(0.93), W)
        bmesh.ops.recalc_face_normals(p.bm, faces=ell)
    up = Vector((0, 0, 1))
    eye_az, eye_el = (24, -3) if not rig.child else (26, -6)
    ew, eh = (0.030, 0.040) if not rig.child else (0.032, 0.042)
    ew *= hr / 0.142
    eh *= hr / 0.142
    if lod == 0:
        for sx in (-1, 1):
            q, n = surf.at(c, dirv(eye_az * sx, eye_el))
            disk(p, q, n, up, ew, eh, 8, Paint("#1E1612"), W, off=0.0025)
            q2, n2 = surf.at(c, dirv(eye_az * sx + 4 * sx, eye_el + 4))
            disk(p, q2, n2, up, ew * 0.32, eh * 0.28, 5, Paint("#FFFFFF"), W, off=0.0040)
        for sx in (-1, 1) if not manly else ():  # soft round cheeks
            q, n = surf.at(c, dirv(40 * sx, -17))
            disk(p, q, n, up, 0.034 * hr / 0.142, 0.022 * hr / 0.142, 8, blush, W, off=0.0018)
        if rig.sex == "female" and not manly:  # a lash flick at the outer top of each eye
            for sx in (-1, 1):
                pts, ns = [], []
                for az, el in ((eye_az + 6, eye_el + 7), (eye_az + 13, eye_el + 9.5)):
                    q, n = surf.at(c, dirv(az * sx, el))
                    pts.append(q + n * 0.0025)
                    ns.append(n)
                strip(p, pts, ns, 0.0055, 0.004, Paint("#1E1612"), W)
        # brows: thick hair-coloured slabs that read at stage distance
        for sx in (-1, 1):
            pts, ns = [], []
            arc = [(12, 14), (22, 17.5), (33, 15)] if face != "angular" and shape_kind != "angular" else [(11, 14), (22, 16), (34, 14.5)]
            if manly:
                arc = [(10, 12.5), (22, 14), (34, 12.5)]  # low, straight
            for az, el in arc:
                q, n = surf.at(c, dirv(az * sx, el + (2 if rig.child else 0)))
                pts.append(q + n * 0.002)
                ns.append(n)
            if sx < 0:
                pts.reverse(); ns.reverse()
            bw = 0.018 if rig.sex == "male" and not rig.child else 0.015
            if manly:
                bw = 0.024
            strip(p, pts, ns, bw * hr / 0.142, 0.009, Paint("#6A6A6A", CH_HAIR, 1.0), W)
        # nose: a small soft wedge
        q, n = surf.at(c, dirv(0, -14))
        nose = ellipsoid(p, q + n * 0.004, (0.016, 0.018, 0.022), 6, 3, lambda d: SKIN.darker(0.97), W)
        bmesh.ops.recalc_face_normals(p.bm, faces=nose)
        # mouth: a short smile
        pts, ns = [], []
        for az, el in [(-15, -30), (-6, -33.5), (6, -33.5), (15, -30)]:
            q, n = surf.at(c, dirv(az, el))
            pts.append(q + n * 0.002)
            ns.append(n)
        mouth_off = 0.0
        if face == "beard":
            mouth_off = 0.022
            pts = [q + n * mouth_off for q, n in zip(pts, ns)]
        strip(p, pts, ns, 0.0075, 0.005, Paint("#7E3A34"), W)
        if face == "freckles":
            import random
            rnd = random.Random(7)
            for sx in (-1, 1):
                for k in range(5):
                    q, n = surf.at(c, dirv(sx * (30 + rnd.uniform(-9, 9)), -12 + rnd.uniform(-6, 5)))
                    disk(p, q, n, up, 0.006, 0.006, 4, Paint("#B07050", CH_SKIN), W, off=0.0022)
    else:
        # LOD1: one dark band for the eyes, one for the brows (still read as a face at 40-60 m)
        for sx in (-1, 1):
            q, n = surf.at(c, dirv(eye_az * sx, eye_el))
            disk(p, q, n, up, ew * 1.1, eh, 4, Paint("#1E1612"), W, off=0.003)
            q, n = surf.at(c, dirv(22 * sx, 16))
            disk(p, q, n, up, 0.045, 0.016, 4, Paint("#7A7A7A", CH_HAIR), W, off=0.003)
    if face == "glasses":
        rimp = Paint("#2A2522")
        for sx in (-1, 1):
            q, n = surf.at(c, dirv(eye_az * sx, eye_el))
            ctr = q + n * 0.016
            x = up.cross(n).normalized()
            y = n.cross(x).normalized()
            rr = []
            K = 8 if lod == 0 else 4
            for k in range(K):
                a = 2 * math.pi * k / K
                rr.append(dict(p=ctr + x * math.cos(a) * 0.034 + y * math.sin(a) * 0.027, rx=0.0035, ry=0.0035, w=W))
            rr.append(dict(rr[0]))
            rr[-1]["p"] = rr[0]["p"] + (rr[1]["p"] - rr[0]["p"]) * 0.001
            tube(p, rr, 4, [rimp] * (len(rr) - 1))
            # temple arm back to the ear
            qe, ne = surf.at(c, dirv(88 * sx, 0))
            tube(p, [dict(p=ctr + x * 0.034 * (1 if sx > 0 else -1) * (1 if x.x * sx > 0 else -1), rx=0.003, ry=0.003, w=W),
                     dict(p=qe + ne * 0.006, rx=0.003, ry=0.003, w=W)], 4, [rimp])
        ql, nl = surf.at(c, dirv(-8, eye_el + 2))
        qr, nr = surf.at(c, dirv(8, eye_el + 2))
        tube(p, [dict(p=ql + nl * 0.016, rx=0.003, ry=0.003, w=W), dict(p=qr + nr * 0.016, rx=0.003, ry=0.003, w=W)], 4, [rimp])
    if face == "beard":
        beard(p, rig, shp, lod, W)
    if manly:
        stubble(p, rig, shp, lod, W)
    return p


def _outward(p, fs, c):
    """b40 POLISH2: recalc_face_normals guesses inward on an open shell patch (stubble, beard), so Godot back-face
    culled it and it never showed. Point every face away from the head centre c instead."""
    import bmesh
    fs = [f for f in fs if f is not None and f.is_valid]
    for f in fs:
        f.normal_update()
    flip = [f for f in fs if f.normal.dot(f.calc_center_median() - c) < 0]
    if flip:
        bmesh.ops.reverse_faces(p.bm, faces=flip)


def stubble(p, rig, shp, lod, W):
    """A thin skin-tinted shadow over the jaw, chin and upper lip (darker than the skin, so any hair colour works)."""
    import bmesh
    hr, c = rig.hr, rig.hc
    sp = Paint("#DCCDC2", CH_SKIN)  # b40 POLISH2: light (it read as a full dark beard once the shell faced out)

    def keep(d):
        az = math.degrees(math.atan2(d.x, d.y))
        el = math.degrees(math.asin(max(-1, min(1, d.z))))
        if abs(az) > 92 or el > -17 - 9 * (1 - abs(az) / 92):  # jaw, chin and upper lip; not the cheeks
            return None
        return sp

    def shape(d):
        return shp(d) * 1.012
    fs = ellipsoid(p, c, (hr, hr, hr), 14 if lod == 0 else 8, 10 if lod == 0 else 5, keep, W, shape=shape)
    _outward(p, fs, c)


def beard(p, rig, shp, lod, W):
    import bmesh
    hr, c = rig.hr, rig.hc
    hp = Paint("#FFFFFF", CH_HAIR, 0.92)

    def keep(d):
        az = math.degrees(math.atan2(d.x, d.y))
        el = math.degrees(math.asin(max(-1, min(1, d.z))))
        if abs(az) > 98:
            return None
        if el > -8 - 14 * (1 - abs(az) / 98):  # jaw line up to the sideburns
            if not (abs(az) > 70 and el < 8):
                return None
        if abs(az) < 26 and -30 > el > -40:  # mouth gap (the mouth sits on top)
            return hp
        return hp

    def shape(d):
        q = shp(d)
        return q * (1.0 + 0.16 * max(0.0, -d.z))
    fs = ellipsoid(p, c, (hr, hr, hr), 14 if lod == 0 else 8, 10 if lod == 0 else 5, keep, W, shape=shape)
    _outward(p, fs, c)


# ------------------------------------------------------------------------------------------------ hair
def _hl(az, f, s, k, tilt=0.0):
    """hairline elevation (radians) at azimuth az (radians, 0 = front); tilt sweeps the fringe to one side."""
    A = ((f + k) / 2 + s) / 2
    Bc = (f - k) / 2
    C = ((f + k) / 2 - s) / 2
    return A + Bc * math.cos(az) + C * math.cos(2 * az) + tilt * math.sin(az) * max(0.0, math.cos(az))


def shell(p, rig, line, thick, paint, lod, W, deform=None, shape_kind="envelope", res=None, band=None):
    """Hair cap: a shell over the head down to the hairline (f, s, k elevations in degrees), closed back to the scalp.
    b40 POLISH2: built over the envelope of every head shape (it was the oval: a round face's temples and an angular
    face's corners poked through the thin caps), plus a facet margin so the low-poly cap's flat faces clear the scalp."""
    import bmesh
    hr, c = rig.hr, rig.hc
    shp = head_shape(shape_kind)
    facet = (0.012 if lod == 0 else 0.05) if shape_kind == "envelope" else 0.0  # x hr: flat faces sag inside the vertices
    f, s, k = (math.radians(x) for x in line[:3])
    tilt = math.radians(line[3]) if len(line) > 3 else 0.0

    def keep(d):
        az = math.atan2(d.x, d.y)
        el = math.asin(max(-1, min(1, d.z)))
        if band and not band(math.degrees(az), math.degrees(el)):
            return None
        if el < _hl(az, f, s, k, tilt):
            return None
        return paint(d) if callable(paint) else paint

    def shape(d):
        q = shp(d)
        t = thick(d) if callable(thick) else thick
        q = q * (1.0 + t / hr + facet)
        if deform:
            q = deform(d, q)
        return q
    useg, vseg = res or ((18, 12) if lod == 0 else (10, 6))
    outer = ellipsoid(p, c, (hr, hr, hr), useg, vseg, keep, W, shape=shape)
    # close the open hairline edge back down to the scalp so the cap reads as a solid volume
    edges = set()
    for fc in outer:
        for e in fc.edges:
            if sum(1 for lf in e.link_faces if lf in outer) == 1:
                edges.add(e)
    inner = {}
    newf = []
    for e in edges:
        vs = []
        for v in e.verts:
            if v not in inner:
                d = (v.co - c)
                d = Vector((d.x / hr, d.y / hr, d.z / hr))
                # back toward the head surface along the radial direction
                q = shp(d.normalized())
                inner[v] = p.vert(c + q * hr * 0.985, W)
            vs.append(inner[v])
        fc = [lf for lf in e.link_faces if lf in outer][0]
        # traverse the edge opposite to its use in the outer face
        lp = [l for l in fc.loops if l.edge == e][0]
        a, b = lp.vert, lp.link_loop_next.vert
        nf = p.face([b, a, inner[a], inner[b]], paint(Vector((0, 0, 0))) .darker(0.8) if callable(paint) else paint.darker(0.8))
        if nf:
            newf.append(nf)
    allf = outer + newf
    bmesh.ops.recalc_face_normals(p.bm, faces=allf)
    # a cap is open: make sure it faces away from the head centre (recalc can pick inward on a thin shell)
    if allf:
        out = sum(((f.calc_center_median() - c).normalized().dot(f.normal) for f in outer), 0.0)
        if out < 0:
            bmesh.ops.reverse_faces(p.bm, faces=allf)
    return allf


def curtain(p, rig, az0, az1, z_top, z_bot, rad, thick, paint, lod, w_fn, segs=None, curl=0.0, yoff=0.0):
    """A hanging sheet of hair round the back/sides (long, bob): a thick open cylinder band from z_top down to
    z_bot(az) (callable or number), radius rad(az, s) -> (rx, ry) about the head centre axis, closed on all edges."""
    import bmesh
    c = rig.hc
    nu = segs[0] if segs else (14 if lod == 0 else 7)
    nv = segs[1] if segs else (4 if lod == 0 else 2)
    outer, inner = [], []
    for j in range(nv + 1):
        s = j / nv
        ro, ri = [], []
        for i in range(nu + 1):
            az = math.radians(az0 + (az1 - az0) * i / nu)
            zb = z_bot(math.degrees(az)) if callable(z_bot) else z_bot
            z = lerp(z_top, zb, s)
            rx, ry = rad(math.degrees(az), s)
            if curl and s == 1.0:
                rx -= curl
                ry -= curl
            pc = Vector((c.x, c.y + yoff * s, z))
            d = Vector((math.sin(az), math.cos(az), 0))
            po = pc + Vector((d.x * rx, d.y * ry, 0))
            pi = pc + Vector((d.x * (rx - thick), d.y * (ry - thick), 0))
            w = w_fn(z)
            ro.append(p.vert(po, w))
            ri.append(p.vert(pi, w))
        outer.append(ro)
        inner.append(ri)
    fs = []
    for j in range(nv):
        for i in range(nu):
            pt = paint.darker(1.0 - 0.12 * (j / nv))
            fs.append(p.face([outer[j][i], outer[j][i + 1], outer[j + 1][i + 1], outer[j + 1][i]], pt))
            fs.append(p.face([inner[j][i + 1], inner[j][i], inner[j + 1][i], inner[j + 1][i + 1]], pt.darker(0.75)))
    for i in range(nu):  # bottom edge
        fs.append(p.face([outer[nv][i], outer[nv][i + 1], inner[nv][i + 1], inner[nv][i]], paint.darker(0.8)))
        fs.append(p.face([inner[0][i], inner[0][i + 1], outer[0][i + 1], outer[0][i]], paint.darker(0.8)))
    for j in range(nv):  # side edges
        fs.append(p.face([outer[j][0], outer[j + 1][0], inner[j + 1][0], inner[j][0]], paint.darker(0.85)))
        fs.append(p.face([inner[j][nu], inner[j + 1][nu], outer[j + 1][nu], outer[j][nu]], paint.darker(0.85)))
    fs = [f for f in fs if f]
    bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    return fs


HAIR_STYLES = ["crop", "swept", "long", "bob", "bun", "ponytail", "curls", "afro", "bald", "cap", "wavy", "lowbun", "mane"]


def hair(rig, style, lod):
    import bmesh
    p = Part("hair_" + style)
    hr, c = rig.hr, rig.hc
    W = {"head": 1.0}
    hp = Paint("#FFFFFF", CH_HAIR, 1.0)

    def topshade(d):
        return hp if d.z > -0.1 else hp.darker(0.92)

    def w_hang(z):  # hanging hair follows the head, the ends lean on the upper back
        t = max(0.0, min(1.0, (rig.neck1.z - z) / max(0.05, rig.neck1.z - rig.sh["L"].z + 0.12)))
        return {"head": 1.0 - 0.6 * t, "neck": 0.3 * t, "spine": 0.3 * t} if t > 0 else {"head": 1.0}

    if style == "crop":
        shell(p, rig, (30, 6, -24, 14), lambda d: hr * (0.10 + 0.12 * max(0.0, d.z)), topshade, lod, W)
    elif style == "swept":
        def deform(d, q):
            if d.y > 0.1 and d.z > 0.35:
                q = q + Vector((0.0, 0.05 * d.y, 0.16 * d.y * d.z))  # front lift
            if d.x < -0.2 and d.z > 0.0:
                q = q + Vector((-0.04, 0, 0.05)) * (-d.x)  # fuller on the parted-over side
            return q
        shell(p, rig, (30, 4, -26, 12), lambda d: hr * (0.13 + 0.12 * max(0.0, d.z)), topshade, lod, W, deform=deform)
    elif style in ("long", "bob", "under_long", "under_bob", "mane"):
        mane = style == "mane"  # b40 CHAR2: Steve's rocker mane: long, swept back off a bare forehead (no fringe)
        is_long = style.endswith("long") or mane
        if not style.startswith("under_"):
            def fringe(d, q):
                if is_long and d.y > 0.3 and d.z > 0.2:  # centre part: a little dip
                    q = q + Vector((0, 0, -0.03 * max(0.0, 1 - abs(d.x) * 6)))
                return q
            shell(p, rig, (46, -26, -60) if mane else (17 if not is_long else 22, -32, -60),
                  lambda d: hr * (0.20 + 0.06 * max(0.0, d.z)), topshade, lod, W, deform=fringe)
        if is_long:
            zb_side = rig.sh["L"].z - 0.06 * rig.scale
            zb_back = rig.sh["L"].z - 0.16 * rig.scale

            def zb(az):
                return lerp(zb_side, zb_back, min(1.0, (abs(az) - 70) / 90.0) if abs(az) < 180 else 1.0)

            def rad(az, s):
                r = hr * (1.12 + 0.16 * s)
                return (r * 0.98, r * 1.02)
            curtain(p, rig, 68, 292, c.z + 0.1 * hr, lambda az: zb(az if az <= 180 else 360 - az), rad, 0.022, hp, lod, w_hang,
                    yoff=-0.025)
        else:
            def rad(az, s):
                r = hr * (1.16 + 0.10 * s)
                return (r, r * 1.03)
            curtain(p, rig, 62, 298, c.z + 0.05 * hr, c.z - 0.78 * hr, rad, 0.024, hp, lod, lambda z: {"head": 1.0}, curl=0.012)
    elif style in ("bun", "ponytail", "under_ponytail"):
        if not style.startswith("under_"):
            def pulled(d, q):
                return q
            line = (27, 4, -30, 16) if style == "ponytail" else (34, 4, -30, 6)
            shell(p, rig, line, lambda d: hr * (0.09 + 0.05 * max(0.0, d.z)), topshade, lod, W, deform=pulled)
        if style == "bun":
            dvec = dirv(180, 74)
            bc = c + Vector((dvec.x * hr * 1.08, dvec.y * hr * 1.08, dvec.z * hr * 1.1))
            br = hr * 0.56
            fs = ellipsoid(p, bc, (br, br * 0.92, br * 0.88), 10 if lod == 0 else 6, 7 if lod == 0 else 4,
                           lambda d: hp if d.z > -0.3 else hp.darker(0.85), W)
            bmesh.ops.recalc_face_normals(p.bm, faces=fs)
            if lod == 0:  # the wrap where the bun meets the head, and a twist line
                ax = (bc - c).normalized()
                base = bc - ax * br * 0.55
                rings = [dict(p=base - ax * 0.012, rx=br * 0.78, ry=br * 0.78, w=W), dict(p=base + ax * 0.012, rx=br * 0.82, ry=br * 0.82, w=W)]
                tube(p, rings, 10, [hp.darker(0.82)], cap0=True, cap1=False)
        else:
            dvec = dirv(180, 46)
            p0 = c + dvec * hr * 1.06
            sc = rig.scale
            pts = [p0, p0 + V(0.004, -0.06, 0.03) * sc, p0 + V(0.02, -0.11, -0.08) * sc, p0 + V(0.035, -0.1, -0.24) * sc]
            rr = [0.036, 0.048, 0.042, 0.012]
            rings = []
            for i, q in enumerate(pts):
                rings.append(dict(p=q, rx=rr[i] * sc, ry=rr[i] * 0.85 * sc, w=w_hang(q.z) if i > 1 else {"head": 1.0}))
            tube(p, rings, 8 if lod == 0 else 5, [hp, hp.darker(0.95), hp.darker(0.9)], cap0=True, cap1=0.01)
            if lod == 0 and not style.startswith("under_"):
                tube(p, [dict(p=p0 + V(0, 0.004, 0), rx=0.024 * sc, ry=0.024 * sc, w={"head": 1.0}),
                         dict(p=p0 + V(0, -0.018, -0.012) * sc, rx=0.026 * sc, ry=0.026 * sc, w={"head": 1.0})], 6,
                     [Paint("#C0392B", CH_ACCENT)], cap0=False, cap1=False)
    elif style == "wavy":  # b40 CHAR2: voluminous long waves with a side-swept fringe (Shannon, Cameron)
        def swept(d, q):
            if d.y > 0.1 and d.z > 0.2:
                q = q + Vector((0.05 * d.y, 0.02 * d.y, 0.07 * d.y * d.z))  # fringe lifted and swept to one side
            if abs(d.x) > 0.5 and d.z > -0.2:
                q = q + Vector((0.04 * d.x, 0, 0))  # side volume
            return q * (1.0 + 0.06 * max(0.0, d.z))  # crown volume
        shell(p, rig, (22, -30, -60, 14), lambda d: hr * (0.28 + 0.10 * max(0.0, d.z)), topshade, lod, W, deform=swept)
        zb_side = rig.sh["L"].z - 0.06 * rig.scale
        zb_back = rig.sh["L"].z - 0.18 * rig.scale

        def zbw(az):  # a scalloped hem
            return lerp(zb_side, zb_back, min(1.0, (abs(az) - 70) / 90.0) if abs(az) < 180 else 1.0) + 0.025 * rig.scale * math.sin(math.radians(az) * 9)

        def radw(az, s):  # big and full toward the ends, with deep ripples: waves you can read at 9 m
            r = hr * (1.22 + 0.42 * s) + hr * 0.13 * min(1.0, s * 1.6) * math.sin(math.radians(az) * 6 + s * 4.0)
            return (r * 0.98, r * 1.02)
        curtain(p, rig, 62, 298, c.z + 0.12 * hr, lambda az: zbw(az if az <= 180 else 360 - az), radw, 0.03, hp, lod, w_hang,
                segs=(24, 5) if lod == 0 else (10, 2), curl=0.02, yoff=-0.035)
    elif style == "lowbun":  # b40 CHAR2: hair pulled back into a low messy bun at the nape (Mary under her helmet)
        shell(p, rig, (32, 2, -34, 4), lambda d: hr * (0.10 + 0.05 * max(0.0, d.z)), topshade, lod, W)
        dvec = dirv(180, -30)
        bc = c + Vector((dvec.x * hr * 1.0, dvec.y * hr * 1.0, dvec.z * hr * 1.0))
        br = hr * 0.42
        fs = ellipsoid(p, bc, (br * 1.05, br * 0.85, br * 0.8), 9 if lod == 0 else 5, 6 if lod == 0 else 3,
                       lambda d: hp if d.z > -0.3 else hp.darker(0.85), W)
        bmesh.ops.recalc_face_normals(p.bm, faces=fs)
        if lod == 0:  # loose wisps by the ears and a second lump: messy
            for sx in (-1, 1):
                q = c + dirv(96 * sx, -30) * hr * 1.06
                box(p, q, (0.012, 0.03, 0.09 * rig.scale), hp.darker(0.9), W)
            fs = ellipsoid(p, bc + Vector((0.03 * rig.scale, -0.02, 0.03)), (br * 0.55, br * 0.5, br * 0.5), 6, 4, lambda d: hp.darker(0.93), W)
            bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    elif style == "curls":
        shell(p, rig, (24, 0, -30), lambda d: hr * 0.20, topshade, lod, W)
        import random
        rnd = random.Random(3)
        n = 22 if lod == 0 else 8
        gold = math.pi * (3 - math.sqrt(5))
        NN = n * 3
        for i in range(NN):
            z = 1 - (i / (NN - 1)) * 1.6
            r = math.sqrt(max(0, 1 - z * z))
            d = Vector((math.cos(i * gold) * r, math.sin(i * gold) * r, z))
            az = math.atan2(d.x, d.y)
            el = math.asin(z)
            if el < _hl(az, math.radians(30), math.radians(8), math.radians(-24)):
                continue
            n -= 1
            if n < 0:
                break
            q = c + head_shape("oval")(d) * hr * 1.2
            lr = hr * rnd.uniform(0.2, 0.27)
            fs = ellipsoid(p, q, (lr, lr, lr), 6 if lod == 0 else 4, 4 if lod == 0 else 2, lambda dd: hp.darker(rnd.uniform(0.9, 1.0)), W)
            bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    elif style == "afro":
        shell(p, rig, (24, -4, -26), lambda d: hr * (0.30 + 0.62 * max(0.0, d.z + 0.25) - 0.1 * max(0.0, d.y)), topshade, lod, W,
              res=((16, 12) if lod == 0 else (10, 6)))
    elif style == "bald":
        shell(p, rig, (90, -24, -30), lambda d: hr * 0.07, hp.darker(0.95), lod, W,
              band=lambda az, el: abs(az) > 66 and el < 12)
    elif style == "cap":
        capp = Paint("#C23B33", CH_ACCENT)
        shell(p, rig, (30, 10, -14), lambda d: hr * 0.12, lambda d: capp, lod, W)
        shell(p, rig, (90, -12, -32), lambda d: hr * 0.10, hp, lod, W, band=lambda az, el: abs(az) > 60 and el < 14)
        # brim
        q = c + dirv(0, 28) * hr * 1.08
        rot = Matrix.Rotation(math.radians(-14), 3, "X")
        box(p, q + V(0, hr * 0.38, -hr * 0.05), (hr * 1.35, hr * 0.85, 0.012), capp.darker(0.9), W, rot=rot, taper=(0.92, 0.95))
        if lod == 0:
            ellipsoid(p, c + V(0, 0, hr * 1.13), (0.012, 0.012, 0.008), 4, 2, lambda d: capp, W)
    elif style == "tucked":
        shell(p, rig, (32, 6, -24), lambda d: hr * 0.06, hp, lod, W)
    return p


# ------------------------------------------------------------------------------------------------ body + outfits
def P(spec, default_ch=CH_NONE):
    """'O:#hex' outfit-tinted, 'A:#hex' accent-tinted, '#hex' authored, 'S' skin."""
    if isinstance(spec, Paint):
        return spec
    if spec == "S":
        return SKIN
    if spec.startswith("O:"):
        return Paint(spec[2:], CH_OUTFIT)
    if spec.startswith("A:"):
        return Paint(spec[2:], CH_ACCENT)
    return Paint(spec, default_ch)


# Outfits. top / bottom / shoe paints; sleeve: none|short|long; legs: long|shorts|knee|skirt|coat.
OUTFITS = {
    "casual": dict(top="O:#EDE6D6", bottom="#3E5A82", shoe="sneaker", sleeve="short", legs="long", belt="#5A3C28"),
    "business": dict(top="O:#2E3F5C", bottom="O:#2E3F5C", bottom_shade=0.86, shoe="leather", sleeve="long", legs="long", jacket=True),
    "cycling": dict(top="O:#3A8F5C", bottom="#1E1E24", shoe="cleat", sleeve="short", legs="knee", stripe="#F2F2EE", socks="#F2F2EE"),
    "furman": dict(top="O:#582C83", bottom="#5C5C66", shoe="sneaker", sleeve="long", legs="long", band="#F2F2EE", hood=True, backpack="#33333B"),
    "hoodie": dict(top="O:#4F7F4A", bottom="#3E5A82", shoe="sneaker", sleeve="long", legs="long", hood=True, pocket=True),
    "jogger": dict(top="O:#E8743A", bottom="#22222A", shoe="runner", sleeve="short", legs="shorts", socks="#F2F2EE"),
    "runner": dict(top="O:#E85A6A", bottom="#22222A", shoe="runner", sleeve="none", legs="shorts"),
    "skater": dict(top="O:#D9A13B", bottom="#4A4A52", shoe="skate", sleeve="short", legs="long", stripe="#2A2A30", pads=True),
    "sundress": dict(top="O:#E58F8F", bottom="O:#E58F8F", shoe="sandal", sleeve="none", legs="skirt"),
    "flannel": dict(top="O:#B03A2E", bottom="#3E5A82", shoe="boot", sleeve="long", legs="long", check="#3A2020", belt="#5A3C28"),
    "rainshell": dict(top="O:#E5C23A", bottom="#2E3440", shoe="boot", sleeve="long", legs="long", hood=True, zip="#2A2A2A"),
    "volunteer": dict(top="#8C8C88", bottom="#C8B58A", shoe="boot", sleeve="short", legs="long", vest="O:#F28A2E", reflect="#E8E8E0"),
    "wintercoat": dict(top="O:#6B3A3A", bottom="#2E3038", shoe="boot", sleeve="long", legs="coat", scarf="A:#D9B84A"),
    "barista": dict(top="#EFE6D2", bottom="#2E3038", shoe="leather", sleeve="short", legs="long", apron="O:#2F6B47"),
    "biketaxi": dict(top="O:#B5D334", bottom="#1E1E24", shoe="cleat", sleeve="short", legs="knee", stripe="#1E1E24", gloves="#1E1E24"),
    "gardener": dict(top="O:#5E8C4A", bottom="#B59A6A", shoe="boot", sleeve="short", legs="long", overalls="#B59A6A", gloves="#C9B07A"),
    "trolley": dict(top="#F4F2EC", bottom="#232E4A", shoe="leather", sleeve="long", legs="long", vest="O:#B3282D", tie="#232E4A"),
    "cardigan": dict(top="O:#6A4C7E", bottom="#3A3A48", shoe="leather", sleeve="long", legs="skirt", skirt="#3A3A48", blouse="#EFE6D2", midi=True),
    "blazer": dict(top="O:#3E5C76", bottom="#2E3038", shoe="leather", sleeve="long", legs="long", jacket=True, belt="#2A1C14"),
    "blazer_skirt": dict(top="O:#1E1E24", bottom="#1E1E24", shoe="leather", sleeve="long", legs="skirt", skirt="#1E1E24", jacket=True,
                         shirt="A:#1E8FD8", tights="#2A2628"),
    # b40 CHAR2 (from Bennett's reference photos): Steve's henley + jeans, Tina's sleeveless vest top, Cameron's pantsuit
    "henley": dict(top="O:#5F7FA8", bottom="#46658F", shoe="boot", sleeve="long", legs="long", belt="#5A3C28", blouse="#F2F0EA",
                   cuffs="#1E1C1C"),
    "vest_top": dict(top="O:#8A8C90", bottom="#2E3038", shoe="leather", sleeve="none", legs="long", blouse="S", buttons="#3A3A40"),
    "pantsuit": dict(top="O:#3CC46A", bottom="O:#3CC46A", bottom_shade=0.94, shoe="leather", sleeve="long", legs="long", jacket=True,
                     shirt="#1E1E24"),
    "uniform": dict(top="O:#8FA98A", bottom="#C8B58A", shoe="leather", sleeve="short", legs="long", collar=True, belt="#3A2A20"),
}
SHOES = {"sneaker": ("#F2F2EE", "#C9C9C4"), "leather": ("#4A2F22", "#2A1C14"), "cleat": ("#2A2A2E", "#F2F2EE"),
         "runner": ("#3AC0E0", "#F2F2EE"), "skate": ("#2A2A30", "#F2F2EE"), "sandal": ("S", "#8A5A3A"), "boot": ("#6A4A32", "#2A1C14")}


LEG_IN = (0.70, 0.84, 0.88)  # the Codex rigs stand wide: legs drawn inward of their bones (top, knee, ankle)


def torso_rings(rig, loose=0.0):
    hz = rig.hips.z
    st = rig.neck0.z
    shx = abs(rig.sh["L"].x)
    hx = abs(rig.hip["L"].x)
    f = rig.sex == "female" and not rig.child
    w = rig.w
    sc = rig.scale
    L = loose
    R = [
        ("crotch", hz - 0.10 * sc, hx * LEG_IN[0] * 0.75 + L, 0.085 * sc + L, 0.0),
        ("hip", hz, hx * LEG_IN[0] + 0.07 * sc + L, (0.11 if f else 0.103) * sc + L, -0.004),
        ("waist", hz + 0.12 * sc, (0.150 if f else 0.168) * sc * w + L, 0.094 * sc * w + L, 0.0),
        ("chest", lerp(hz, st, 0.52), (0.163 if f else 0.182) * sc * w + L, (0.100 if f else 0.106) * sc * w + L, 0.004),
        ("bust", lerp(hz, st, 0.74), (0.172 if f else 0.192) * sc * w + L, (0.118 if f else 0.108) * sc * w + L, 0.012 if f else 0.006),
        ("shoulder", rig.sh["L"].z - 0.012 * sc, shx + 0.006 * sc * w + L, 0.092 * sc * w + L, 0.0),
        ("top", lerp(rig.sh["L"].z, st, 0.55), shx * 0.74 + L, 0.078 * sc + L, -0.004),
        ("collar", st + 0.014 * sc, 0.054 * sc + L * 0.5, 0.048 * sc + L * 0.5, 0.004),
    ]
    out = []
    for name, z, rx, ry, yo in R:
        if z <= hz + 0.02:
            wt = {"hips": 1.0}
        elif z < hz + 0.2:
            wt = {"hips": 0.4, "spine": 0.6}
        elif name == "collar":
            wt = {"spine": 0.7, "neck": 0.3}
        else:
            wt = {"spine": 1.0}
        lean = rig.neck0.y * max(0.0, min(1.0, (z - hz) / max(0.01, st - hz))) ** 1.5  # follow a stooped spine
        out.append(dict(name=name, p=Vector((0, yo + lean, z)), rx=rx, ry=ry, w=wt))
    return out


def limb(rig, side, kind, cloth_end, cloth, skin, lod, loose=0.012, hem=True, extra_r=0.0):
    """kind arm|leg. cloth_end: 0..1 fraction of the limb covered by cloth (from the top). Returns ring list + paints."""
    sc = rig.scale
    if kind == "arm":
        a, b, c = rig.sh[side], rig.el[side], rig.wr[side]
        bones = ("upper_arm." + side, "forearm." + side, "hand." + side)
        r = [0.050, 0.045, 0.040, 0.036, 0.031]
        top = a + Vector((-0.016 if a.x > 0 else 0.016, 0, -0.012))
        pts = [(0.0, top, {"spine": 0.25, bones[0]: 0.75}), (0.25, a.lerp(b, 0.45), {bones[0]: 1}), (0.5, b, {bones[0]: 0.5, bones[1]: 0.5}),
               (0.75, b.lerp(c, 0.5), {bones[1]: 1}), (1.0, c + (c - b).normalized() * 0.01, {bones[1]: 0.6, bones[2]: 0.4})]
    else:
        a, b, c = rig.hip[side], rig.kn[side], rig.an[side]
        bones = ("thigh." + side, "shin." + side, "foot." + side)
        r = [0.074, 0.070, 0.054, 0.056, 0.040]
        if rig.sex == "female" and not rig.child:
            r = [0.072, 0.067, 0.050, 0.054, 0.037]
        top = a + Vector((0, 0, 0.0))
        pts = [(0.0, top, {"hips": 0.4, bones[0]: 0.6}), (0.25, a.lerp(b, 0.5), {bones[0]: 1}), (0.5, b, {bones[0]: 0.5, bones[1]: 0.5}),
               (0.75, b.lerp(c, 0.45), {bones[1]: 1}), (1.0, c + Vector((0, 0.004, -0.035 * sc)), {bones[1]: 0.7, bones[2]: 0.3})]
    r = [x * sc * (rig.w if kind == "arm" else 1.0) for x in r]

    def at(t):
        for i in range(len(pts) - 1):
            t0, p0, w0 = pts[i]
            t1, p1, w1 = pts[i + 1]
            if t0 <= t <= t1:
                u = (t - t0) / (t1 - t0)
                ww = {}
                for k, v in w0.items():
                    ww[k] = ww.get(k, 0) + v * (1 - u)
                for k, v in w1.items():
                    ww[k] = ww.get(k, 0) + v * u
                return p0.lerp(p1, u), lerp(r[i], r[i + 1], u), ww
        return pts[-1][1], r[-1], pts[-1][2]
    if kind == "leg":
        at0 = at

        def at(t):
            p, rr, ww = at0(t)
            k = lerp(LEG_IN[0], LEG_IN[1], t * 2) if t < 0.5 else lerp(LEG_IN[1], LEG_IN[2], (t - 0.5) * 2)
            return Vector((p.x * k, p.y, p.z)), rr, ww
    ts = sorted(set([0.0, 0.25, 0.5, 0.75, 1.0] if lod == 0 else [0.0, 0.5, 1.0]))
    rings, paints = [], []
    ce = cloth_end
    if 0.0 < ce < 1.0:
        ts = sorted(set([t for t in ts if abs(t - ce) > 0.06] + [ce]))
    for t in ts:
        p, rr, ww = at(t)
        covered = t <= ce + 1e-6
        rl = rr + (loose + extra_r if covered else 0.0)
        if covered and hem and abs(t - ce) < 1e-6 and 0.0 < ce < 1.0:
            # hem: cloth ring, then a step in to the skin ring just past it
            rings.append(dict(p=p, rx=rl, ry=rl, w=ww))
            p2, rr2, ww2 = at(min(1.0, t + 0.012))
            rings.append(dict(p=p2, rx=rr2, ry=rr2, w=ww2))
            continue
        rings.append(dict(p=p, rx=rl, ry=rl, w=ww))
    for i in range(len(rings) - 1):
        tm = None
        # segment paint by whether its top ring is covered
        paints.append(None)
    # paint: segments above the hem are cloth
    acc = []
    k = 0
    for i, t in enumerate(ts):
        acc.append(t)
        if 0.0 < ce < 1.0 and abs(t - ce) < 1e-6:
            acc.append(t + 0.012)
    for i in range(len(rings) - 1):
        mid = (acc[i] + acc[i + 1]) / 2
        if abs(acc[i + 1] - acc[i] - 0.012) < 1e-6 and abs(acc[i] - ce) < 1e-6:
            paints[i] = cloth.darker(0.8) if cloth is not skin else skin
        else:
            paints[i] = cloth if mid <= ce else skin
    return rings, paints


def outfit(rig, name, lod):
    import bmesh
    spec = OUTFITS[name]
    p = Part("outfit_" + name)
    sides_t, sides_l = (12, 8) if lod == 0 else (6, 5)
    top = P(spec["top"])
    bot = P(spec["bottom"])
    if spec.get("bottom_shade"):
        bot = bot.darker(spec["bottom_shade"])
    sc = rig.scale
    # ---- torso
    tr = torso_rings(rig, 0.006)
    legs = spec["legs"]
    seg_names = [(tr[i]["name"], tr[i + 1]["name"]) for i in range(len(tr) - 1)]
    tp = []
    for a, b in seg_names:
        if a in ("crotch", "hip"):
            tp.append(bot if legs not in ("skirt",) else (P(spec["skirt"]) if spec.get("skirt") else top))
        else:
            tp.append(top)
    if spec.get("belt"):
        tp[1] = tp[1]
    if lod == 1:
        tr = [r for r in tr if r["name"] not in ("chest", "top")]
        tp = [bot, bot, top, top, top, top][:len(tr) - 1]
        if legs == "skirt":
            tp[0] = tp[1] = top
    fs = tube(p, tr, sides_t, tp, cap0=True, cap1=False)
    # ---- arms
    sleeve = spec["sleeve"]
    ce = {"none": 0.0, "short": 0.3, "long": 1.0}[sleeve]
    for s in "LR":
        rings, paints = limb(rig, s, "arm", ce, P(spec.get("sleeve_paint", spec["top"])), SKIN, lod, loose=0.012 if sleeve == "long" else 0.010)
        if spec.get("gloves") and lod == 0:
            pass
        tube(p, rings, sides_l, paints, cap0=0.012, cap1=False)
    # ---- legs
    ce_leg = {"long": 1.0, "shorts": 0.38, "knee": 0.46, "skirt": 0.0, "coat": 1.0}[legs]
    for s in "LR":
        legp = bot
        if spec.get("socks") and lod == 0:
            pass
        rings, paints = limb(rig, s, "leg", ce_leg, legp, SKIN, lod, loose=0.012 if legs != "knee" else 0.004)
        if spec.get("socks"):
            # socks: the bottom skin segment becomes the sock colour
            paints[-1] = P(spec["socks"])
        if spec.get("tights"):
            paints = [P(spec["tights"]) if pt is SKIN else pt for pt in paints]
        tube(p, rings, sides_l, paints, cap0=False, cap1=True)
        shoe(p, rig, s, spec["shoe"], lod)
    # ---- garment extras
    hz, st = rig.hips.z, rig.neck0.z
    W_hips, W_sp = {"hips": 1.0}, {"spine": 1.0}
    hx = abs(rig.hip["L"].x)
    shx = abs(rig.sh["L"].x)
    if legs in ("skirt", "coat"):
        flare = 0.07 if legs == "skirt" else 0.05
        zb = rig.kn["L"].z + (0.06 if legs == "skirt" else 0.14) * sc
        if spec.get("midi"):
            zb = rig.kn["L"].z - 0.12 * sc
            flare = 0.05
        rings = [dict(p=V(0, 0, hz + 0.12 * sc), rx=0.16 * sc + 0.012, ry=0.1 * sc + 0.01, w={"hips": 0.5, "spine": 0.5}),
                 dict(p=V(0, -0.004, hz), rx=hx * LEG_IN[0] + 0.085 * sc, ry=0.122 * sc, w=W_hips),
                 dict(p=V(0, -0.006, lerp(hz, zb, 0.55)), rx=hx * LEG_IN[0] + 0.085 * sc + flare * 0.6, ry=0.13 * sc + flare * 0.5, w=W_hips),
                 dict(p=V(0, -0.008, zb), rx=hx * LEG_IN[0] + 0.085 * sc + flare, ry=0.14 * sc + flare * 0.8, w=W_hips),
                 dict(p=V(0, -0.008, zb + 0.015), rx=hx * LEG_IN[0] + 0.065 * sc + flare, ry=0.12 * sc + flare * 0.8, w=W_hips)]
        sk = P(spec["skirt"]) if spec.get("skirt") else top
        f2 = tube(p, rings[:-1], sides_t + (4 if lod == 0 else 2), [sk, sk, sk.darker(0.95)], cap0=False, cap1=False)
    if spec.get("jacket"):
        # jacket hem below the waist and a shirt V with lapels
        h0 = [r for r in torso_rings(rig, 0.006) if r["name"] == "hip"][0]
        rings = [dict(p=h0["p"] + V(0, 0, 0.05 * sc), rx=h0["rx"] - 0.004, ry=h0["ry"] - 0.004, w=h0["w"]),
                 dict(p=h0["p"] + V(0, 0, -0.035 * sc), rx=h0["rx"] + 0.012, ry=h0["ry"] + 0.012, w=h0["w"]),
                 dict(p=h0["p"] + V(0, 0, -0.04 * sc), rx=h0["rx"] - 0.006, ry=h0["ry"] - 0.006, w=h0["w"])]
        tube(p, rings, sides_t, [top, top.darker(0.7)])
        if lod == 0:
            vneck(p, rig, P(spec.get("shirt", "#F4F2EC")), top.darker(0.82), tie=P(spec.get("tie", "A:#A8332E")) if rig.sex == "male" and not rig.child else None)
    if spec.get("blouse") and lod == 0:
        vneck(p, rig, P(spec["blouse"]), None, shallow=True)
    if spec.get("tie") and not spec.get("jacket") and lod == 0:
        vneck(p, rig, P("#F4F2EC"), None, tie=P(spec["tie"]), shallow=True)
    if spec.get("vest"):
        vp = P(spec["vest"])
        rings = [dict(p=r["p"], rx=r["rx"] + 0.012, ry=r["ry"] + 0.012, w=r["w"]) for r in torso_rings(rig, 0.006) if r["name"] in ("hip", "waist", "chest", "bust", "shoulder")]
        rings[-1]["rx"] *= 0.86
        vpaints = [vp] * (len(rings) - 1)
        if spec.get("reflect") and lod == 0:
            vpaints[1] = P(spec["reflect"])
        tube(p, rings, sides_t, vpaints, cap0=False, cap1=False)
    if spec.get("apron") or spec.get("overalls"):
        ap = P(spec.get("apron") or spec.get("overalls"))
        zt = lerp(hz, st, 0.72)
        zb = rig.kn["L"].z + (0.08 * sc if spec.get("apron") else 0.4 * sc)
        y0 = 0.125 * sc
        box(p, V(0, y0 + 0.004, (zt + hz) / 2), (shx * 1.05, 0.012, zt - hz), ap, W_sp)
        if spec.get("apron"):
            box(p, V(0, y0 + 0.02, (hz + zb) / 2), (hx * 2.2, 0.012, hz - zb), ap, W_hips, rot=Matrix.Rotation(math.radians(6), 3, "X"))
        if lod == 0:  # straps
            for sx in (-1, 1):
                box(p, V(sx * shx * 0.45, 0.0, rig.sh["L"].z + 0.03), (0.03, 0.22 * sc, 0.012), ap.darker(0.9), W_sp)
    if spec.get("hood") and lod == 0:
        hc = V(0, -0.11 * sc, st + 0.01)
        f3 = ellipsoid(p, hc, (0.11 * sc, 0.06 * sc, 0.055 * sc), 8, 4, lambda d: top.darker(0.9), W_sp)
        bmesh.ops.recalc_face_normals(p.bm, faces=f3)
    if spec.get("pocket") and lod == 0:
        box(p, V(0, 0.108 * sc, hz + 0.09 * sc), (0.17 * sc, 0.014, 0.08 * sc), top.darker(0.85), {"hips": 0.5, "spine": 0.5})
    if spec.get("band") and lod == 0:
        rings = [dict(p=r["p"] + V(0, 0, dz), rx=r["rx"] + 0.004, ry=r["ry"] + 0.004, w=r["w"]) for r in torso_rings(rig, 0.006) if r["name"] == "bust" for dz in (-0.025 * sc, 0.025 * sc)]
        tube(p, rings, sides_t, [P(spec["band"])])
    if spec.get("stripe") and lod == 0:
        rings = [dict(p=r["p"] + V(0, 0, dz), rx=r["rx"] + 0.004, ry=r["ry"] + 0.004, w=r["w"]) for r in torso_rings(rig, 0.006) if r["name"] == "chest" for dz in (-0.018 * sc, 0.018 * sc)]
        tube(p, rings, sides_t, [P(spec["stripe"])])
    if spec.get("check") and lod == 0:
        for nm in ("waist", "bust"):
            rings = [dict(p=r["p"] + V(0, 0, dz), rx=r["rx"] + 0.003, ry=r["ry"] + 0.003, w=r["w"]) for r in torso_rings(rig, 0.006) if r["name"] == nm for dz in (-0.01, 0.01)]
            tube(p, rings, sides_t, [P(spec["check"])])
    if spec.get("belt") and lod == 0:
        rings = [dict(p=r["p"] + V(0, 0, dz), rx=r["rx"] * 0.96 + 0.01, ry=r["ry"] * 0.96 + 0.01, w=r["w"]) for r in torso_rings(rig, 0.006) if r["name"] == "hip" for dz in (0.035 * sc, 0.065 * sc)]
        tube(p, rings, sides_t, [P(spec["belt"])])
    if spec.get("buttons") and lod == 0:
        tr0 = {r["name"]: r for r in torso_rings(rig, 0.006)}
        for a_, b_, t in (("waist", "chest", 0.0), ("waist", "chest", 0.5), ("waist", "chest", 1.0), ("chest", "bust", 0.45)):
            ra, rb = tr0[a_], tr0[b_]
            q = ra["p"].lerp(rb["p"], t)
            box(p, q + V(0, lerp(ra["ry"], rb["ry"], t) + 0.004, 0), (0.018, 0.006, 0.018), P(spec["buttons"]), W_sp)
    if spec.get("cuffs") and lod == 0:  # leather wrist cuffs over the sleeve ends
        for s_ in "LR":
            wr, el = rig.wr[s_], rig.el[s_]
            ax = (wr - el).normalized()
            q = wr - ax * 0.035 * sc
            rr = 0.052 * sc * rig.w
            wt = {"forearm." + s_: 0.8, "hand." + s_: 0.2}
            tube(p, [dict(p=q - ax * 0.028, rx=rr, ry=rr, w=wt, ref=V(0, 1, 0)), dict(p=q + ax * 0.028, rx=rr, ry=rr, w=wt, ref=V(0, 1, 0))],
                 8, [P(spec["cuffs"])], cap0=False, cap1=False, ref=V(0, 1, 0))
    if spec.get("collar") and lod == 0:
        c0 = [r for r in torso_rings(rig, 0.006) if r["name"] == "collar"][0]
        tube(p, [dict(p=c0["p"] + V(0, 0, -0.01), rx=c0["rx"] + 0.016, ry=c0["ry"] + 0.016, w=c0["w"]),
                 dict(p=c0["p"] + V(0, 0, 0.02), rx=c0["rx"] + 0.008, ry=c0["ry"] + 0.008, w=c0["w"])], sides_t, [top.darker(0.9)])
    if spec.get("scarf"):
        c0 = [r for r in torso_rings(rig, 0.006) if r["name"] == "collar"][0]
        scp = P(spec["scarf"])
        tube(p, [dict(p=c0["p"] + V(0, 0, -0.03), rx=c0["rx"] + 0.04, ry=c0["ry"] + 0.04, w=c0["w"]),
                 dict(p=c0["p"] + V(0, 0, 0.05), rx=c0["rx"] + 0.02, ry=c0["ry"] + 0.02, w={"neck": 1.0})], sides_t, [scp], cap0=True)
        if lod == 0:
            box(p, V(0.04, 0.115 * sc, st - 0.1 * sc), (0.06, 0.02, 0.2 * sc), scp, W_sp)
    if spec.get("backpack"):
        bp = P(spec["backpack"])
        box(p, V(0, -0.15 * sc, lerp(hz, st, 0.62)), (0.27 * sc, 0.12 * sc, 0.34 * sc), bp, W_sp, taper=(0.92, 0.9))
    if spec.get("pads") and lod == 0:
        for s in "LR":
            k = rig.kn[s]
            fpad = ellipsoid(p, k + V(0, 0.05 * sc, 0), (0.05 * sc, 0.03 * sc, 0.06 * sc), 6, 3, lambda d: P("#2A2A30"),
                             {"thigh." + s: 0.5, "shin." + s: 0.5})
            bmesh.ops.recalc_face_normals(p.bm, faces=fpad)
    return p


def vneck(p, rig, shirt, lapel, tie=None, shallow=False):
    """A shirt V on the chest front (with lapels and an optional tie)."""
    sc = rig.scale
    st, hz = rig.neck0.z, rig.hips.z
    yb = 0.122 * sc + 0.012 if rig.sex == "female" else 0.112 * sc + 0.014
    zt = st + 0.0
    zb = lerp(hz, st, 0.58 if not shallow else 0.8)
    W = {"spine": 1.0}
    ytop = 0.055 * sc
    lean = rig.lean
    _vert = p.vert
    p.vert = lambda q, w: _vert(q + V(0, lean(q.z), 0), w)  # stooped (elder) torso: follow the spine forward
    a = p.vert(V(-0.05 * sc, ytop + 0.01, zt), W)
    b = p.vert(V(0.05 * sc, ytop + 0.01, zt), W)
    m = p.vert(V(0, yb + 0.002, zb), W)
    mm = p.vert(V(0, yb * 0.9 + 0.01, lerp(zb, zt, 0.5)), W)
    p.face([a, mm, b], shirt)
    p.face([a, m, mm], shirt)
    p.face([mm, m, b], shirt)
    if lapel:
        for sx in (-1, 1):
            q0 = p.vert(V(sx * 0.055 * sc, ytop + 0.016, zt + 0.005), W)
            q1 = p.vert(V(sx * 0.11 * sc, yb * 0.85 + 0.01, lerp(zb, zt, 0.55)), W)
            q2 = p.vert(V(0, yb + 0.006, zb - 0.005), W)
            q3 = p.vert(V(sx * 0.025 * sc, yb * 0.95 + 0.012, lerp(zb, zt, 0.4)), W)
            if sx > 0:
                p.face([q0, q3, q2, q1], lapel)
            else:
                p.face([q0, q1, q2, q3], lapel)
    if tie:
        t0 = V(0, ytop + 0.02, zt - 0.005)
        t1 = V(0, yb + 0.008, lerp(zb, zt, 0.4))
        t2 = V(0, yb + 0.006, zb - 0.06 * sc)
        tube(p, [dict(p=t0, rx=0.012, ry=0.006, w=W, ref=V(1, 0, 0)), dict(p=t1, rx=0.02, ry=0.006, w=W, ref=V(1, 0, 0)),
                 dict(p=t2, rx=0.022, ry=0.006, w=W, ref=V(1, 0, 0))], 4, [tie, tie], cap0=True, cap1=0.012, ref=V(1, 0, 0))
    p.vert = _vert


def shoe(p, rig, s, kind, lod):
    sc = rig.scale
    up_c, sole_c = SHOES[kind]
    up = P(up_c)
    sole = P(sole_c)
    an, ball, toe = rig.an[s], rig.ball[s], rig.toe[s]
    fb, tb = "foot." + s, "toe." + s
    h = 0.075 * sc
    wdt = 0.046 * sc
    y0 = an.y - 0.05 * sc
    y3 = toe.y + 0.004
    x = an.x * LEG_IN[2]
    pts = [(y0, h * 0.62, wdt * 0.82, {fb: 1}), (lerp(y0, ball.y, 0.45), h * 0.62, wdt * 0.95, {fb: 1}),
           (ball.y, h * 0.48, wdt, {fb: 0.5, tb: 0.5}), (lerp(ball.y, y3, 0.7), h * 0.36, wdt * 0.88, {tb: 1}), (y3, h * 0.2, wdt * 0.55, {tb: 1})]
    if lod == 1:
        pts = [pts[0], pts[2], pts[4]]
    rings = []
    for y, hh, ww, wt in pts:
        rings.append(dict(p=V(x, y, hh * 0.92), rx=hh, ry=ww, w=wt, ref=V(0, 0, 1),
                          fn=lambda a: (min(1.0, 0.45 / max(0.05, abs(math.cos(a)))) if math.cos(a) < -0.45 else 1.0)))
    paints = [up] * (len(rings) - 1)
    tube(p, rings, 8 if lod == 0 else 4, paints, cap0=0.01, cap1=0.015, ref=V(0, 0, 1), cap_paint=up)
    if lod == 0:
        box(p, V(x, lerp(y0, y3, 0.5) - 0.002, 0.008 * sc), (wdt * 2.05, (y3 - y0) * 1.04, 0.016 * sc), sole, {fb: 0.6, tb: 0.4})


def body(rig, lod):
    """body: neck + hands (always shown; skin)."""
    p = Part("body")
    sc = rig.scale
    n0 = rig.neck0
    n1 = rig.neck1
    nr = 0.043 * sc * (1.08 if rig.sex == "male" else 1.0)
    tube(p, [dict(p=n0 + V(0, 0.005, -0.03), rx=nr * 1.1, ry=nr, w={"spine": 0.5, "neck": 0.5}),
             dict(p=n1.lerp(n0, 0.4) + V(0, 0.008, 0), rx=nr, ry=nr * 0.95, w={"neck": 1.0}),
             dict(p=n1 + V(0, 0.01, 0.04 * sc), rx=nr, ry=nr * 0.95, w={"head": 1.0})], 8 if lod == 0 else 4, [SKIN, SKIN], cap0=False, cap1=False)
    for s in "LR":
        hand(p, rig, s, lod)
    return p


def hand(p, rig, s, lod, paint=None):
    sc = rig.scale
    wr, ht = rig.wr[s], rig.ht[s]
    d = (ht - wr).normalized()
    L = 0.12 * sc
    W = {"hand." + s: 1.0}
    sk = paint or SKIN
    rings = [dict(p=wr + d * 0.0, rx=0.020 * sc, ry=0.030 * sc, w={"hand." + s: 0.7, "forearm." + s: 0.3}),
             dict(p=wr + d * L * 0.4, rx=0.019 * sc, ry=0.042 * sc, w=W),
             dict(p=wr + d * L * 0.8, rx=0.016 * sc, ry=0.038 * sc, w=W)]
    tube(p, rings if lod == 0 else [rings[0], rings[2]], 8 if lod == 0 else 4, [sk] * (2 if lod == 0 else 1), cap0=False, cap1=0.03 * sc,
         ref=V(1, 0, 0))
    if lod == 0:  # thumb, forward of the palm
        t0 = wr + d * L * 0.25 + V(0, 0.026 * sc, 0) + V(-0.006 if wr.x > 0 else 0.006, 0, 0)
        t1 = t0 + (d * 0.6 + V(0, 0.5, 0)).normalized() * 0.05 * sc
        tube(p, [dict(p=t0, rx=0.012 * sc, ry=0.012 * sc, w=W), dict(p=t1, rx=0.010 * sc, ry=0.010 * sc, w=W)], 6, [sk], cap0=False, cap1=0.008)


# ------------------------------------------------------------------------------------------------ props
def prop(rig, name, lod):
    """prop_<name>, weighted to the bone that carries it in the personality clips (authored in rest space)."""
    import bmesh
    if name == "helmet":  # b40 CHAR2: Mary's bike helmet (her reference photo); accent channel = helmet colour
        hp_ = riding_helmet(rig, lod)
        hp_.name = "prop_helmet"
        return hp_
    p = Part("prop_" + name)
    sc = rig.scale
    hz, st = rig.hips.z, rig.neck0.z
    if name == "guitar":
        # acoustic guitar slung across the front: body low at the right (+X), neck up to the left
        W = {"spine": 0.6, "hips": 0.4}
        wood = Paint("#C98B4A")
        side = Paint("#5A3420")
        dark = Paint("#1E1612")
        ax = V(-math.cos(math.radians(32)), 0, math.sin(math.radians(32)))  # along the neck
        nrm = V(0, 1, 0)
        c0 = V(0.07 * sc, 0.17 * sc, hz + 0.02)
        for off, r in ((0.0, 0.19), (0.22, 0.145)):
            cc = c0 + ax * off * sc
            rings = [dict(p=cc - nrm * 0.045 * sc, rx=r * sc, ry=r * 0.92 * sc, w=W, ref=ax), dict(p=cc + nrm * 0.045 * sc, rx=r * sc, ry=r * 0.92 * sc, w=W, ref=ax)]
            tube(p, rings, 14 if lod == 0 else 8, [side], cap0=True, cap1=True, ref=ax, cap_paint=wood)
        if lod == 0:
            disk(p, c0 + ax * 0.11 * sc + nrm * 0.045 * sc, nrm, ax, 0.08 * sc, 0.08 * sc, 10, dark, W, off=0.003)
            box(p, c0 + ax * -0.06 * sc + nrm * 0.05 * sc, (0.1 * sc, 0.012, 0.02), dark, W, rot=Matrix.Rotation(math.radians(32), 3, "Y"))
        nk0 = c0 + ax * 0.3 * sc + nrm * 0.03 * sc
        nk1 = c0 + ax * 0.78 * sc + nrm * 0.03 * sc
        tube(p, [dict(p=nk0, rx=0.024 * sc, ry=0.014 * sc, w=W, ref=V(0, 0, 1)), dict(p=nk1, rx=0.022 * sc, ry=0.013 * sc, w=W, ref=V(0, 0, 1))],
             6 if lod == 0 else 4, [Paint("#6A4428")], cap0=False, cap1=False)
        box(p, nk1 + ax * 0.06 * sc, (0.15 * sc, 0.022, 0.06 * sc), side, W, rot=Matrix.Rotation(math.radians(-32), 3, "Y"))
        if lod == 0:  # strap over the shoulder
            tube(p, [dict(p=c0 + ax * -0.17 * sc - nrm * 0.02, rx=0.012, ry=0.004, w=W), dict(p=V(-0.12 * sc, -0.11 * sc, st - 0.03), rx=0.012, ry=0.004, w={"spine": 1.0}),
                     dict(p=V(-0.1 * sc, 0.05, st + 0.02), rx=0.012, ry=0.004, w={"spine": 1.0}), dict(p=nk0 + ax * 0.04, rx=0.012, ry=0.004, w=W)], 4,
                 [Paint("#3A2A20")] * 3)
    elif name in ("book", "clipboard"):
        import kit_anims
        bone, Hm = kit_anims.HOLD.get(name, (None, None))
        if bone is None:
            return p
        W = {bone: 1.0}
        H = Hm.translation
        n0 = len(p.bm.verts)
        if name == "book":
            c = H + V(0.05 * sc, 0.0, 0.11 * sc)
            rot = Matrix.Rotation(math.radians(-8), 3, "X")
            box(p, c, (0.17 * sc, 0.036 * sc, 0.24 * sc), Paint("#8C2F39"), W, rot=rot)
            if lod == 0:
                box(p, c + V(0.004, 0, 0), (0.165 * sc, 0.03 * sc, 0.232 * sc), Paint("#F1E9D2"), W, rot=rot)
                box(p, c + rot @ V(0, 0.019 * sc, 0.03 * sc), (0.1 * sc, 0.002, 0.03 * sc), Paint("#D9B44A"), W, rot=rot)
        else:
            # Raise the far edge and put the writing face toward the holder.
            # Previously the sheet normal pointed away from Cameron's face.
            rot = Matrix.Rotation(math.radians(-38), 3, "X")
            c = H + V(0.07 * sc, 0.03, 0.1 * sc)
            box(p, c, (0.23 * sc, 0.012, 0.31 * sc), Paint("#9A6B3F"), W, rot=rot)
            if lod == 0:
                box(p, c + rot @ V(0.0, -0.008, -0.01), (0.2 * sc, 0.004, 0.26 * sc), Paint("#FAFAF5"), W, rot=rot)
                for k in range(4):
                    box(p, c + rot @ V(0.0, -0.011, 0.07 - k * 0.045), (0.14 * sc, 0.002, 0.006), Paint("#7A8AA8"), W, rot=rot)
                box(p, c + rot @ V(0.0, -0.01, 0.15 * sc), (0.08 * sc, 0.02, 0.03), Paint("#B8B8BC"), W, rot=rot)
        # authored where it sits in the idle pose: back to rest space through the carrying bone's pose
        to_rest = rig.rest[bone] @ Hm.inverted()
        p.bm.verts.ensure_lookup_table()
        for v in p.bm.verts[n0:]:
            v.co = to_rest @ v.co
        if name == "clipboard" and lod == 0 and "pen" in kit_anims.HOLD:
            pb, _ = kit_anims.HOLD["pen"]
            R = rig.rest[pb]
            tube(p, [dict(p=R @ V(0.0, 0.05, -0.03), rx=0.0055, ry=0.0055, w={pb: 1.0}), dict(p=R @ V(0.0, 0.16, 0.0), rx=0.004, ry=0.004, w={pb: 1.0})],
                 5, [Paint("#2A4A8A")], cap0=True, cap1=True)
    elif name == "bike":
        # Mary's bike, standing on its wheels at her right side (not skinned to a moving bone: hips-free root)
        W = {"hips": 0.0, "root": 1.0}
        W = {"__root__": 1.0}
        frame = Paint("O:#2F8F6E".replace("O:", ""))
        frame = Paint("#2F8F6E")
        tyre = Paint("#1E1E22")
        x = 0.48 * sc
        wb = 0.52
        R = 0.34
        for yy in (-wb, wb):
            rings = []
            K = 16 if lod == 0 else 8
            for k in range(K + 1):
                a = 2 * math.pi * k / K
                rings.append(dict(p=V(x, 0.12 + yy + math.cos(a) * R, R + math.sin(a) * R), rx=0.022, ry=0.022, w=W, ref=V(1, 0, 0)))
            tube(p, rings, 4 if lod == 0 else 3, [tyre] * K, ref=V(1, 0, 0))
        hub_b, hub_f = V(x, 0.12 - wb, R), V(x, 0.12 + wb, R)
        bb = V(x, 0.12 - 0.05, R - 0.02)
        seat = V(x, 0.12 - 0.2, R + 0.5)
        head = V(x, 0.12 + 0.36, R + 0.46)
        for a, b in ((hub_b, bb), (bb, seat), (seat, head), (bb, head), (hub_b, seat + V(0, 0.03, -0.06)), (head, hub_f)):
            tube(p, [dict(p=a, rx=0.016, ry=0.016, w=W), dict(p=b, rx=0.016, ry=0.016, w=W)], 5 if lod == 0 else 3, [frame])
        box(p, seat + V(0, 0.0, 0.04), (0.08, 0.2, 0.035), Paint("#2A2A2A"), W, taper=(0.8, 1.0))
        hb = head + V(0, -0.04, 0.1)
        tube(p, [dict(p=hb + V(-0.24, 0, 0), rx=0.013, ry=0.013, w=W), dict(p=hb + V(0.24, 0, 0), rx=0.013, ry=0.013, w=W)], 5, [Paint("#3A3A3E")], cap0=True, cap1=True)
        tube(p, [dict(p=head, rx=0.014, ry=0.014, w=W), dict(p=hb, rx=0.014, ry=0.014, w=W)], 4, [Paint("#3A3A3E")])
        if lod == 0:  # basket with a BWG-green ribbon feel
            box(p, V(x, 0.12 + 0.62, R + 0.42), (0.26, 0.22, 0.16), Paint("#B88A4A"), W, taper=(1.08, 1.08))
    return p


PROPS = ["guitar", "book", "clipboard", "bike", "helmet"]


def riding_helmet(rig, lod):
    """helmet_riding: the rider kit's bike helmet (accent channel = the chosen helmet colour), shown for helmet outfits
    and while riding."""
    p = Part("helmet_riding")
    hr = rig.hr
    W = {"head": 1.0}
    shellp = Paint("#FFFFFF", CH_ACCENT)

    def deform(d, q):
        if d.y < -0.2 and d.z < 0.3:
            q = q + Vector((0, -0.02 * -d.y, 0))  # a little tail at the back
        return q
    def rimpaint(d):  # a darker band along the lower edge reads as the helmet's rim
        az = math.atan2(d.x, d.y)
        el = math.asin(max(-1, min(1, d.z)))
        return shellp.darker(0.72) if el < _hl(az, math.radians(26), math.radians(10), math.radians(-12)) + math.radians(7) else shellp
    shell(p, rig, (26, 10, -12), lambda d: hr * (0.20 + 0.06 * max(0.0, d.z)), rimpaint, lod, W, deform=deform,
          res=(22, 14) if lod == 0 else (10, 6), shape_kind="oval")  # (thick enough over every face and tucked hair)
    c = rig.hc
    if lod == 0:  # b40 CHAR2: a clean rounded commuter shell: shallow dark slots flush on the top, a darker rim, slim straps
        dark = Paint("#26282C")
        surf = Surface(p)
        for az, el in ((-24, 52), (0, 56), (24, 52), (-28, 30), (28, 30)):
            q, n = surf.at(c, dirv(az, el))
            if q is None:
                continue
            disk(p, q, n, dirv(az, el + 40) - dirv(az, el), 0.013, 0.034, 8, dark, W, off=0.0015)
        for sx in (-1, 1):  # chin straps
            q = c + dirv(80 * sx, -20) * hr * 1.03
            box(p, q + V(0, 0, -0.03), (0.005, 0.01, 0.12), dark, W)
    return p

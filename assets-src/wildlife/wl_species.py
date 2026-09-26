"""Stylised builders: mallard (drake + hen), grey squirrel, dog, turtle_on_log, butterflies, swamp rabbit.
Imported by build_wildlife_stylised.py (see its docstring)."""
import bpy, math
from mathutils import Vector, Matrix, Quaternion
import wl_lib as L
from wl_lib import Part, loft, ellip, bezier, rigid, blend_t, chain_w, yz_up, sm

V = Vector


def Q(lod):
    q = 0.5 if lod else 1.0
    return lambda x, lo=4: max(lo, int(round(x * q / 2.0)) * 2) if x >= lo else x


def eye(P, pal, c, r, side, bone, lod, ring=None, ring_r=None, fwd=0.25):
    dark = pal.sw("#17120F", "#17120F", rough=0.25)
    hl = pal.sw("#FFFFFF", "#FFFFFF", rough=0.3)
    axis = V((side, fwd, 0.1)).normalized()
    n = 6 if lod else 8
    ellip(P, c, axis, r * 0.7, r, r, 4 if lod else 6, n, rigid(bone), dark)
    if ring is not None and ring_r:
        ellip(P, c - axis * r * 0.25, axis, r * 0.45, ring_r, ring_r, 4, n, rigid(bone), ring)
    if not lod:
        ellip(P, c + axis * r * 0.62 + V((0, r * 0.25, r * 0.3)), axis, r * 0.12, r * 0.28, r * 0.28, 4, 6, rigid(bone), hl)


def wing_loft(P, B, pal, lod, side_bone, r0, tip_extra, chord_fn, th0, th1, lead, swfn, n=10):
    N = Q(lod)
    el = B.t("wing." + side_bone)
    tip = B.t("wingtip." + side_bone) + tip_extra
    wp = bezier([r0, el, tip], N(n))
    R = len(wp)
    te = (el - r0).length / ((el - r0).length + (tip - el).length)
    cws = chain_w([("wing." + side_bone, te), ("wingtip." + side_bone, 1.0)], blend=0.06)
    ss = [i / (R - 1) for i in range(R)]
    cs = [chord_fn(s) for s in ss]
    th = [th0 + (th1 - th0) * s for s in ss]
    loft(P, wp, [c / 2 for c in cs], th, N(n), lambda p, k: cws(k / (R - 1)), lambda k, a: swfn((k + 0.5) / (R - 1), k, a, R),
         off=lambda k, a: (cs[k] / 2 - lead, 0.0))


# =============================================================================================== mallard
def mallard_pal(pal):
    c = {}
    for k, h, kw in [("green", "#1F6B49", {}), ("ring", "#F4F1EA", {"thr": -0.9}), ("chest", "#7A3E2A", {}), ("flank", "#CBC8BF", {}),
                     ("back", "#72685C", {}), ("black", "#1D1D21", {}), ("tailw", "#EEEBE5", {"thr": -0.9}), ("billy", "#E4C44A", {"rough": 0.6}),
                     ("feet", "#E8893A", {}), ("spec", "#3257B2", {"rough": 0.45}), ("belly", "#DAD6CC", {}),
                     ("cov", "#8A7F71", {}), ("prim", "#5B544B", {}),
                     ("h_body", "#A07B52", {}), ("h_belly", "#C2A57E", {}), ("h_crown", "#5A4028", {}), ("h_stripe", "#4A3522", {}),
                     ("h_face", "#C8A97F", {}), ("h_bill", "#D38A3B", {"rough": 0.6}), ("h_saddle", "#4E3E2E", {}), ("h_cov", "#8C6D4C", {}),
                     ("h_prim", "#5E4A36", {}), ("h_tail", "#8E6C48", {})]:
        c[k] = pal.sw(h, **kw)

    def mottle(a):  # hen body: warm brown with darker scallops (chevrons) on a staggered grid
        import numpy as np
        s, t = L.grid01()
        a[:] = L.hex3("#A07B52")
        cols, rows = 7, 6
        u = s * cols
        v = t * rows
        v2 = v + 0.5 * (np.floor(u) % 2)
        fu = u - np.floor(u) - 0.5
        fv = v2 - np.floor(v2) - 0.5
        chevron = (np.abs(fv + 0.28 - np.abs(fu) * 0.75) < 0.09) & (np.abs(fu) < 0.42)
        a[chevron] = L.hex3("#6A4B30")
        dot = (fu * fu + (fv - 0.18) ** 2) < 0.012
        a[dot] = L.hex3("#C09A6C")
    pal.tiles[0] = mottle
    return c


def mallard(hen):
    def build(B, pal, lod):
        N = Q(lod)
        c = mallard_pal(pal)
        P = Part()
        nvb = N(12)

        def bsw(k, a):
            s = math.sin(a)
            fr = (k + 0.5) / (nvb - 1)
            if hen:
                if s < -0.55:
                    return c["h_belly"]
                return ("tile", 0, lambda p: ((p.y + 0.23) / 0.5, (p.z - 0.06) / 0.2 + (0.35 if p.x < 0 else 0)))
            if fr < 0.16:
                return c["black"] if s > -0.4 else c["tailw"]
            if s < -0.62:
                return c["belly"]
            if fr > 0.7 and s < 0.5:
                return c["chest"]
            if s > 0.5:
                return c["back"]
            return c["flank"]
        ellip(P, (0, -0.022, 0.145), V((0, 1, 0.06)), 0.178, 0.096, 0.068, nvb, N(14), blend_t("body", "tail", 0.16, 0.2, lambda p: -p.y), bsw,
              prof=lambda s: (1.0 - 0.28 * max(0, -s) ** 2 + 0.04 * max(0, s), 1.0 - 0.3 * max(0, -s) ** 2, 0, 0.025 * max(0, -s) ** 2))
        # tail fan + drake curl
        loft(P, [V((0, -0.165, 0.168)), V((0, -0.2, 0.18)), V((0, -0.232, 0.19))], [0.035, 0.033, 0.022], [0.012, 0.008, 0.005], N(8),
             rigid("tail"), lambda k, a: c["h_tail"] if hen else (c["tailw"] if k >= 1 else c["black"]))
        if not hen:
            cp = [V((0, -0.172, 0.19)), V((0, -0.19, 0.222)), V((0, -0.172, 0.243)), V((0, -0.155, 0.236))]
            loft(P, cp, [0.008, 0.007, 0.006, 0.004], [0.008, 0.007, 0.006, 0.004], 6, rigid("tail"), c["black"], up=yz_up(cp))
        # neck
        npts = bezier([(0, 0.085, 0.172), (0, 0.13, 0.228), (0, 0.162, 0.285), (0, 0.184, 0.318)], N(8, 6))
        R = len(npts)
        cw = chain_w([("body", 0.15), ("neck", 0.55), ("neck_upper", 0.9), ("head", 1.0)], blend=0.08)
        rr = [0.047 - 0.015 * sm(i / (R - 1) / 0.6) for i in range(R)]

        def nsw(k, a):
            t = (k + 0.5) / (R - 1)
            if hen:
                return c["h_face"] if t > 0.6 else c["h_body"]
            if 0.3 < t < 0.46:
                return c["ring"]
            return c["green"] if t >= 0.46 else c["chest"]
        loft(P, npts, [r * 0.92 for r in rr], rr, N(10), lambda p, k: cw(k / (R - 1)), nsw, up=yz_up(npts), pole0=None, pole1=None)
        # head
        nvh = N(10)

        def hsw(k, a):
            s = math.sin(a)
            fr = (k + 0.5) / (nvh - 1)
            if not hen:
                return c["green"]
            if s > 0.6:
                return c["h_crown"]
            if 0.05 < s < 0.32 and fr > 0.35:
                return c["h_stripe"]
            return c["h_face"]
        ellip(P, (0, 0.19, 0.335), V((0, 1, 0.22)), 0.053, 0.035, 0.041, nvh, N(12), rigid("head"), hsw)
        # bill (flat spatula)
        bp = [V((0, 0.232, 0.33)), V((0, 0.268, 0.321)), V((0, 0.298, 0.312))]
        loft(P, bp, [0.0165, 0.0185, 0.0195], [0.0125, 0.0085, 0.0062], N(8, 6), rigid("head"),
             lambda k, a: (c["h_saddle"] if (hen and math.sin(a) > 0.3 and k == 0) else (c["h_bill"] if hen else c["billy"])),
             pole0=None, pole1=V((0, 0.314, 0.308)))
        for sd in (1, -1):
            eye(P, pal, V((0.0305 * sd, 0.214, 0.347)), 0.0062, sd, "head", lod)
        PL = Part()
        cov, prim = (c["h_cov"], c["h_prim"]) if hen else (c["cov"], c["prim"])

        def wsw(s, k, a, R):
            co = math.cos(a)
            if s > 0.62:
                return prim
            if 0.16 < s < 0.52:
                if co > 0.9:
                    return c["ring"]
                if co > 0.35:
                    return c["spec"]
                if co > 0.12:
                    return c["ring"]
            return cov
        wing_loft(PL, B, pal, lod, "L", V((0.068, 0.0, 0.203)), V((0.01, -0.005, 0)),
                  lambda s: 0.125 + 0.02 * math.sin(min(1, s / 0.5) * math.pi / 2) - 0.115 * sm((s - 0.55) / 0.45) ** 1.2, 0.013, 0.004, 0.015, wsw)
        # legs + webbed feet (under the waterline)
        loft(PL, [V((0.047, -0.045, 0.1)), V((0.049, -0.062, 0.05)), V((0.049, -0.05, 0.012))], [0.008, 0.006, 0.005], [0.008, 0.006, 0.005], 6,
             B.seg(["leg.L", "foot.L"]), c["feet"])
        loft(PL, [V((0.049, -0.052, 0.006)), V((0.049, -0.025, 0.004)), V((0.049, 0.0, 0.003))], [0.008, 0.016, 0.02], [0.003, 0.0025, 0.002], 6,
             rigid("foot.L"), c["feet"])
        P.extend(PL).extend(PL.mirrored())
        return {"body": P}
    return build


# =============================================================================================== squirrel
def squirrel(B, pal, lod):
    N = Q(lod)
    grey = pal.sw("#8F8C87")
    grey_dk = pal.sw("#77736D")
    warm = pal.sw("#A5835F")
    white = pal.sw("#F1EDE4", thr=-0.9)
    tailc = pal.sw("#86827B")
    rim = pal.sw("#DCD7CD", thr=-0.9)
    ear_in = pal.sw("#C49A86")
    nose = pal.sw("#3A2E2A", rough=0.4)
    P = Part()
    nvb = N(12)

    def bsw(k, a):
        s = math.sin(a)
        if s < -0.38:
            return white
        if s > 0.72:
            return grey_dk
        return grey
    ellip(P, (0, -0.012, 0.12), V((0, 1, 0.14)), 0.104, 0.053, 0.058, nvb, N(14), rigid("body"), bsw,
          prof=lambda s: (1.0 + 0.16 * max(0, -s) - 0.08 * max(0, s), 1.0 + 0.1 * max(0, -s) - 0.05 * max(0, s), 0, -0.006 * s))
    # head
    nvh = N(10)

    def hsw(k, a):
        s = math.sin(a)
        fr = (k + 0.5) / (nvh - 1)
        if s < -0.3 and fr > 0.35:
            return white
        if -0.3 <= s < 0.1 and fr > 0.3:
            return warm
        return grey
    ellip(P, (0, 0.11, 0.17), V((0, 1, -0.12)), 0.05, 0.037, 0.038, nvh, N(12), B.seg(["head", "body"], power=10), hsw,
          prof=lambda s: (1.0 - 0.32 * max(0, s) ** 1.5, 1.0 - 0.28 * max(0, s) ** 1.5, 0, -0.004 * max(0, s)))
    ellip(P, V((0, 0.153, 0.163)), V((0, 1, 0)), 0.006, 0.0075, 0.006, 4, 6, rigid("head"), nose)
    for sd in (1, -1):
        eye(P, pal, V((0.0275 * sd, 0.126, 0.18)), 0.0078, sd, "head", lod, ring=white, ring_r=0.0102)
        ep = [V((0.016 * sd, 0.097, 0.197)), V((0.019 * sd, 0.094, 0.212)), V((0.021 * sd, 0.092, 0.224))]
        loft(P, ep, [0.0085, 0.0075, 0.004], [0.0045, 0.004, 0.0025], 6, rigid("head"), lambda k, a: ear_in if math.sin(a) < -0.3 else grey,
             up=yz_up(ep))
    PL = Part()
    # front leg + paw
    fp = [V((0.034, 0.07, 0.122)), V((0.041, 0.086, 0.078)), V((0.043, 0.097, 0.04)), V((0.043, 0.105, 0.016))]
    loft(PL, fp, [0.022, 0.016, 0.0125, 0.011], [0.022, 0.016, 0.0125, 0.011], N(8, 6), B.seg(["front_L", "front_L_lower"]), grey, up=V((0, 1, 0)))
    ellip(PL, V((0.043, 0.116, 0.009)), V((0, 1, 0)), 0.015, 0.0095, 0.0075, 4, 8, rigid("front_L_paw"), warm)
    # rear: haunch, shin, long foot
    hp = [V((0.036, -0.066, 0.14)), V((0.042, -0.095, 0.1)), V((0.043, -0.112, 0.072))]
    loft(PL, hp, [0.031, 0.029, 0.017], [0.04, 0.036, 0.018], N(10), B.seg(["rear_L", "rear_L_lower"]), grey, up=V((0, 1, 0)))
    sp = [V((0.043, -0.112, 0.072)), V((0.043, -0.09, 0.042)), V((0.043, -0.072, 0.018))]
    loft(PL, sp, [0.016, 0.013, 0.011], [0.016, 0.013, 0.011], N(8, 6), B.seg(["rear_L_lower", "rear_L_paw"]), grey, up=V((0, 1, 0)))
    fo = [V((0.043, -0.08, 0.011)), V((0.043, -0.042, 0.0095)), V((0.043, -0.006, 0.008))]
    loft(PL, fo, [0.0105, 0.011, 0.009], [0.0075, 0.0065, 0.005], N(8, 6), rigid("rear_L_paw"), warm)
    P.extend(PL).extend(PL.mirrored())
    # tail: bushy S-curl through the tail chain, pale rim in the curl plane
    tp = bezier([B.h("tail0") + V((0, 0.012, -0.004)), B.t("tail0"), B.t("tail1"), B.t("tail2"), B.t("tail3")], N(16))
    R = len(tp)
    lens = [(B.t(n) - B.h(n)).length for n in ("tail0", "tail1", "tail2", "tail3")]
    tot = sum(lens)
    cum = [sum(lens[:i + 1]) / tot for i in range(4)]
    cw = chain_w([("tail0", cum[0]), ("tail1", cum[1]), ("tail2", cum[2]), ("tail3", 1.0)], blend=0.06)
    rad = [0.016 + 0.043 * sm(i / (R - 1) / 0.45) - 0.018 * sm((i / (R - 1) - 0.8) / 0.2) for i in range(R)]
    loft(P, tp, [r * 0.62 for r in rad], rad, N(10), lambda p, k: cw(k / (R - 1)), lambda k, a: rim if abs(math.sin(a)) > 0.8 and k > 1 else tailc,
         up=yz_up(tp), pole0=True, pole1=True)
    return {"body": P}


# =============================================================================================== dog
def dog(B, pal, lod):
    N = Q(lod)
    coat = pal.sw("#A2653A")
    coat_dk = pal.sw("#7D4A2A")
    white = pal.sw("#F2EDE3", thr=-0.85)
    nose = pal.sw("#1F1A17", rough=0.35)
    earc = pal.sw("#6A3D23")
    collar = pal.sw("#2F6FB0", rough=0.5)
    tag = pal.sw("#E3B73C", rough=0.3)
    pad = pal.sw("#3A2A22")
    P = Part()
    ys = [-0.275, -0.245, -0.185, -0.105, -0.02, 0.06, 0.13, 0.185, 0.215]
    rx = [0.066, 0.1, 0.11, 0.096, 0.098, 0.116, 0.118, 0.102, 0.064]
    ry = [0.066, 0.104, 0.112, 0.1, 0.112, 0.138, 0.142, 0.124, 0.074]
    zc = [0.5, 0.492, 0.482, 0.49, 0.482, 0.458, 0.455, 0.47, 0.49]
    pts = [V((0, y, z)) for y, z in zip(ys, zc)]
    R = len(pts)

    def tsw(k, a):
        s = math.sin(a)
        if k >= 5 and s < -0.25 and abs(math.cos(a)) < 0.75:
            return white
        if s > 0.6 and 1 <= k <= 6:
            return coat_dk
        return coat
    loft(P, pts, rx, ry, N(14), rigid("body"), tsw, up=V((0, 0, 1)), pole0=V((0, -0.3, 0.5)), pole1=V((0, 0.228, 0.495)))
    # neck + collar + tag
    npts = bezier([(0, 0.135, 0.505), (0, 0.2, 0.565), (0, 0.255, 0.635), (0, 0.285, 0.672)], N(8, 6))
    Rn = len(npts)
    cw = chain_w([("body", 0.3), ("head", 1.0)], blend=0.22)
    nr = [0.085 - 0.028 * sm(i / (Rn - 1)) for i in range(Rn)]
    loft(P, npts, [r * 0.9 for r in nr], nr, N(12), lambda p, k: cw(k / (Rn - 1)), lambda k, a: white if math.sin(a) < -0.55 else coat,
         up=yz_up(npts), pole0=None, pole1=None)
    ct = 0.4
    cpts = bezier([(0, 0.135, 0.505), (0, 0.2, 0.565), (0, 0.255, 0.635), (0, 0.285, 0.672)], 21)
    i0 = int(ct * 20)
    cpp = [cpts[i0], cpts[i0 + 2]]
    rc = 0.085 - 0.028 * sm(ct) + 0.006
    loft(P, cpp, [rc * 0.9, rc * 0.9], [rc, rc], N(14), lambda p, k: cw(ct), collar, up=yz_up(cpp), pole0=None, pole1=None)
    tg = cpts[i0 + 1] + V((0, 0.035, -0.07))
    ellip(P, tg, V((0, 1, 0.3)), 0.004, 0.016, 0.016, 4, 8, lambda p, k: cw(ct), tag)
    # head: skull + muzzle + nose
    nvh = N(10)

    def hsw(k, a):
        s, co = math.sin(a), math.cos(a)
        fr = (k + 0.5) / (nvh - 1)
        if abs(co) < 0.22 and s > 0 and fr > 0.45:
            return white
        if s < -0.45 and fr > 0.5:
            return white
        return coat
    ellip(P, (0, 0.302, 0.705), V((0, 1, 0.12)), 0.085, 0.068, 0.07, nvh, N(12), rigid("head"), hsw)
    mp = [V((0, 0.35, 0.683)), V((0, 0.41, 0.668)), V((0, 0.458, 0.66))]
    loft(P, mp, [0.05, 0.042, 0.034], [0.046, 0.038, 0.031], N(10), rigid("head"), white, pole0=None, pole1=V((0, 0.476, 0.658)))
    ellip(P, V((0, 0.47, 0.678)), V((0, 1, 0.2)), 0.012, 0.021, 0.014, 4, 8, rigid("head"), nose)
    for sd in (1, -1):
        eye(P, pal, V((0.04 * sd, 0.372, 0.718)), 0.0115, sd, "head", lod, fwd=1.0)
    PL = Part()
    # ear (floppy, on its bone)
    ep = [B.h("ear.L") + V((-0.008, 0.0, 0.004)), B.lerp("ear.L", 0.5) + V((0.004, 0, 0)), B.t("ear.L")]
    loft(PL, ep, [0.016, 0.013, 0.01], [0.036, 0.046, 0.034], N(8, 6), rigid("ear.L"), earc, up=V((0, 1, 0)))
    # front leg
    fp = [V((0.085, 0.172, 0.47)), V((0.102, 0.162, 0.37)), V((0.108, 0.148, 0.28)), V((0.107, 0.165, 0.17)), V((0.105, 0.185, 0.075))]
    fr_ = [0.058, 0.05, 0.042, 0.037, 0.035]
    loft(PL, fp, fr_, fr_, N(10), B.seg(["front_L", "front_L_lower"]), lambda k, a: white if k >= 3 else coat, up=V((0, 1, 0)))
    ellip(PL, V((0.105, 0.215, 0.032)), V((0, 1, -0.05)), 0.045, 0.036, 0.031, 5, N(10), rigid("front_L_paw"),
          lambda k, a: pad if math.sin(a) < -0.8 else white)
    # rear leg
    rp = [V((0.078, -0.19, 0.475)), V((0.098, -0.145, 0.385)), V((0.107, -0.092, 0.298)), V((0.106, -0.13, 0.19)), V((0.101, -0.178, 0.075))]
    rr = [0.082, 0.074, 0.05, 0.039, 0.035]
    loft(PL, rp, [r * 0.8 for r in rr], rr, N(10), B.seg(["rear_L", "rear_L_lower"]), lambda k, a: white if k >= 3 else coat, up=V((0, 1, 0)))
    ellip(PL, V((0.1, -0.15, 0.032)), V((0, 1, -0.05)), 0.047, 0.036, 0.031, 5, N(10), rigid("rear_L_paw"),
          lambda k, a: pad if math.sin(a) < -0.8 else white)
    P.extend(PL).extend(PL.mirrored())
    # tail
    tp = bezier([B.h("tail0") + V((0, 0.02, -0.005)), B.t("tail0"), B.t("tail1"), B.t("tail2")], N(10))
    Rt = len(tp)
    lens = [(B.t(n) - B.h(n)).length for n in ("tail0", "tail1", "tail2")]
    cum = [sum(lens[:i + 1]) / sum(lens) for i in range(3)]
    cwt = chain_w([("tail0", cum[0]), ("tail1", cum[1]), ("tail2", 1.0)], blend=0.08)
    trr = [0.03 - 0.014 * i / (Rt - 1) for i in range(Rt)]
    loft(P, tp, trr, trr, N(8, 6), lambda p, k: cwt(k / (Rt - 1)), lambda k, a: white if (k + 0.5) / (Rt - 1) > 0.8 else coat, up=V((0, 0, 1)))
    return {"body": P}


# =============================================================================================== rig authoring (new assets)
def new_armature(name, bones):
    ad = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, ad)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for nm, h, t, par in bones:
        eb = ad.edit_bones.new(nm)
        eb.head = h
        eb.tail = t
        eb.roll = 0.0
        if par:
            eb.parent = ad.edit_bones[par]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return ob


def author_clip(arm, name, frames, pose_fn):
    """pose_fn(u in 0..1) -> {bone: dict(rot=[(world axis, angle), ...], loc=world offset, scale=(x,y,z))}.
    Rotations are hinge rotations about rest-pose (armature space) axes, converted to each bone's local frame."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    r3 = {b.name: b.matrix_local.to_3x3().normalized() for b in arm.data.bones}
    for f in range(frames):
        u = f / (frames - 1)
        pose = pose_fn(u)
        for pb in arm.pose.bones:
            spec = pose.get(pb.name, {})
            q = Quaternion()
            for ax, ang in spec.get("rot", []):
                q = Quaternion(r3[pb.name].transposed() @ V(ax), ang) @ q
            pb.rotation_quaternion = q
            pb.location = r3[pb.name].transposed() @ V(spec.get("loc", (0, 0, 0)))
            pb.scale = spec.get("scale", (1, 1, 1))
            for dp in ("location", "rotation_quaternion", "scale"):
                pb.keyframe_insert(dp, frame=f + 1)
    arm.animation_data.action = None
    return act


# =============================================================================================== swamp rabbit
RABBIT_BONES = [
    ("root", (0, 0, 0), (0, 0, 0.1), None),
    ("body", (0, -0.06, 0.13), (0, 0.08, 0.145), "root"),
    ("head", (0, 0.09, 0.165), (0, 0.17, 0.2), "body"),
    ("ear.L", (0.018, 0.122, 0.222), (0.03, 0.1, 0.285), "head"),
    ("ear.R", (-0.018, 0.122, 0.222), (-0.03, 0.1, 0.285), "head"),
    ("front_L", (0.03, 0.072, 0.115), (0.03, 0.084, 0.058), "body"),
    ("front_L_lower", (0.03, 0.084, 0.058), (0.03, 0.095, 0.012), "front_L"),
    ("front_R", (-0.03, 0.072, 0.115), (-0.03, 0.084, 0.058), "body"),
    ("front_R_lower", (-0.03, 0.084, 0.058), (-0.03, 0.095, 0.012), "front_R"),
    ("rear_L", (0.046, -0.062, 0.118), (0.05, -0.022, 0.07), "body"),
    ("rear_L_lower", (0.05, -0.022, 0.07), (0.05, -0.09, 0.024), "rear_L"),
    ("rear_L_paw", (0.05, -0.09, 0.013), (0.05, 0.02, 0.012), "rear_L_lower"),
    ("rear_R", (-0.046, -0.062, 0.118), (-0.05, -0.022, 0.07), "body"),
    ("rear_R_lower", (-0.05, -0.022, 0.07), (-0.05, -0.09, 0.024), "rear_R"),
    ("rear_R_paw", (-0.05, -0.09, 0.013), (-0.05, 0.02, 0.012), "rear_R_lower"),
    ("tail", (0, -0.125, 0.15), (0, -0.16, 0.168), "body"),
]
X = (1, 0, 0)
Y_ = (0, 1, 0)
Zax = (0, 0, 1)


def rabbit_clips(arm):
    tau = 2 * math.pi

    def sit(u):
        b = 0.012 * math.sin(tau * u)
        tw = 0.05 * math.sin(tau * u * 6) * (1 if 0.2 < u < 0.45 else 0)
        e = 0.18 * sm((u - 0.6) / 0.08) * (1 - sm((u - 0.8) / 0.08))
        return {"body": {"rot": [(X, b)]}, "head": {"rot": [(X, tw - b)]}, "ear.L": {"rot": [(Zax, e), (X, -0.5 * e)]},
                "ear.R": {"rot": [(Zax, -0.3 * e)]}}

    def nibble(u):
        d = sm(u / 0.25) * (1 - sm((u - 0.75) / 0.25))
        chew = 0.06 * math.sin(tau * u * 5) * d
        return {"body": {"rot": [(X, -0.16 * d)]}, "head": {"rot": [(X, -0.55 * d + chew)]},
                "front_L": {"rot": [(X, 0.12 * d)]}, "front_R": {"rot": [(X, 0.12 * d)]},
                "ear.L": {"rot": [(X, 0.25 * d)]}, "ear.R": {"rot": [(X, 0.25 * d)]}}

    def bound(u, amp):
        # 0 crouch, .3 push-off (rear extended back, body stretched up-forward), .55 airborne reach, .8 front landing, 1 crouch
        push = math.sin(math.pi * min(1, u / 0.6)) if u < 0.6 else 0.0
        land = math.sin(math.pi * max(0, (u - 0.45) / 0.55)) if u > 0.45 else 0.0
        return {"root": {"loc": (0, 0, 0.03 * amp * math.sin(math.pi * u))},
                "body": {"rot": [(X, (0.28 * push - 0.18 * land) * amp)]},
                "head": {"rot": [(X, (-0.2 * push + 0.2 * land) * amp)]},
                "rear_L": {"rot": [(X, -1.25 * push * amp)]}, "rear_R": {"rot": [(X, -1.25 * push * amp)]},
                "rear_L_lower": {"rot": [(X, 0.7 * push * amp)]}, "rear_R_lower": {"rot": [(X, 0.7 * push * amp)]},
                "rear_L_paw": {"rot": [(X, -0.9 * push * amp)]}, "rear_R_paw": {"rot": [(X, -0.9 * push * amp)]},
                "front_L": {"rot": [(X, (0.85 * push - 0.35 * land) * amp)]}, "front_R": {"rot": [(X, (0.95 * push - 0.3 * land) * amp)]},
                "front_L_lower": {"rot": [(X, -0.3 * push * amp)]}, "front_R_lower": {"rot": [(X, -0.3 * push * amp)]},
                "ear.L": {"rot": [(X, 0.35 * push * amp)]}, "ear.R": {"rot": [(X, 0.35 * push * amp)]},
                "tail": {"rot": [(X, 0.3 * push * amp)]}}
    author_clip(arm, "sit", 49, sit)
    author_clip(arm, "nibble", 37, nibble)
    author_clip(arm, "hop", 9, lambda u: bound(u, 1.0))
    author_clip(arm, "run", 13, lambda u: bound(u, 1.25))


def rabbit(B, pal, lod):
    N = Q(lod)
    fur = pal.sw("#7C624A")
    fur_dk = pal.sw("#654E3A")
    rust = pal.sw("#94653F")
    belly = pal.sw("#CDBDA5", thr=-0.85)
    muzzle = pal.sw("#C4B093", thr=-0.85)
    tailw = pal.sw("#F0EADF", thr=-0.9)
    ear_in = pal.sw("#A97F69")
    ear_rim = pal.sw("#3E3026")
    nose = pal.sw("#7E4F43", rough=0.4)
    ring = pal.sw("#CDB592")
    P = Part()
    nvb = N(12)

    def bsw(k, a):
        s = math.sin(a)
        fr = (k + 0.5) / (nvb - 1)
        if s < -0.45:
            return belly
        if s > 0.7:
            return fur_dk
        if fr > 0.86 and s > 0.45:
            return rust
        return fur
    ellip(P, (0, -0.012, 0.128), V((0, 1, 0.3)), 0.128, 0.074, 0.084, nvb, N(14), rigid("body"), bsw,
          prof=lambda s: (1.0 + 0.14 * max(0, -s) - 0.2 * max(0, s), 1.0 + 0.06 * max(0, -s) - 0.16 * max(0, s), 0, -0.008 * max(0, s)))
    nvh = N(10)

    def hsw(k, a):
        s = math.sin(a)
        fr = (k + 0.5) / (nvh - 1)
        if s < -0.2 and fr > 0.55:
            return muzzle
        if s < -0.55:
            return muzzle
        return fur
    ellip(P, (0, 0.128, 0.19), V((0, 1, -0.18)), 0.058, 0.043, 0.046, nvh, N(12), B.seg(["head", "body"], power=12), hsw,
          prof=lambda s: (1.0 - 0.3 * max(0, s) ** 1.5, 1.0 - 0.3 * max(0, s) ** 1.5, 0, -0.006 * max(0, s)))
    ellip(P, V((0, 0.183, 0.183)), V((0, 1, 0)), 0.006, 0.009, 0.0065, 4, 6, rigid("head"), nose)
    for sd in (1, -1):
        eye(P, pal, V((0.034 * sd, 0.148, 0.203)), 0.0095, sd, "head", lod, ring=ring, ring_r=0.0122)
    PL = Part()
    ep = [B.h("ear.L") + V((-0.004, 0.006, -0.006)), B.lerp("ear.L", 0.5), B.t("ear.L")]
    loft(PL, ep, [0.017, 0.021, 0.015], [0.0068, 0.0062, 0.0045], N(8, 6), rigid("ear.L"),
         lambda k, a: ear_rim if k >= 2 else (ear_in if math.sin(a) < -0.3 else fur), up=yz_up(ep), cap=(0.6, 1.2))
    hp = [V((0.045, -0.07, 0.14)), V((0.05, -0.04, 0.095)), V((0.05, -0.024, 0.07))]
    loft(PL, hp, [0.034, 0.036, 0.02], [0.05, 0.046, 0.022], N(10), B.seg(["rear_L", "rear_L_lower"]), fur, up=V((0, 1, 0)))
    sp = [V((0.05, -0.024, 0.07)), V((0.05, -0.06, 0.045)), V((0.05, -0.088, 0.022))]
    loft(PL, sp, [0.017, 0.015, 0.013], [0.017, 0.015, 0.013], N(8, 6), B.seg(["rear_L_lower", "rear_L_paw"]), fur, up=V((0, 0, 1)))
    fo = [V((0.05, -0.098, 0.012)), V((0.05, -0.04, 0.012)), V((0.05, 0.016, 0.01))]
    loft(PL, fo, [0.016, 0.017, 0.013], [0.012, 0.011, 0.008], N(8, 6), rigid("rear_L_paw"), lambda k, a: belly if math.sin(a) < -0.5 else fur)
    fp = [V((0.03, 0.066, 0.1)), V((0.03, 0.082, 0.056)), V((0.03, 0.094, 0.016))]
    loft(PL, fp, [0.02, 0.016, 0.014], [0.02, 0.016, 0.014], N(8, 6), B.seg(["front_L", "front_L_lower"]), fur, up=V((0, 1, 0)))
    ellip(PL, V((0.03, 0.103, 0.01)), V((0, 1, 0)), 0.015, 0.012, 0.009, 4, 8, rigid("front_L_lower"), fur)
    P.extend(PL).extend(PL.mirrored())
    ellip(P, V((0, -0.14, 0.152)), V((0, -1, 0.5)), 0.022, 0.026, 0.026, 5, N(10), rigid("tail"),
          lambda k, a: fur_dk if math.sin(a) > 0.35 and k >= 2 else tailw)
    return {"body": P}


# =============================================================================================== turtle on log
def turtle_rig_bones():
    # turtle a (large) at x -0.12, turtle b (small) at x 0.19; both on the log's crown (z 0.18) facing +Y (front)
    return [("root", (0, 0, 0), (0, 0, 0.1), None),
            ("turtle_a", (-0.12, -0.02, 0.2), (-0.12, 0.09, 0.2), "root"),
            ("head_a", (-0.12, 0.1, 0.205), (-0.12, 0.16, 0.215), "turtle_a"),
            ("turtle_b", (0.2, 0.0, 0.195), (0.21, 0.08, 0.195), "root"),
            ("head_b", (0.212, 0.076, 0.2), (0.222, 0.12, 0.205), "turtle_b")]


def turtle_clips(arm):
    tau = 2 * math.pi

    def bask(u):
        return {"head_a": {"rot": [(Zax, 0.35 * math.sin(tau * u)), (X, 0.12 + 0.05 * math.sin(tau * 2 * u))]},
                "head_b": {"rot": [(Zax, -0.25 * math.sin(tau * u + 1.0)), (X, 0.25 * sm((u - 0.3) / 0.2) * (1 - sm((u - 0.7) / 0.2)))]}}

    def slide(u):
        a = sm(u / 0.5)
        b = sm((u - 0.2) / 0.6)
        return {"turtle_a": {"rot": [(X, -0.55 * a)], "loc": (0, 0.18 * a, -0.05 * a - 0.25 * sm((u - 0.5) / 0.5))},
                "turtle_b": {"rot": [(X, -0.55 * b)], "loc": (0, 0.16 * b, -0.05 * b - 0.25 * sm((u - 0.7) / 0.3))},
                "head_a": {"rot": [(X, -0.2 * a)]}, "head_b": {"rot": [(X, -0.2 * b)]}}
    author_clip(arm, "bask", 97, bask)
    author_clip(arm, "slide", 25, slide)


def turtle_on_log(B, pal, lod):
    N = Q(lod)
    bark = pal.sw("#6B4E36")
    bark_dk = pal.sw("#523B28")
    endg = pal.sw("#BD9A6C", thr=-2)
    ringc = pal.sw("#8E6D49", thr=-2)
    moss = pal.sw("#6F8A3A")
    skin = pal.sw("#445030")
    yel = pal.sw("#DCC23C")
    plast = pal.sw("#D8C06A")
    rimc = pal.sw("#3B4526")

    def shell_tile(a):
        import numpy as np
        s, t = L.grid01()
        x = (s - 0.5) * 2
        y = (t - 0.5) * 2
        r = np.sqrt(x * x + y * y)
        a[:] = L.hex3("#56622F")
        # vertebral row (|x| < .3) split into 5, costal scutes 4 a side
        line = np.zeros_like(x, dtype=bool)
        line |= (np.abs(np.abs(x) - 0.3) < 0.025) & (r < 0.86)
        for yy in (-0.52, -0.2, 0.12, 0.44):
            line |= (np.abs(y - yy - 0.06 * np.abs(x)) < 0.022) & (np.abs(x) < 0.3)
        for yy in (-0.35, 0.02, 0.38):
            line |= (np.abs(y - yy) < 0.022) & (np.abs(x) > 0.3) & (r < 0.86)
        # yellow slider bars: one curved bar in each costal scute, a short one in each vertebral
        bars = np.zeros_like(line)
        for yc in (-0.6, -0.17, 0.2, 0.6):
            bars |= (np.abs(np.abs(x) - (0.6 + 0.08 * np.cos((y - yc) * 5))) < 0.035) & (np.abs(y - yc) < 0.14) & (r < 0.84)
        for yc in (-0.68, -0.36, -0.04, 0.28, 0.6):
            bars |= (np.abs(x) < 0.03) & (np.abs(y - yc) < 0.08)
        a[bars] = L.hex3("#D7C03A")
        a[line] = L.hex3("#2F3A1E")
        rimb = (r > 0.86)
        a[rimb] = L.hex3("#3B4526")
        ticks = rimb & (np.abs(np.sin(np.arctan2(y, x) * 11)) < 0.25)
        a[ticks] = L.hex3("#D7C03A")
    pal.tiles[0] = shell_tile

    def bark_tile(a):
        import numpy as np
        s, t = L.grid01()
        a[:] = L.hex3("#6B4E36")
        groove = np.abs(np.sin((s * 9 + 0.25 * np.sin(t * 7)) * math.pi)) < 0.18
        a[groove] = L.hex3("#4E3826")
        knot = ((s - 0.3) ** 2 + ((t - 0.6) * 0.6) ** 2) < 0.004
        a[knot] = L.hex3("#3F2D1F")
    pal.tiles[1] = bark_tile
    P = Part()
    # log along X, one closed shell: end-grain rings step in to a centre pole at each end
    main_x = [-0.42, -0.3, -0.15, 0.0, 0.15, 0.3, 0.42]
    main_r = [0.084, 0.09, 0.088, 0.092, 0.089, 0.087, 0.083]
    endr = [0.022, 0.05, 0.062]
    xs = [-0.4235, -0.423, -0.4222] + main_x + [0.4222, 0.423, 0.4235]
    rl = endr + main_r + endr[::-1]
    pts = [V((x, 0.0, 0.094)) for x in xs]
    n = N(14)
    RL = len(pts)
    proj = lambda p: ((p.x + 0.42) / 0.84, (math.atan2(p.z - 0.094, p.y) / math.pi + 1) * 0.5)

    def lsw(k, a):
        if k < 3 or k >= RL - 4:  # caps: centre ring, tan, growth ring, tan, bark lip
            j = k if k < 3 else RL - 2 - k
            return [ringc, endg, ringc, endg][j + 1] if j >= -1 else ringc
        if math.sin(a) > 0.88 and 4 <= k <= 6:
            return moss
        return ("tile", 1, proj)
    loft(P, pts, rl, rl, n, rigid("root"), lsw, up=V((0, 0, 1)), pole0=V((-0.424, 0, 0.094)), pole1=V((0.424, 0, 0.094)))
    # stub branch
    loft(P, [V((0.05, -0.06, 0.12)), V((0.09, -0.13, 0.15)), V((0.11, -0.17, 0.16))], [0.022, 0.016, 0.012], [0.022, 0.016, 0.012], N(8, 6),
         rigid("root"), bark_dk, up=V((0, 0, 1)))

    def turtle(bn, hn, c, yaw, s):
        R = Matrix.Rotation(yaw, 3, "Z")
        fwd = R @ V((0, 1, 0))
        side = R @ V((1, 0, 0))
        T = Part()
        sl, sw_, sh = 0.13 * s, 0.1 * s, 0.062 * s
        cen = c + V((0, 0, 0.012 * s))
        shell_proj = lambda p, _c=cen, _R=R: (0.5 + (_R.transposed() @ (p - _c)).x / (2 * sw_), 0.5 + (_R.transposed() @ (p - _c)).y / (2 * sl))

        def ssw(k, a):
            if math.sin(a) < -0.05:
                return plast
            return ("tile", 0, shell_proj)
        ellip(T, cen, fwd, sl, sw_, sh, N(12), N(16), rigid(bn), ssw, up=V((0, 0, 1)),
              off=lambda k, a: (0.0, 0.0), prof=lambda q: (1.0, 1.0, 0, 0))
        # flatten the plastron: pull lower vertices up
        for i, p in enumerate(T.v):
            if p.z < cen.z:
                T.v[i] = V((p.x, p.y, cen.z - (cen.z - p.z) * 0.28))
        # head + neck
        hp = [c + fwd * 0.1 * s + V((0, 0, 0.004)), c + fwd * 0.14 * s + V((0, 0, 0.012 * s)), c + fwd * 0.175 * s + V((0, 0, 0.02 * s))]
        loft(T, hp, [0.021 * s, 0.02 * s, 0.018 * s], [0.017 * s, 0.017 * s, 0.016 * s], N(8, 6), rigid(hn),
             lambda k, a: yel if abs(math.cos(a)) > 0.93 else skin)
        hc = c + fwd * 0.195 * s + V((0, 0, 0.024 * s))

        def hsw(k, a):
            co = math.cos(a)
            if abs(co) > 0.75 and k <= 3 and math.sin(a) < 0.5:
                return yel
            return skin
        ellip(T, hc, fwd + V((0, 0, -0.1)), 0.032 * s, 0.021 * s, 0.018 * s, N(8, 6), N(10), rigid(hn), hsw)
        for sd in (1, -1):
            eye(T, pal, hc + side * 0.017 * s * sd + fwd * 0.012 * s + V((0, 0, 0.005 * s)), 0.0042 * s, 0, hn, lod)
        # legs splayed (basking), tail
        for sd in (1, -1):
            for fy, ln, ang in ((0.07, 0.07, 0.7), (-0.075, 0.075, 2.3)):
                d = (R @ Matrix.Rotation(-ang * sd, 3, "Z") @ V((0, 1, 0)))
                b0 = c + fwd * fy * s + side * 0.07 * s * sd
                loft(T, [b0, b0 + d * ln * 0.55 * s + V((0, 0, -0.008 * s)), b0 + d * ln * s + V((0, 0, -0.012 * s))],
                     [0.017 * s, 0.015 * s, 0.009 * s], [0.008 * s, 0.007 * s, 0.004 * s], N(6, 4), rigid(bn), skin)
        tb = c - fwd * 0.12 * s
        loft(T, [tb, tb - fwd * 0.05 * s + V((0, 0, -0.01 * s))], [0.012 * s, 0.004 * s], [0.008 * s, 0.003 * s], 6, rigid(bn), skin)
        return T
    P.extend(turtle("turtle_a", "head_a", V((-0.12, 0.0, 0.175)), 0.12, 1.15))
    P.extend(turtle("turtle_b", "head_b", V((0.2, 0.01, 0.175)), -0.2, 0.85))
    return {"turtle_and_log": P}


# =============================================================================================== butterflies
BUTTERFLY = {"butterfly_monarch": dict(span=0.1, ground="#E9861F", border="#17130F", spot="#F7F2E8"),
             "butterfly_swallowtail": dict(span=0.12, ground="#F2CE38", border="#17130F", spot="#F7E27A", blue="#3E6FC4", orange="#E27A2A")}


def pip(x, y, poly):
    import numpy as np
    inside = np.zeros_like(x, dtype=bool)
    n = len(poly)
    for i in range(n):
        x0, y0 = poly[i]
        x1, y1 = poly[(i + 1) % n]
        cond = ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0 + 1e-12) + x0)
        inside ^= cond
    return inside


def segd(x, y, a, b):
    import numpy as np
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(x - (ax + t * dx), y - (ay + t * dy))


def smooth_poly(pts, n=6):
    out = []
    P = [V((p[0], p[1], 0)) for p in pts]
    m = len(P)
    for i in range(m):
        p0, p1, p2, p3 = P[i - 1], P[i], P[(i + 1) % m], P[(i + 2) % m]
        for j in range(n):
            u = j / n
            q = 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3)
            out.append((q.x, q.y))
    return out


def paint_butterfly(name, path):
    """RGBA 512 card: full top-view butterfly, x in -1..1 (u), y in -1..1 (v up = front). Body block in the top-left corner."""
    import numpy as np
    C = BUTTERFLY[name]
    n = 512
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    x = (xx + 0.5) / n * 2 - 1
    y = 1 - (yy + 0.5) / n * 2
    ax = np.abs(x)
    img = np.zeros((n, n, 4), dtype=np.float32)
    swallow = name == "butterfly_swallowtail"
    fore = smooth_poly([(0.04, 0.12), (0.35, 0.62), (0.78, 0.86), (0.97, 0.66), (0.86, 0.3), (0.5, 0.04), (0.08, -0.02)], 8)
    if swallow:
        hind = smooth_poly([(0.05, -0.02), (0.48, 0.02), (0.72, -0.2), (0.62, -0.5), (0.5, -0.64), (0.44, -0.98), (0.36, -0.66), (0.14, -0.6), (0.03, -0.3)], 8)
    else:
        hind = smooth_poly([(0.05, -0.02), (0.52, 0.02), (0.8, -0.24), (0.7, -0.58), (0.36, -0.74), (0.08, -0.5)], 8)
    wf = pip(ax, y, fore)
    wh = pip(ax, y, hind)
    wing = wf | wh

    def shrink(poly, k, cx, cy):
        return [(cx + (px - cx) * k, cy + (py - cy) * k) for px, py in poly]
    inner = pip(ax, y, shrink(fore, 0.84, 0.3, 0.3)) | pip(ax, y, shrink(hind, 0.82, 0.3, -0.3))
    rgb = np.zeros((n, n, 3), dtype=np.float32)
    rgb[:] = L.hex3(C["border"])
    rgb[inner] = L.hex3(C["ground"])
    blk = np.zeros_like(wing)
    if swallow:
        for a0, a1, w in (((0.1, 0.1), (0.3, 0.72), 0.06), ((0.28, 0.12), (0.5, 0.82), 0.05), ((0.5, 0.18), (0.7, 0.86), 0.045),
                          ((0.06, 0.02), (0.2, -0.55), 0.05), ((0.1, 0.0), (0.04, 0.3), 0.08)):
            blk |= segd(ax, y, a0, a1) < w
        # blue + orange spots along the hindwing margin
        for cx, cy in ((0.2, -0.56), (0.34, -0.5), (0.5, -0.42), (0.6, -0.26)):
            d = np.hypot(ax - cx, y - cy)
            rgb[wing & (d < 0.045)] = L.hex3(C["blue"])
        d = np.hypot(ax - 0.4, y - -0.62)
        rgb[wing & (d < 0.04)] = L.hex3(C["orange"])
    else:
        for a0, a1 in (((0.06, 0.08), (0.5, 0.78)), ((0.06, 0.06), (0.78, 0.62)), ((0.06, 0.04), (0.84, 0.36)), ((0.06, 0.02), (0.6, 0.1)),
                       ((0.06, -0.02), (0.72, -0.28)), ((0.06, -0.04), (0.56, -0.6)), ((0.06, -0.05), (0.26, -0.68)), ((0.3, 0.3), (0.7, 0.8))):
            blk |= segd(ax, y, a0, a1) < 0.016
        blk |= (y > 0.55) & (ax > 0.62) & wf  # dark forewing tip
    rgb[blk & inner] = L.hex3(C["border"])
    # spots in the border band
    band = wing & ~inner
    for poly in (fore, hind):
        for i in range(0, len(poly), 3):
            px, py = poly[i]
            if px < 0.15:
                continue
            cx, cy = 0.3 + (px - 0.3) * 0.93, (0.3 if poly is fore else -0.3) + (py - (0.3 if poly is fore else -0.3)) * 0.93
            d = np.hypot(ax - cx, y - cy)
            rgb[band & (d < 0.018)] = L.hex3(C["spot"])
    img[..., :3] = rgb
    img[..., 3] = wing.astype(np.float32)
    # body/antenna colour block (top-left corner) for the body mesh
    img[0:24, 0:24, :3] = L.hex3("#1C1712")
    img[0:24, 0:24, 3] = 1.0
    im = bpy.data.images.new(name + "_albedo.png", n, n, alpha=True)
    im.colorspace_settings.name = "sRGB"
    im.pixels.foreach_set(img[::-1].ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    return im


def butterfly(name):
    C = BUTTERFLY[name]

    def build(B, pal, lod):
        h = C["span"] / 2
        P = Part()
        # two quads (wing.L at +X, wing.R at -X) with explicit card UVs, and a small body on root
        for sd, bn in ((1, "wing.L"), (-1, "wing.R")):
            ids = [P.add_v(V((0.0, -h, 0.0)), {bn: 1.0}), P.add_v(V((h * sd, -h, 0.0)), {bn: 1.0}), P.add_v(V((h * sd, h, 0.0)), {bn: 1.0}),
                   P.add_v(V((0.0, h, 0.0)), {bn: 1.0})]
            P.add_f(tuple(ids), ("card", sd, h))
        bp = [V((0, -0.024 * h / 0.05, 0.0015)), V((0, 0.0, 0.002)), V((0, 0.018 * h / 0.05, 0.002))]
        loft(P, bp, [0.0028, 0.0034, 0.0032], [0.0028, 0.0034, 0.0032], 6, rigid("root"), ("body",), up=V((0, 0, 1)))
        for sd in (1, -1):
            a0 = V((0.0015 * sd, 0.019 * h / 0.05, 0.003))
            loft(P, [a0, a0 + V((0.008 * sd, 0.02, 0.004))], [0.0005, 0.0004], [0.0005, 0.0004], 4, rigid("root"), ("body",), up=V((0, 0, 1)))
        return {"wings": P}
    return build

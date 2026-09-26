"""Stylised wildlife (Firewatch / Sable / A Short Hike) rebuilt on Codex's EXISTING rigs and clips.

OCIO=assets-src/preview.ocio blender -b -P assets-src/wildlife/build_wildlife_stylised.py -- [target ...]   (none = all)

For each target the Codex glb in assets-src/wildlife/codex_original/ is imported (armature, bone rests and every
action kept exactly), its meshes are deleted, new meshes are generated from the rest bone positions and weighted
to the same bones, and the glb is re-exported under the same name into game/assets/v2/wildlife/. New assets
(mallard_hen, swamp_rabbit) get their rig from a sibling (mallard) or from build_rabbit_rig().
Style rules: docs/CHECKPOINT-wildlife.md.
"""
import bpy, sys, os, json, math
from mathutils import Vector, Matrix, Quaternion, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wl_lib as L
from wl_lib import Part, Pal, Bones, loft, ellip, bezier, rigid, blend_t, chain_w, yz_up, sm

V = Vector
Z = V((0, 0, 1))


def Q(lod):
    q = 0.5 if lod else 1.0
    return lambda x, lo=4: max(lo, int(round(x * q / 2.0)) * 2) if x >= lo else x


def ringt(R):
    return lambda p, k: k / max(1, R - 1)


def eye(P, pal, c, r, side, bone, lod, ring=None, ring_r=None):
    """dark eye (slightly flattened sphere facing sideways) + a small highlight; optional coloured ring behind."""
    dark = pal.sw("#17120F", "#17120F", rough=0.25)
    axis = V((side, 0.25, 0.1)).normalized()
    n = 6 if lod else 8
    ellip(P, c, axis, r * 0.7, r, r, 4 if lod else 6, n, rigid(bone), dark)
    if ring and ring_r:
        ellip(P, c - axis * r * 0.25, axis, r * 0.45, ring_r, ring_r, 4, n, rigid(bone), ring)
    hl = pal.sw("#FFFFFF", "#FFFFFF", rough=0.3)
    if not lod:
        ellip(P, c + axis * r * 0.62 + V((0, r * 0.25, r * 0.3)), axis, r * 0.12, r * 0.28, r * 0.28, 4, 6, rigid(bone), hl)


# =============================================================================================== heron
def heron(B, pal, lod):
    N = Q(lod)
    P = Part()
    slate = pal.sw("#6F869B")
    slate_dk = pal.sw("#4E6073")
    belly = pal.sw("#58697C", "#46546A")
    black = pal.sw("#23272E")
    neckc = pal.sw("#A59C94")
    pale = pal.sw("#E9E4DA", thr=-0.8)
    white = pal.sw("#F4F1EA", thr=-0.8)
    bill_u = pal.sw("#D9A12E")
    bill_l = pal.sw("#EDC048")
    legc = pal.sw("#6F6A48")
    thigh = pal.sw("#94593A")
    cov = pal.sw("#8499AD")
    flight = pal.sw("#55677B")
    prim = pal.sw("#2B3039")
    under = pal.sw("#6A7B8D", "#5A6A7C")
    yel = pal.sw("#E9C646")
    # body: tilted egg, chest high
    ax = V((0, 1, 0.42)).normalized()

    def bsw(k, a):
        return slate if math.sin(a) > -0.15 else belly
    ellip(P, (0, -0.065, 0.672), ax, 0.235, 0.1, 0.122, N(12), N(14), blend_t("body", "tail", 0.2, 0.27, lambda p: -p.y), bsw,
          prof=lambda s: (1.0 + 0.08 * s, 1.0 + 0.1 * s, 0, 0.0))
    # shoulder patch (black) on each flank, where the folded wing's bend sits
    # tail
    loft(P, [(0, -0.2, 0.655), (0, -0.27, 0.635), (0, -0.335, 0.61)], [0.05, 0.047, 0.032], [0.022, 0.013, 0.006], N(8),
         rigid("tail"), slate_dk)
    # neck: S-curve through the neck chain
    ctrl = [(0, 0.10, 0.70), (0, 0.118, 0.775), (0, 0.082, 0.853), (0, 0.036, 0.912), (0, 0.046, 0.967), (0, 0.096, 1.017), (0, 0.158, 1.052)]
    pts = bezier(ctrl, N(14))
    R = len(pts)
    rr = [0.052 - 0.024 * sm(i / (R - 1) / 0.35) + 0.002 * sm((i / (R - 1) - 0.8) / 0.2) for i in range(R)]
    cw = chain_w([("body", 0.07), ("neck", 0.5), ("neck_upper", 0.93), ("head", 1.0)], blend=0.07)
    loft(P, pts, [r * 0.86 for r in rr], rr, N(10), lambda p, k: cw(k / (R - 1)),
         lambda k, a: pale if math.sin(a) < -0.6 else neckc, up=yz_up(pts), pole0=None, pole1=None)
    # chest plumes (bib) hanging from the lower neck
    bp = [(0, 0.128, 0.815), (0, 0.152, 0.745), (0, 0.165, 0.675), (0, 0.158, 0.615)]
    loft(P, bp, [0.034, 0.046, 0.042, 0.014], [0.022, 0.026, 0.02, 0.008], N(8), B.seg(["neck", "body"], power=6), pale, up=yz_up(bp))
    # head
    hax = (B.t("head") - B.h("head")).normalized()

    def hsw(k, a):
        s = math.sin(a)
        if s > 0.82:
            return white
        if s > 0.3 and 1 <= k <= N(10) - 2:
            return black
        return white
    ellip(P, (0, 0.192, 1.068), hax, 0.058, 0.03, 0.036, N(10), N(12), rigid("head"), hsw)
    # plumes
    for sx in (-0.006, 0.006):
        loft(P, [(sx, 0.16, 1.088), (sx * 2, 0.09, 1.083), (sx * 3, 0.02, 1.06)], [0.011, 0.007, 0.003], [0.006, 0.004, 0.002], 6,
             rigid("head"), black)
    # bill (dagger)
    bpts = [(0, 0.236, 1.069), (0, 0.30, 1.071), (0, 0.37, 1.068), (0, 0.43, 1.063)]
    loft(P, bpts, [0.014, 0.011, 0.007, 0.004], [0.019, 0.014, 0.009, 0.005], N(8), rigid("head"),
         lambda k, a: bill_u if math.sin(a) > 0.2 else bill_l, pole0=None, pole1=V((0, 0.478, 1.06)))
    for sd in (1, -1):
        eye(P, pal, V((0.026 * sd, 0.216, 1.079)), 0.0075, sd, "head", lod, ring=yel, ring_r=0.0105)
    PL = Part()
    # wing L
    r0, el, tip = V((0.05, -0.035, 0.715)), B.t("wing.L"), B.t("wingtip.L") + V((0.02, -0.005, -0.002))
    wp = bezier([r0, el, tip], N(12))
    R = len(wp)
    te = (el - r0).length / ((el - r0).length + (tip - el).length)

    def chord(s):
        return 0.30 + 0.07 * math.sin(min(1, s / 0.6) * math.pi / 2) - 0.25 * sm((s - 0.62) / 0.38) ** 1.4

    cws = chain_w([("wing.L", te), ("wingtip.L", 1.0)], blend=0.05)
    ss = [i / (R - 1) for i in range(R)]
    cs = [chord(s) for s in ss]
    th = [0.032 - 0.022 * s for s in ss]

    def wsw(k, a):
        s = (k + 0.5) / (R - 1)
        up = math.sin(a) > 0
        if s > 0.6 or k >= R - 1:
            return prim
        return cov if math.cos(a) < 0.05 else flight
    # centre shifted back so the leading edge sits ~3.5 cm in front of the bone line (A points back for the L wing)
    loft(PL, wp, [c / 2 for c in cs], th, N(12), lambda p, k: cws(k / (R - 1)), wsw,
         off=lambda k, a: (cs[k] / 2 - 0.035, 0.0), pole0=True, pole1=True)
    # leg L
    lp = [V((0.05, -0.076, 0.625)), V((0.051, -0.086, 0.52)), V((0.052, -0.095, 0.40)), V((0.052, -0.1, 0.29)), V((0.052, -0.094, 0.255)),
          V((0.052, -0.075, 0.14)), V((0.052, -0.058, 0.02))]
    lr = [0.026, 0.02, 0.0105, 0.0115, 0.0105, 0.0085, 0.0085]
    loft(PL, lp, lr, lr, N(8, 6), L.Bones.seg(B, ["leg.L", "foot.L"], power=8), lambda k, a: thigh if k <= 0 else legc,
         up=V((0, 1, 0)), pole0=None, pole1=True)
    F = V((0.052, -0.058, 0.006))
    for d, ln in ((V((0, 1, 0)), 0.085), (V((0.55, 0.84, 0)), 0.075), (V((-0.55, 0.84, 0)), 0.075), (V((0, -1, 0)), 0.04)):
        loft(PL, [F, F + d * ln * 0.55, F + d * ln], [0.0055, 0.0045, 0.003], [0.005, 0.004, 0.0028], 6, rigid("foot.L"), legc)
    P.extend(PL).extend(PL.mirrored())
    return {"body": P}


# =============================================================================================== songbirds
SONG = {
    "cardinal": dict(body="#C62A2E", body_dk="#A61F26", under="#D23A38", head="#CC2C30", wing="#A3222A", wing_dk="#861A22",
                     tail="#9E2028", bill="#EE6A2E", mask="#17130F", crest=0.035, bill_len=0.026, bill_w=0.011, legs="#B88A7A"),
    "blue_jay": dict(body="#5286C8", body_dk="#3F6EB0", under="#EEEDE8", head="#5A8ED0", wing="#3F7ACB", wing_dk="#1C1F26",
                     tail="#4A82CC", bill="#1E1F24", mask=None, crest=0.03, bill_len=0.03, bill_w=0.0085, legs="#3A3B40",
                     face="#F2F1EC", necklace="#1A1B20", bars="#1C1F26", white="#F7F7F3"),
    "mockingbird": dict(body="#8E9295", body_dk="#7A7E82", under="#E7E4DD", head="#90949A", wing="#44474C", wing_dk="#2F3136",
                        tail="#393B40", bill="#1E1F22", mask=None, crest=0.0, bill_len=0.028, bill_w=0.0065, legs="#3A3B3F",
                        white="#F4F3EF", eyeline="#5A5D61"),
}


def songbird(name):
    C = SONG[name]

    def build(B, pal, lod):
        N = Q(lod)
        P = Part()
        body = pal.sw(C["body"])
        body_dk = pal.sw(C["body_dk"])
        under = pal.sw(C["under"], thr=-0.7)
        headc = pal.sw(C["head"])
        wing = pal.sw(C["wing"])
        wing_dk = pal.sw(C["wing_dk"])
        tailc = pal.sw(C["tail"])
        billc = pal.sw(C["bill"], rough=0.5)
        legc = pal.sw(C["legs"])
        mask = pal.sw(C["mask"]) if C.get("mask") else None
        white = pal.sw(C["white"], thr=-0.9) if C.get("white") else None
        face = pal.sw(C["face"], thr=-0.9) if C.get("face") else None
        neckl = pal.sw(C["necklace"]) if C.get("necklace") else None
        bars = pal.sw(C["bars"]) if C.get("bars") else None
        ax = V((0, 1, 0.62)).normalized()
        nvb = N(10)

        def bsw(k, a):
            s = math.sin(a)
            front = k / max(1, nvb - 2)
            if name == "cardinal":
                return body if s > -0.25 else under
            if neckl is not None and 0.8 < front < 0.94 and -0.75 < s < 0.45:
                return neckl
            return body if s > -0.05 else under
        ellip(P, (0, -0.004, 0.086), ax, 0.054, 0.031, 0.036, nvb, N(12), blend_t("body", "tail", 0.045, 0.058, lambda p: -p.y), bsw,
              prof=lambda s: (1.0 + 0.06 * s, 1.0 + 0.04 * s, 0, 0))
        # head
        nvh = N(10)
        hc = V((0, 0.03, 0.128))

        def hsw(k, a):
            s, c = math.sin(a), math.cos(a)
            fr = (k + 0.5) / (nvh - 1)
            if name == "cardinal":
                if fr > 0.62 and s < 0.25:
                    return mask
                return headc
            if name == "blue_jay":
                if fr > 0.45 and s < 0.1:
                    return face
                if fr > 0.3 and s < -0.3:
                    return face
                return headc
            if s < -0.2 and fr > 0.3:
                return under
            return headc
        ellip(P, hc, V((0, 1, 0.12)).normalized(), 0.029, 0.0235, 0.0245, nvh, N(12), rigid("head"), hsw)
        # crest
        if C["crest"]:
            cr = C["crest"]
            cp = [V((0, 0.024, 0.143)), V((0, 0.013, 0.143 + cr * 0.5)), V((0, -0.003, 0.143 + cr))]
            loft(P, cp, [0.011, 0.0075, 0.003], [0.013, 0.008, 0.004], N(8, 6), rigid("head"), headc, up=yz_up(cp))
        # bill
        bl, bw = C["bill_len"], C["bill_w"]
        b0 = V((0, 0.05, 0.1245))
        loft(P, [b0, b0 + V((0, bl * 0.45, -0.001))], [bw, bw * 0.62], [bw * 0.95, bw * 0.58], N(8, 6), rigid("head"), billc,
             pole0=None, pole1=b0 + V((0, bl, -0.0035)))
        for sd in (1, -1):
            eye(P, pal, V((0.0195 * sd, 0.042, 0.133)), 0.0045, sd, "head", lod)
        # tail
        tl = {"cardinal": 0.13, "blue_jay": 0.155, "mockingbird": 0.15}[name]
        tp = [V((0, -0.042, 0.08)), V((0, -0.042 - (tl - 0.042) * 0.45, 0.066)), V((0, -tl, 0.046))]
        RT = 3

        def tsw(k, a):
            c = math.cos(a)
            if name == "blue_jay":
                if k >= RT - 1:
                    return white
                if abs(c) > 0.85 and k >= 1:
                    return white
                return tailc
            if name == "mockingbird" and abs(c) > 0.8:
                return white
            return tailc
        loft(P, tp, [0.014, 0.021, 0.027], [0.009, 0.0065, 0.0045], N(8, 6), blend_t("body", "tail", 0.045, 0.06, lambda p: -p.y), tsw,
             up=V((0, 0, 1)), pole1=True, cap=(0.6, 0.35))
        PL = Part()
        r0, el, tip = V((0.018, 0.026, 0.1)), B.t("wing.L"), B.t("wingtip.L") + V((0.003, -0.004, 0))
        wp = bezier([r0, el, tip], N(10))
        R = len(wp)
        te = (el - r0).length / ((el - r0).length + (tip - el).length)
        cws = chain_w([("wing.L", te), ("wingtip.L", 1.0)], blend=0.06)
        cs = [0.034 + 0.02 * math.sin(min(1, s / 0.45) * math.pi / 2) - 0.034 * sm((s - 0.6) / 0.4) ** 1.3 for s in (i / (R - 1) for i in range(R))]
        th = [0.0085 - 0.005 * i / (R - 1) for i in range(R)]

        def wsw(k, a):
            s = (k + 0.5) / (R - 1)
            up = math.sin(a) > 0
            c = math.cos(a)
            if name == "blue_jay":
                if c > 0.55 and 0.25 < s < 0.62:
                    return white
                if bars is not None and k % 2 == 1 and s < 0.85:
                    return bars
                return wing if s < 0.62 else wing_dk
            if name == "mockingbird":
                if (0.18 < s < 0.3 or 0.38 < s < 0.48) and c < 0.2:
                    return white
                if 0.6 < s < 0.72:
                    return white
                return wing if s < 0.62 else wing_dk
            return wing if s < 0.62 else wing_dk
        loft(PL, wp, [c / 2 for c in cs], th, N(10), lambda p, k: cws(k / (R - 1)), wsw, off=lambda k, a: (cs[k] / 2 - 0.008, 0.0))
        # leg + toes
        lp = [V((0.012, -0.004, 0.052)), V((0.013, -0.012, 0.032)), V((0.013, -0.007, 0.013)), V((0.013, -0.003, 0.004))]
        loft(PL, lp, [0.0042, 0.0032, 0.0028, 0.0026], [0.0042, 0.0032, 0.0028, 0.0026], 6, B.seg(["leg.L", "foot.L"]), legc,
             up=V((0, 1, 0)), pole0=None)
        F = V((0.013, -0.003, 0.0025))
        for d, ln in ((V((0, 1, 0)), 0.016), (V((0.5, 0.86, 0)), 0.013), (V((-0.5, 0.86, 0)), 0.013), (V((0, -1, 0)), 0.011)):
            loft(PL, [F, F + d * ln], [0.0018, 0.0014], [0.0017, 0.0013], 4, rigid("foot.L"), legc)
        P.extend(PL).extend(PL.mirrored())
        return {"body": P}
    return build


# ----------------------------------------------------------------------------------------------- folded wings
def fcurves(act):
    out = []
    for lay in act.layers:
        for st in lay.strips:
            for cb in st.channelbags:
                out += list(cb.fcurves)
    return out


def set_const(act, bone, prop, values):
    dp = 'pose.bones["%s"].%s' % (bone, prop)
    for fc in fcurves(act):
        if fc.data_path == dp:
            v = values[fc.array_index]
            for kp in fc.keyframe_points:
                kp.co[1] = v
                kp.handle_left[1] = v
                kp.handle_right[1] = v
            fc.update()


def fold_wings(arm, clips, span, chord_scale, span_scale=0.55, tilt=0.25, fwd=0.0, loc=(0, 0, 0), tip_bend=0.0):
    """Resting clips fold the spread rest wing with ONE constant pose per clip (Codex's keys: rotate back + 0.55
    span scale). Re-keyed here so the folded wing lies along the flank: span back along `span` (L side), chord
    hanging down (tilted in by `tilt`), chord scaled by chord_scale, optional outward offset `loc` (armature space).
    Values only; key times, clip names and lengths are untouched."""
    for side, sx in (("L", 1), ("R", -1)):
        bn = arm.data.bones["wing." + side]
        r3 = bn.matrix_local.to_3x3().normalized()
        s0 = r3.col[1].normalized()
        back = V((0, -1, 0))
        c0 = (back - s0 * s0.dot(back)).normalized()
        t0 = c0.cross(s0)
        s1 = V((span[0] * sx, span[1], span[2])).normalized()
        c1 = V((-tilt * sx, fwd, -1.0))
        c1 = (c1 - s1 * s1.dot(c1)).normalized()
        t1 = c1.cross(s1)
        F0 = Matrix((s0, c0, t0)).transposed()
        F1 = Matrix((s1, c1, t1)).transposed()
        Rw = F1 @ F0.transposed()
        Rb = r3.transposed() @ Rw @ r3
        q = Rb.to_quaternion()
        cl = r3.transposed() @ c0
        sc = [1.0, span_scale, 1.0]
        sc[0 if abs(cl.x) > abs(cl.z) else 2] = chord_scale
        lw = V((loc[0] * sx, loc[1], loc[2]))
        # basis location is in the bone's rest frame (parent at rest)
        ll = r3.transposed() @ lw
        qt = Quaternion(V((0, 0, 1)), tip_bend * sx)  # wingtip about its local z: keeps the hand in the fold plane
        for act in clips:
            a = bpy.data.actions.get(act)
            set_const(a, "wing." + side, "rotation_quaternion", (q.w, q.x, q.y, q.z))
            set_const(a, "wing." + side, "scale", sc)
            set_const(a, "wing." + side, "location", ll)
            set_const(a, "wingtip." + side, "rotation_quaternion", (qt.w, qt.x, qt.y, qt.z))
            set_const(a, "wingtip." + side, "scale", (1, 1, 1))
            set_const(a, "wingtip." + side, "location", (0, 0, 0))


FOLD = {
    "great_blue_heron": dict(clips=["stand", "fish"], span=(0.08, -1.0, -0.5), chord_scale=0.42, span_scale=0.4, tilt=0.45, loc=(0.016, 0, 0.01)),
    "cardinal": dict(clips=["perch"], span=(0.1, -1.0, -0.62), chord_scale=0.5, span_scale=0.6, tilt=0.3, loc=(0.008, -0.012, 0.004)),
}
FOLD["mallard"] = dict(clips=["float", "idle", "preen"], span=(0.05, -1.0, -0.08), chord_scale=0.55, span_scale=0.5, tilt=-0.9, loc=(0.012, 0, -0.002))
FOLD["mallard_hen"] = FOLD["mallard"]
FOLD["blue_jay"] = FOLD["cardinal"]
FOLD["mockingbird"] = FOLD["cardinal"]

import wl_species as S
BUILDERS = {"great_blue_heron": heron, "cardinal": songbird("cardinal"), "blue_jay": songbird("blue_jay"),
            "mockingbird": songbird("mockingbird"), "mallard": S.mallard(False), "mallard_hen": S.mallard(True),
            "grey_squirrel": S.squirrel, "dog": S.dog, "swamp_rabbit": S.rabbit, "turtle_on_log": S.turtle_on_log,
            "butterfly_monarch": S.butterfly("butterfly_monarch"), "butterfly_swallowtail": S.butterfly("butterfly_swallowtail")}
RIG_FROM = {"mallard_hen": "mallard"}          # new targets: which Codex glb lends its rig and clips
ATLAS_OF = {"mallard_hen": "mallard"}          # species sharing an atlas
MAT_OPTS = {"butterfly_monarch": {"cull": False, "alpha": True}, "butterfly_swallowtail": {"cull": False, "alpha": True}}
NEW_RIG = {"swamp_rabbit": ("swamp_rabbit_rig", S.RABBIT_BONES, S.rabbit_clips), "turtle_on_log": ("turtle_on_log_rig", S.turtle_rig_bones(), S.turtle_clips)}
PALETTES = {}


def build(target):
    lod = target.endswith("_lod1")
    base = target[:-5] if lod else target
    src = RIG_FROM.get(base, base) + ("_lod1" if lod else "")
    sp = os.path.join(L.ORIG, src + ".glb")
    if os.path.exists(sp):
        arm, keep = L.load_rig(sp)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.render.fps = 24
        arm = None
        fr = bpy.data.objects.new("front_reference", None)
        bpy.context.scene.collection.objects.link(fr)
        fr["meaning"] = "Blender +Y / Godot -Z visual extent"
    if base in NEW_RIG:
        rname, rbones, clips = NEW_RIG[base]
        assert arm is None
        arm = S.new_armature(rname, rbones)
        clips(arm)
        arm.data.pose_position = "REST"
    bones = Bones(arm)
    if base in FOLD:
        fo = dict(FOLD[base])
        fold_wings(arm, fo.pop("clips"), **fo)
    import wl_poses
    wl_poses.apply(arm, base)
    pal = Pal()
    parts = BUILDERS[base](bones, pal, lod)
    atlas = ATLAS_OF.get(base, base)
    alb = os.path.join(L.OUT, atlas + "_albedo.png")
    orm = os.path.join(L.OUT, atlas + "_orm.png")
    if base.startswith("butterfly_"):
        img = S.paint_butterfly(base, alb)
        oimg = L.Pal().images("/tmp/_unused_alb.png", orm)[1]
    else:
        img, oimg = pal.images(alb, orm)
        if atlas in PALETTES:
            assert PALETTES[atlas] == pal.keys, "palette drift between %s targets" % atlas
        PALETTES[atlas] = list(pal.keys)
    opts = MAT_OPTS.get(base, {})
    mat = L.make_material(atlas, img, oimg, cull=opts.get("cull", True), alpha_clip=opts.get("alpha", False))
    info = {"target": target, "parts": {}, "palette": [k[0] for k in pal.keys]}
    names = [b.name for b in arm.data.bones]
    ys = []
    for nm, P in parts.items():
        L.make_obj(nm, P, arm, pal, mat, names)
        info["parts"][nm] = P.tris()
        ys += [v.y for v in P.v]
    info["triangles"] = sum(info["parts"].values())
    fr = bpy.data.objects.get("front_reference")
    if fr:
        fr.location.y = max(ys)
    glb = os.path.join(L.OUT, target + ".glb")
    L.export(glb)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(L.SRC, target + ".blend"), compress=True)
    info["sha256"] = L.sha(glb)
    info["bytes"] = os.path.getsize(glb)
    d = os.path.join(L.SRC, "build_report")
    os.makedirs(d, exist_ok=True)
    json.dump(info, open(os.path.join(d, target + ".json"), "w"), indent=1)
    print("BUILT", target, info["triangles"], "tris")


ALL = ["great_blue_heron", "great_blue_heron_lod1", "cardinal", "cardinal_lod1", "blue_jay", "blue_jay_lod1", "mockingbird", "mockingbird_lod1",
       "mallard", "mallard_lod1", "mallard_hen", "mallard_hen_lod1", "grey_squirrel", "dog", "dog_lod1", "swamp_rabbit", "turtle_on_log",
       "butterfly_monarch", "butterfly_swallowtail"]


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.context.preferences.filepaths.save_version = 0
    for t in (argv or ALL):
        build(t)


if __name__ == "__main__":
    main()

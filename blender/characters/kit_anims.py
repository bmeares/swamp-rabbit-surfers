# b40 CHAR: personality idles for the real people, keyed on the Codex rig (same 18 bones) by a small FK/IK poser.
# Coordinates: armature space, Z up, the character faces +Y, +X is the character's RIGHT (bones "*.L" are on +X).
# Every clip keys every bone (rotation + location), so a blend from walk/talk never leaves a bone in another pose.
# HOLD (filled by add()) gives the posed matrix of the bone that carries each prop, so kit_parts can author the prop
# where it should sit in the pose (book against the chest, clipboard tilted to read) and map it back to rest space.
import bpy, math
from mathutils import Vector, Matrix, Quaternion, Euler

FPS = 24
HOLD = {}
RA, LA = ".L", ".R"  # right arm (+X), left arm (-X)


def V(*a):
    return Vector(a)


class Poser:
    def __init__(self, arm):
        self.arm = arm
        self.rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in arm.data.bones}
        self.length = {b.name: b.length for b in arm.data.bones}
        order = []

        def visit(b):
            order.append(b.name)
            for c in b.children:
                visit(c)
        for b in arm.data.bones:
            if b.parent is None:
                visit(b)
        self.order = order

    def head_of(self, posed, b):
        p = self.parent[b]
        if p is None:
            return self.rest[b].translation.copy()
        return (posed[p] @ self.rest[p].inverted() @ self.rest[b]).translation

    def inherited(self, posed, b):
        p = self.parent[b]
        if p is None:
            return self.rest[b].copy()
        return posed[p] @ self.rest[p].inverted() @ self.rest[b]

    def solve(self, spec):
        """spec: bone -> ("aim", dir, twist_deg) | ("rot", Quaternion armature-space delta) ; "hips_loc": Vector offset;
        ("ik", side, target, pole) entries under key "ik_<side>" expand to upper_arm/forearm aims (+ optional hand aim)."""
        spec = dict(spec)
        posed = {}
        for b in self.order:
            m = self.inherited(posed, b)
            if b == "hips" and "hips_loc" in spec:
                m = Matrix.Translation(spec["hips_loc"]) @ m
            # arm IK needs the posed shoulder: resolve when we reach the upper arm
            for side in (RA, LA):
                if b == "upper_arm" + side and ("ik" + side) in spec:
                    target, pole = spec["ik" + side][:2]
                    S = m.translation
                    l1, l2 = self.length["upper_arm" + side], self.length["forearm" + side]
                    E = ik2(S, target, l1, l2, pole)
                    spec.setdefault("upper_arm" + side, ("aim", E - S, spec["ik" + side][2] if len(spec["ik" + side]) > 2 else 0))
                    spec.setdefault("forearm" + side, ("aim", target - E, 0))
            s = spec.get(b)
            if s:
                rot3 = m.to_3x3().normalized()
                if s[0] == "aim":
                    cur = rot3.col[1].normalized()
                    q = cur.rotation_difference(s[1].normalized())
                    rot3 = q.to_matrix() @ rot3
                    if len(s) > 2 and s[2]:
                        rot3 = Quaternion(s[1].normalized(), math.radians(s[2])).to_matrix() @ rot3
                elif s[0] == "rot":
                    rot3 = s[1].to_matrix() @ rot3
                t = m.translation.copy()
                m = rot3.to_4x4()
                m.translation = t
            posed[b] = m
        return posed

    def basis(self, posed):
        out = {}
        for b in self.order:
            p = self.parent[b]
            if p is None:
                ref = self.rest[b]
            else:
                ref = posed[p] @ self.rest[p].inverted() @ self.rest[b]
            out[b] = ref.inverted() @ posed[b]
        return out


def ik2(S, T, l1, l2, pole):
    d = T - S
    L = d.length
    L = max(1e-4, min(L, (l1 + l2) * 0.999))
    dn = d.normalized()
    a = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    h = math.sqrt(max(0.0, l1 * l1 - a * a))
    pn = (pole - dn * pole.dot(dn))
    if pn.length < 1e-5:
        pn = V(0, 0, -1) - dn * dn.z
    pn.normalize()
    return S + dn * a + pn * h


def rot(x=0.0, y=0.0, z=0.0):
    """armature-space delta: pitch about X (+ = lean back... use negative to lean forward), roll Y, yaw Z (degrees)."""
    return Euler((math.radians(x), math.radians(y), math.radians(z)), "XYZ").to_quaternion()


def relaxed(p, side, fwd=0.04, out=0.10):
    """arms hanging relaxed (aim specs)."""
    sx = 1 if side == RA else -1
    return {"upper_arm" + side: ("aim", V(sx * out, fwd, -1), 0), "forearm" + side: ("aim", V(sx * out * 0.4, fwd + 0.12, -1), 0),
            "hand" + side: ("aim", V(sx * out * 0.3, fwd + 0.1, -1), 0)}


def key_clip(arm, poser, name, frames):
    """frames: list of (frame, spec). Loops: the last frame should repeat the first."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for f, spec in frames:
        posed = poser.solve(spec)
        bs = poser.basis(posed)
        for b, m in bs.items():
            pb = arm.pose.bones[b]
            loc, q, sc = m.decompose()
            pb.location = loc
            pb.rotation_quaternion = q
            pb.scale = (1, 1, 1)
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("scale", frame=f)
    arm.animation_data.action = None
    return act


def merge(*ds):
    out = {}
    for d in ds:
        out.update(d)
    return out


# --- props, shared with kit_parts (rest-space guitar, posed book / clipboard) ------------------------------------
def guitar_frame(rig):
    sc = rig.scale
    hz = rig.hips.z
    ax = V(-math.cos(math.radians(32)), 0, math.sin(math.radians(32)))
    c0 = V(0.07 * sc, 0.17 * sc, hz + 0.02)
    return c0, ax


def add(arm, rig, kind):
    """Add the personality clips to this rig's armature. Fills HOLD."""
    HOLD.clear()
    if kind not in ("adult", "elder"):
        return
    P = Poser(arm)
    sc = rig.scale
    st = rig.neck0.z
    hz = rig.hips.z
    breathe = lambda k: {"spine": ("rot", rot(x=1.2 * k))}
    base = merge(relaxed(P, RA), relaxed(P, LA))

    # Steve: tuning the guitar. Left hand twists a peg at the headstock, right hand plucks over the soundhole.
    c0, ax = guitar_frame(rig)
    nrm = V(0, 1, 0)
    head_peg = c0 + ax * 0.80 * sc + nrm * 0.07
    hole = c0 + ax * 0.10 * sc + nrm * 0.11

    def steve(k, pluck, twist):
        return merge({"ik" + LA: (head_peg + V(0, 0.0, -0.03), V(-0.3, -0.5, -1)), "hand" + LA: ("aim", V(-0.2, 0.5, 0.6), twist),
                      "ik" + RA: (hole + V(0.02, 0.02 + pluck, 0.04), V(0.6, -0.3, -1)), "hand" + RA: ("aim", V(-0.5, 0.5, -0.6), 0),
                      "neck": ("rot", rot(x=-8, z=-10)), "head": ("rot", rot(x=-10 - 4 * k, y=6, z=-16)),
                      "spine": ("rot", rot(x=-3 + k))})
    key_clip(arm, P, "idle_guitar", [(1, steve(0, 0.0, -10)), (13, steve(0.3, 0.03, 18)), (25, steve(0.6, 0.0, -10)),
                                     (37, steve(1, 0.03, 18)), (49, steve(0.6, 0.0, -6)), (61, steve(0.4, 0.0, -6)),
                                     (73, steve(0.2, 0.04, 14)), (85, steve(0.1, 0.0, -10)), (97, steve(0, 0.0, -10))])

    # Mary: checking her bike (it stands at her right): right hand presses the saddle, she looks down the front wheel.
    saddle = V(0.48 * sc, -0.08, 0.34 + 0.5 + 0.06)

    def mary(k, press, look):
        return merge(relaxed(P, LA, fwd=0.02, out=0.16),
                     {"ik" + RA: (saddle + V(-0.03, 0.02, 0.04 - press), V(0.3, -1, -0.2)), "hand" + RA: ("aim", V(0.3, 0.6, -0.5), 0),
                      "spine": ("rot", rot(x=-6 - 4 * look, y=4, z=-6 - 14 * look)), "neck": ("rot", rot(x=-6 * look, z=-10 * look)),
                      "head": ("rot", rot(x=-20 * look, z=-26 * look))})
    key_clip(arm, P, "idle_bike", [(1, mary(0, 0, 0.3)), (16, mary(0, 0.04, 0.9)), (28, mary(0, 0.0, 1.0)), (40, mary(0, 0.04, 1.0)),
                                   (56, mary(0, 0.0, 0.7)), (76, mary(0, 0.0, 0.1)), (97, mary(0, 0, 0.3))])

    # Knox: a warm wave every few seconds.
    shR = rig.sh["L"]

    def knox(up, sway):
        if up <= 0:
            return merge(base, breathe(0))
        tgt = shR + V(0.30, 0.10, 0.30 * up)  # the hand stays out beside the head, never across the face
        return merge(relaxed(P, LA), {"ik" + RA: (tgt, V(0.8, -0.3, -0.5)), "hand" + RA: ("aim", V(0.35 + sway * 0.6, 0.12, 1.0), 0),
                                      "head": ("rot", rot(x=4, y=-6 * up, z=4 * up)), "spine": ("rot", rot(y=-3 * up))})
    key_clip(arm, P, "idle_wave", [(1, knox(0, 0)), (28, knox(0, 0)), (33, knox(0.5, 0)), (38, knox(1, -0.45)), (46, knox(1, 0.45)), (54, knox(1, -0.45)),
                                   (62, knox(1, 0.45)), (70, knox(0.5, 0)), (82, knox(0, 0)), (97, knox(0, 0))])

    # Shanna: the book hugged against the left of her chest; she glances down at it now and then.
    book_hand = V(-0.06 * sc, 0.19 * sc, lerp(hz, st, 0.55))

    def shanna(look, k):
        return merge(relaxed(P, RA), {"ik" + LA: (book_hand, V(-0.8, -0.2, -0.6)), "hand" + LA: ("aim", V(0.9, 0.25, 0.2), -70),
                                      "head": ("rot", rot(x=-18 * look, z=10 * look)), "spine": ("rot", rot(x=1.2 * k))})
    sh_frames = [(1, shanna(0, 0)), (24, shanna(0, 1)), (40, shanna(1, 0.5)), (64, shanna(1, 0)), (80, shanna(0, 0.6)), (97, shanna(0, 0))]
    key_clip(arm, P, "idle_book", sh_frames)
    HOLD["book"] = ("hand" + LA, P.solve(shanna(0, 0))["hand" + LA])

    # Cameron: clipboard tilted up in the left arm, pen in the right making small ticks.
    clip_hand = V(-0.04 * sc, 0.24 * sc, lerp(hz, st, 0.5))
    pen_at = V(0.0 * sc, 0.30 * sc, lerp(hz, st, 0.62))

    def cameron(tick, look):
        return merge({"ik" + LA: (clip_hand, V(-0.8, -0.2, -0.6)), "hand" + LA: ("aim", V(0.9, 0.3, 0.25), -55),
                      "ik" + RA: (pen_at + V(0.02 * tick, 0.0, 0.015 * tick), V(0.8, -0.3, -0.6)), "hand" + RA: ("aim", V(-0.6, 0.5, -0.3), 0),
                      "head": ("rot", rot(x=-22 * look, z=6 * look)), "neck": ("rot", rot(x=-6 * look))})
    key_clip(arm, P, "idle_clipboard", [(1, cameron(0, 1)), (8, cameron(1, 1)), (14, cameron(0, 1)), (20, cameron(1, 1)), (30, cameron(0, 0.9)),
                                        (48, cameron(0, 0.1)), (66, cameron(0, 0.1)), (78, cameron(1, 1)), (86, cameron(0, 1)), (97, cameron(0, 1))])
    HOLD["clipboard"] = ("hand" + LA, P.solve(cameron(0, 1))["hand" + LA])
    HOLD["pen"] = ("hand" + RA, P.solve(cameron(0, 1))["hand" + RA])

    # Shannon: a tour guide's open-handed gesture toward the view.
    def shannon(g):
        return merge(relaxed(P, LA), {"ik" + RA: (rig.sh["L"] + V(0.2 + 0.12 * g, 0.25 + 0.1 * g, -0.25 + 0.12 * g), V(0.6, -0.4, -0.7)),
                                      "hand" + RA: ("aim", V(0.5, 0.8, 0.1 * g), -60), "head": ("rot", rot(z=-14 * g, x=3 * g)),
                                      "spine": ("rot", rot(z=-5 * g))})
    key_clip(arm, P, "idle_tour", [(1, shannon(0)), (24, shannon(0.1)), (40, shannon(1)), (64, shannon(1)), (82, shannon(0.1)), (97, shannon(0))])

    # Tina: hands clasped in front, nodding as she listens.
    def tina(n):
        return merge({"ik" + RA: (V(0.03, 0.17 * sc, hz + 0.02), V(0.6, -0.3, -0.7)), "ik" + LA: (V(-0.03, 0.17 * sc, hz + 0.02), V(-0.6, -0.3, -0.7)),
                      "hand" + RA: ("aim", V(-0.6, 0.4, -0.6), 0), "hand" + LA: ("aim", V(0.6, 0.4, -0.6), 0),
                      "head": ("rot", rot(x=-7 * n, z=4))})
    key_clip(arm, P, "idle_listen", [(1, tina(0)), (14, tina(1)), (26, tina(0)), (38, tina(1)), (50, tina(0)), (97, tina(0))])

    # Mike: hands on hips, a proud look down Main.
    def mike(k):
        return merge({"ik" + RA: (V(0.2 * sc, 0.04, hz + 0.08), V(1, -0.6, 0)), "ik" + LA: (V(-0.2 * sc, 0.04, hz + 0.08), V(-1, -0.6, 0)),
                      "hand" + RA: ("aim", V(-0.3, 0.2, -1), 0), "hand" + LA: ("aim", V(0.3, 0.2, -1), 0),
                      "head": ("rot", rot(z=12 * k - 6, x=2)), "spine": ("rot", rot(x=1.5 * (1 - abs(k - 0.5) * 2)))})
    key_clip(arm, P, "idle_pizza", [(1, mike(0)), (48, mike(1)), (97, mike(0))])


def lerp(a, b, t):
    return a + (b - a) * t

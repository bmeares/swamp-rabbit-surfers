"""Clip value re-keys on the existing rigs (key times, clip names and lengths unchanged).

Codex's dog `sit` and squirrel `sit` were crouches: the body only dropped, so the dog hovered with bent legs and the
squirrel lay flat. They are re-keyed here as real sits: body pitched up about its bone, feet planted with two-bone
IK, front legs straight (dog) or paws held at the chest (squirrel), head levelled, tail kept clear of the ground.
"""
import bpy, math
from mathutils import Vector, Quaternion, Matrix

V = Vector
X = V((1, 0, 0))


def fcurves(act):
    out = []
    for lay in act.layers:
        for st in lay.strips:
            for cb in st.channelbags:
                out += [(cb, fc) for fc in cb.fcurves]
    return out


def clear_action(act):
    for cb, fc in fcurves(act):
        cb.fcurves.remove(fc)


def upd():
    bpy.context.view_layer.update()


def reset(arm):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
    upd()


def base_matrix(arm, name):
    """armature-space matrix of the bone with an identity basis, parents as currently posed."""
    pb = arm.pose.bones[name]
    b = pb.bone
    if pb.parent:
        return pb.parent.matrix @ (pb.parent.bone.matrix_local.inverted() @ b.matrix_local)
    return b.matrix_local.copy()


def rot_world(arm, name, axis, ang):
    """hinge rotation about an armature-space axis through the bone head."""
    pb = arm.pose.bones[name]
    A3 = base_matrix(arm, name).to_3x3().normalized()
    pb.rotation_quaternion = Quaternion(A3.inverted() @ V(axis), ang) @ pb.rotation_quaternion
    upd()


def move_world(arm, name, d):
    pb = arm.pose.bones[name]
    A3 = base_matrix(arm, name).to_3x3().normalized()
    pb.location = A3.inverted() @ V(d)
    upd()


def aim(arm, name, d):
    """basis rotation so the bone's Y axis points along armature-space direction d (minimal twist)."""
    pb = arm.pose.bones[name]
    A3 = base_matrix(arm, name).to_3x3().normalized()
    loc = (A3.inverted() @ V(d)).normalized()
    pb.rotation_quaternion = V((0, 1, 0)).rotation_difference(loc)
    upd()


def head(arm, name):
    return arm.pose.bones[name].head.copy()


def blen(arm, name):
    return arm.pose.bones[name].bone.length


def two_bone(H, T, l1, l2, bend):
    """knee position for a chain H -> K -> T in the plane containing `bend` (knee pushed towards bend)."""
    d = T - H
    L = min(d.length, l1 + l2 - 1e-4)
    dn = d.normalized()
    a = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    h = math.sqrt(max(0.0, l1 * l1 - a * a))
    b = V(bend) - dn * dn.dot(V(bend))
    b.normalize()
    return H + dn * a + b * h, H + dn * L


def leg_ik(arm, upper, lower, target, bend):
    H = head(arm, upper)
    K, T = two_bone(H, target, blen(arm, upper), blen(arm, lower), bend)
    aim(arm, upper, K - H)
    aim(arm, lower, T - head(arm, lower))


def key_all(arm, f):
    for pb in arm.pose.bones:
        for dp in ("location", "rotation_quaternion", "scale"):
            pb.keyframe_insert(dp, frame=f)


def rekey(arm, act_name, frames, pose):
    act = bpy.data.actions[act_name]
    f0, f1 = act.frame_range
    arm.animation_data_create()
    arm.animation_data.action = act
    if hasattr(arm.animation_data, "action_slot") and act.slots:
        arm.animation_data.action_slot = act.slots[0]
    clear_action(act)
    for i in range(frames):
        u = i / (frames - 1)
        f = f0 + (f1 - f0) * u
        reset(arm)
        pose(arm, u)
        key_all(arm, f)
    reset(arm)
    assert tuple(act.frame_range) == (f0, f1), (act.frame_range, f0, f1)


def dog_sit(arm, u):
    br = 0.012 * math.sin(2 * math.pi * u)
    th = 0.74 + br
    move_world(arm, "body", (0, -0.03, -0.14))
    rot_world(arm, "body", X, th)
    rot_world(arm, "head", X, -0.62 - br)
    for s in ("L", "R"):
        sx = 1 if s == "L" else -1
        sh = head(arm, "front_%s" % s)
        leg_ik(arm, "front_%s" % s, "front_%s_lower" % s, V((0.105 * sx, sh.y + 0.035, 0.055)), (0, -1, 0))
        aim(arm, "front_%s_paw" % s, (0, 1, 0))
        hp = head(arm, "rear_%s" % s)
        leg_ik(arm, "rear_%s" % s, "rear_%s_lower" % s, V((0.118 * sx, hp.y - 0.045, 0.055)), (0.15 * sx, 1, 0))
        aim(arm, "rear_%s_paw" % s, (0.08 * sx, 1, 0))
    # tail lies along the ground behind, tip curling to the side with a slow wag
    wag = 0.25 * math.sin(2 * math.pi * u)
    aim(arm, "tail0", (0.05, -0.55, -1.0))
    aim(arm, "tail1", (0.3 + wag, -1.0, -0.12))
    aim(arm, "tail2", (0.8 + wag, -0.7, 0.05))


def squirrel_sit(arm, u):
    nib = 0.08 * max(0.0, math.sin(2 * math.pi * u * 2))
    th = 1.0
    move_world(arm, "body", (0, -0.01, 0.012))
    rot_world(arm, "body", X, th)
    rot_world(arm, "head", X, -0.95 + nib)
    for s in ("L", "R"):
        sx = 1 if s == "L" else -1
        hp = head(arm, "rear_%s" % s)
        leg_ik(arm, "rear_%s" % s, "rear_%s_lower" % s, V((0.05 * sx, hp.y - 0.028, 0.017)), (0.2 * sx, 1, 0.1))
        aim(arm, "rear_%s_paw" % s, (0.1 * sx, 1, 0))
        # front paws held together at the chest
        aim(arm, "front_%s" % s, (-0.15 * sx, 0.55, -0.83))
        aim(arm, "front_%s_lower" % s, (-0.35 * sx, 0.8, 0.45 + nib))
        aim(arm, "front_%s_paw" % s, (-0.2 * sx, 0.6, 0.75))
    # tail up the back, curling over at the top
    aim(arm, "tail0", (0, -0.6, 0.8))
    aim(arm, "tail1", (0, -0.15, 1.0))
    aim(arm, "tail2", (0, 0.45, 0.9))
    aim(arm, "tail3", (0, 0.95, -0.25 + 0.2 * math.sin(2 * math.pi * u)))


REKEY = {"dog": [("sit", 5, dog_sit)], "grey_squirrel": [("sit", 5, squirrel_sit)]}


def apply(arm, base):
    if base not in REKEY:
        return
    pp = arm.data.pose_position
    arm.data.pose_position = "POSE"
    bpy.context.view_layer.objects.active = arm
    for act, n, fn in REKEY[base]:
        rekey(arm, act, n, fn)
    arm.animation_data.action = None
    arm.data.pose_position = pp
    upd()

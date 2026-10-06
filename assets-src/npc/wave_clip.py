"""b35 friendly wave clip: the right arm stays attached at the shoulder.

The old Codex `wave` (npc_animation.py / build_npc.py) lifted the upper arm ~120 degrees above the shoulder line,
so the stylised sleeve/arm tube (its dome sits 5.5 cm down the bone, under the torso's shoulder) swung clear of the
torso and read as a detached arm. This clip keeps the upper arm out to the side and a little forward, just below
the shoulder line (rotating only about the shoulder joint: bone heads never move), the elbow bent so the forearm
stands up beside the head, and the hand waves side to side from the elbow with a lagging wrist. The body is the
idle pose with a slight lean and head tilt toward the waving hand.

    blender -b -P assets-src/npc/wave_clip.py -- [target ...]   (no targets = every NPC library + LOD1, the
                                                                  rider outfits and the player wardrobe)

Opens assets-src/{npc,rider}/<target>.blend (the stylised builder's saved output), (re)bakes the `wave` action and
re-exports the glb with the builder's export settings. build_npc_stylised.py calls bake_wave() too, so a full
rebuild keeps this clip.
"""
import bpy, math, os, sys
from mathutils import Vector, Quaternion

HERE = os.path.dirname(os.path.abspath(__file__))
FRAMES = 48  # 2 s at 24 fps, like the other social clips
SWINGS = 3   # side-to-side hand swings per loop (1.5 Hz): friendly, not frantic


def _solve(a, b, l1, l2, bend):
    d = b - a
    length = min(max(d.length, 1e-3), l1 + l2 - 1e-4)
    direction = d.normalized()
    along = (l1 * l1 - l2 * l2 + length * length) / (2 * length)
    perp = (bend - direction * bend.dot(direction)).normalized()
    return a + direction * along + perp * math.sqrt(max(0.0, l1 * l1 - along * along))


def _aim(pb, head, tail):
    """rotate pose bone pb so it runs head->tail, keeping its pose head (no translation)."""
    rest = pb.bone
    delta = (rest.tail_local - rest.head_local).rotation_difference(tail - head)
    from mathutils import Matrix
    pb.matrix = Matrix.Translation(head) @ (delta @ rest.matrix_local.to_quaternion()).to_matrix().to_4x4()
    bpy.context.view_layer.update()


def _turn(pb, axis, angle):
    """rotate pose bone pb (and so its children) about its own head by a world-space axis/angle."""
    from mathutils import Matrix
    h = pb.head.copy()
    pb.matrix = Matrix.Translation(h) @ Quaternion(axis, angle).to_matrix().to_4x4() @ Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()


def _ensure_slot(arm, action):
    arm.animation_data.action = action
    if hasattr(action, "slots"):
        if not action.slots:
            action.slots.new(id_type="OBJECT", name=arm.name)
        arm.animation_data.action_slot = action.slots[0]


def bake_wave(arm, side="R", rig=None):
    """(Re)write the `wave` action on armature `arm` from its `idle` action. Works on the NPC rig and rider_rig.

    rig: the builder's Rig (torso profile + limb radius). Stylised shoulders on slim/female/child builds are
    narrower than the rig's shoulder joint (up to 7 cm), so a raised arm pivoting there swings clear of the torso.
    With rig given, the arm root slides in under the torso's shoulder (joint x -> torso half width - 0.4 arm radius)
    while the arm is up, so the sleeve dome stays inside the shoulder mass."""
    scn = bpy.context.scene
    arm.animation_data_create()
    idle = bpy.data.actions.get("idle")
    if idle is None:
        return False
    wave = bpy.data.actions.get("wave")
    if wave is None:
        wave = bpy.data.actions.new("wave")
        wave.use_fake_user = True
    else:  # clear in place: NLA strips / slots that point at it stay valid
        if hasattr(wave, "layers") and wave.layers:
            for layer in wave.layers:
                for strip in layer.strips:
                    for bag in strip.channelbags:
                        for fc in list(bag.fcurves):
                            bag.fcurves.remove(fc)
        else:
            for fc in list(wave.fcurves):
                wave.fcurves.remove(fc)
    prev = arm.animation_data.action
    prev_slot = getattr(arm.animation_data, "action_slot", None)
    data = arm.data.bones
    sign = -1.0 if side == "R" else 1.0
    upper_n, fore_n, hand_n = "upper_arm." + side, "forearm." + side, "hand." + side
    l1, l2 = data[upper_n].length, data[fore_n].length
    hand_len = data[hand_n].length
    i0, i1 = idle.frame_range
    idle_len = max(1.0, i1 - i0)
    inward = 0.0
    if rig is not None:
        j = rig.b[upper_n][0]
        hw = rig.torso_ring((j.z - rig.H) / (rig.N - rig.H))[2]
        inward = max(0.0, abs(j.x) - (hw - 0.4 * rig.limb_radius(side, True, 0.0)))
    use_nla = arm.animation_data.use_nla
    arm.animation_data.use_nla = False
    poses = []
    for frame in range(1, FRAMES + 2):
        t = (frame - 1) / FRAMES * math.tau
        # idle pose at the matching phase (idle loops are 40-72 frames: sample by phase so the loop closes)
        _ensure_slot(arm, idle)
        scn.frame_set(int(round(i0 + (frame - 1) / FRAMES * idle_len)))
        mats = {b.name: b.matrix.copy() for b in arm.pose.bones}
        arm.animation_data.action = None  # no action / NLA evaluates while the pose is built (it would feed back)
        for b in arm.pose.bones:
            b.matrix = mats[b.name]
        bpy.context.view_layer.update()
        pb = arm.pose.bones
        # a slight lean and head tilt toward the waving hand: rotations about the bone heads only
        _turn(pb["spine"], Vector((0, 1, 0)), sign * 0.03 * (1.0 + 0.15 * math.sin(t)))
        _turn(pb["head"], Vector((0, 1, 0)), sign * 0.10)
        shoulder = pb[upper_n].head.copy()
        shoulder.x += sign * -inward  # toward the body centre (never outward)
        shoulder.z += inward * 0.25
        # elbow: out to the side, a little forward and just below the shoulder line (~78 deg from hanging)
        breathe = 0.02 * math.sin(t)
        up_dir = Vector((sign * 0.92, 0.30, -0.21 + breathe)).normalized()
        elbow = shoulder + up_dir * l1
        # forearm stands up beside the head and swings side to side from the elbow
        sw = math.sin(SWINGS * t)
        fore_dir = Vector((sign * (0.10 + 0.34 * sw), 0.10, 0.95)).normalized()
        wrist = elbow + fore_dir * l2
        _aim(pb[upper_n], shoulder, elbow)
        _aim(pb[fore_n], pb[fore_n].head.copy(), wrist)
        # open palm facing forward, the wrist lagging the swing a little
        lag = math.sin(SWINGS * t - 0.9)
        hand_dir = Vector((sign * (0.12 + 0.30 * lag), 0.06, 0.95)).normalized()
        wpos = pb[hand_n].head.copy()
        _aim(pb[hand_n], wpos, wpos + hand_dir * hand_len)
        poses.append({b.name: (b.location.copy(), b.rotation_quaternion.copy()) for b in arm.pose.bones})
    # key the stored poses (no frame_set in between, so nothing re-evaluates); keep quaternions sign-continuous
    _ensure_slot(arm, wave)
    last = {}
    for frame, pose in enumerate(poses, start=1):
        for b in arm.pose.bones:
            loc, rot = pose[b.name]
            if b.name in last and last[b.name].dot(rot) < 0:
                rot = -rot
            last[b.name] = rot
            b.location = loc
            b.rotation_quaternion = rot
            b.keyframe_insert("location", frame=frame, group=b.name)
            b.keyframe_insert("rotation_quaternion", frame=frame, group=b.name)
    arm.animation_data.use_nla = use_nla
    if prev is not None:
        arm.animation_data.action = prev
        if prev_slot is not None and hasattr(arm.animation_data, "action_slot"):
            try:
                arm.animation_data.action_slot = prev_slot
            except Exception:
                pass
    return True


def _targets():
    from build_npc_stylised import LIB_TARGETS, RIDERS
    npc = LIB_TARGETS + [t + "_lod1" for t in LIB_TARGETS]
    rid = ["rider_" + o for o in RIDERS] + ["rider_%s_lod1" % o for o in RIDERS]
    rid += ["rider_wardrobe_%s%s" % (b, l) for b in ("male", "female") for l in ("", "_lod1")]
    return npc + rid


def rig_args(t):
    """(kind, body, sex) exactly as build_npc_stylised.build_target / build_wardrobe construct the Rig."""
    base = t[:-5] if t.endswith("_lod1") else t
    if base.startswith("rider_wardrobe_"):
        return "adult", "average", base[len("rider_wardrobe_"):]
    if base.startswith("rider_"):
        return "adult", "average", "male"
    if base in ("child", "elder"):
        return base, "average", "female" if base == "child" else "male"
    if "_" not in base:
        return "adult", base, "male"
    body, sex = base.split("_")
    return "adult", body, sex


def main():
    sys.path.insert(0, HERE)
    import build_npc_stylised as B
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    targets = [a for a in argv if not a.startswith("--")] or _targets()
    for t in targets:
        is_rider = t.startswith("rider_")
        src = os.path.join(B.SRC_RIDER if is_rider else B.SRC_NPC, t + ".blend")
        glb = os.path.join(B.RIDER_DIR if is_rider else B.NPC_DIR, t + ".glb")
        bpy.ops.wm.open_mainfile(filepath=src)
        bpy.context.preferences.filepaths.save_version = 0
        arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        arm.data.pose_position = "POSE"
        if not bake_wave(arm, rig=B.Rig(arm, *rig_args(t))):
            print("SKIP (no idle)", t)
            continue
        masks = not is_rider or t.startswith("rider_wardrobe_")
        B.export(glb, masks)
        B.strip_embedded_images(glb)
        bpy.ops.wm.save_as_mainfile(filepath=src, compress=True)
        print("WAVE", t)


if __name__ == "__main__":
    main()

extends RefCounted
## The Liberty Bridge in numbers, once, for everything that stands on it, looks at it or flies from it.
## One arc of 66.5 m that climbs from the lodge plaza to the west lawn, after the City's survey and Bennett's photos.
## assets-src/landmarks/liberty_2026.py builds the model from the same numbers (tools/check_liberty.gd compares them).
##
## Frame: Falls Park's own (landmarks.json, heading 188): +x west, +y up, +z upriver to the falls, origin (0, FALLS_Y, 95.6).
## A place on the bridge is (a, s, y): the angle `a` along the deck from EAST to WEST, `s` metres out from the centre line
## (+ is the mast side, away from the falls; - is the falls side) and `y` metres over the walking surface.
const FALLS_Y := -3.078578          # world height of the frame: fixed, so model and paths never drift with the ground data
const CENTER := Vector2(5.8563, 59.7771)
const RADIUS := 66.5
const EAST := -0.841249             # -48.2 degrees
const WEST := 0.808087              # +46.3 degrees
const WALK := 1.80                  # centre line to curb
const RAIL_S := 2.06                # centre line to handrail
const RAIL_Y := 1.14                # handrail top over the deck
const THICK := 0.30                 # deck and edge beam
const MAST_A := [-0.402298, 0.369137]   # east, west
const MAST_FOOT_S := 7.85
const MAST_TIP_S := 15.7
const MAST_TIP_Y := 24.37           # in the frame, not over the deck
const LEAN := 0.25                  # metres out per metre up: 14 degrees. MAST_FOOT_S is the axis at y -7.03; the pads stop it higher up
const PAD_Y := [-5.95, -1.15]       # top of the round concrete pads, in the frame: east, west
const LEN := (WEST - EAST) * RADIUS # 109.7 m along the centre line

static func deck_y(a: float) -> float:   # the walking surface in the frame: 3.8 m at the plaza, 7.7 m at the west lawn
	var d := -rad_to_deg(a) - 8.0
	return (-8.66484393e-05 * d - 4.33944634e-02) * d + 5.64952

static func at(a: float, s := 0.0, y := 0.0) -> Vector3:
	return Vector3(CENTER.x + (RADIUS + s) * sin(a), deck_y(a) + y, CENTER.y - (RADIUS + s) * cos(a))

static func out(a: float) -> Vector3:    # level, away from the falls
	return Vector3(sin(a), 0.0, -cos(a))

static func west(a: float) -> Vector3:   # level, along the deck to the west end
	return Vector3(cos(a), 0.0, sin(a))

static func where(p: Vector3) -> Vector2:   # a place in the frame -> (a, s); on the deck when EAST <= a <= WEST and |s| <= WALK
	var q := Vector2(p.x - CENTER.x, CENTER.y - p.z)
	return Vector2(atan2(q.x, q.y), q.length() - RADIUS)

static func mast(i: int, y: float) -> Vector3:   # the middle of mast 0 (east) or 1 (west) at the height y in the frame, PAD_Y[i] to MAST_TIP_Y
	return at(MAST_A[i], MAST_TIP_S - (MAST_TIP_Y - y) * LEAN) * Vector3(1, 0, 1) + Vector3.UP * y

## What riders ride on and bump into, to add to the landmark's node: a closed row of boxes whose tops are the walking surface
## (solid, so nothing flies up through the deck) and a rail along both edges. The rails end a hand before the deck does, where the drawn ones end.
static func guards() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "liberty_bridge_guards"
	var n := 100
	for side: float in [0.0, -1.0, 1.0]:
		var size := Vector3(0.05, 0.34, 3.9) if side == 0.0 else Vector3(0.02, 1.3, 0.12)   # x is added to the length
		var span := Vector2(EAST, WEST) if side == 0.0 else Vector2(EAST + 0.2 / RADIUS, WEST - 0.2 / RADIUS)
		for i in n:
			var p := at(lerpf(span.x, span.y, float(i) / n), side * 1.97)
			var q := at(lerpf(span.x, span.y, float(i + 1) / n), side * 1.97)
			var x := (q - p).normalized()
			var z := x.cross(Vector3.UP).normalized()
			var up := z.cross(x)
			var part := CollisionShape3D.new()
			part.shape = BoxShape3D.new()
			part.shape.size = Vector3(p.distance_to(q), 0, 0) + size
			part.transform = Transform3D(Basis(x, up, z), (p + q) * 0.5 + up * size.y * (-0.5 if side == 0.0 else 0.5))
			body.add_child(part)
	return body

static var _paint: ShaderMaterial
static var _wire: ShaderMaterial

## Paint for the model, near or far. The cables are strips without width until their shader opens them, so they throw no shadow.
static func dress(inst: Node3D) -> void:
	if not _paint:
		_paint = ShaderMaterial.new()
		_paint.shader = preload("res://world/liberty.gdshader")
		_wire = ShaderMaterial.new()
		_wire.shader = preload("res://world/liberty_wire.gdshader")
	for m: MeshInstance3D in inst.find_children("liberty_*", "MeshInstance3D", true, false):
		var wires := m.name.begins_with("liberty_wires")
		m.material_override = _wire if wires else _paint
		if wires:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

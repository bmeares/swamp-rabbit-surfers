extends Node3D
## The park time trial. The existing server checkpoints, timer and economy
## are authoritative. The optional solo run follows the Commons-side spur.
const SIGN := preload("res://world/market/timekeeper.res")
const ARROW := preload("res://world/market/course_arrow.res")
const FONTS := preload("res://ui/ui_fonts.gd")
const UNITS := preload("res://ui/units.gd")
const START := Vector2(-830.7,-469.2)
const SPLIT := Vector2(-981.5,-651.6)
const LAST := Vector2(-1362.,-999.8)
# Only the shared junctions are fixed. Read the intervening surveyed shape
# points in order. This avoids drawing a straight line across the river.
const JUNCTIONS := [Vector2(-843.8,-475.),Vector2(-976.9,-656.8),
	Vector2(-1009.5,-658.6),Vector2(-996.2,-670.2),Vector2(-1152.2,-798.8),
	Vector2(-1287.8,-932.5)]
const BOARDS := ["Time trial","The Commons","Finish"]
const BEST := "unity_trial_best"
var points := PackedVector2Array()
var split := 0
var route := PackedVector2Array()
var _arrows: Array[MultiMeshInstance3D] = []
var _main: Node
var _leg := 0
var _temp := 0.
var line := ""

func _ready():
	name = "UnityTrial"
	_main = get_parent()
	if _main.checkpoints.size()!=3 or not build(_main.wj): return
	for i in 3:
		var spot := flat(_main.checkpoints[i])
		var index: int = [0,split,points.size()-1][i]
		var d := points[maxi(0,index-1)].direction_to(points[mini(index+1,points.size()-1)])
		_post(i,spot,d)

static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

func build(data: Dictionary) -> bool:
	# On a freshly graded map the bridge abutments can snap up to 3.5 m
	# sideways. Match both ends, then keep the actual fitted centerline.
	var course := PackedVector2Array([START,JUNCTIONS[0]])
	var paths: Array = data.get("trail",[])
	for i in JUNCTIONS.size():
		var head: Vector2 = JUNCTIONS[i]
		var last: Vector2 = LAST if i==JUNCTIONS.size()-1 else JUNCTIONS[i+1]
		var found := false
		for path in paths:
			if path.size()<2: continue
			var start := Vector2(path[0][0],path[0][1])
			var end := Vector2(path[-1][0],path[-1][1])
			var rev := end.distance_squared_to(head)<12.25
			if not rev and start.distance_squared_to(head)>=12.25: continue
			var run := PackedVector2Array()
			for j in range(1,path.size()):
				var p: Array = path[-1-j] if rev else path[j]
				var q := Vector2(p[0],p[1])
				run.append(q)
				if q.distance_squared_to(last)<12.25 and (j==path.size()-1 or last==LAST):
					course.append_array(run)
					found = true
					break
			if found: break
		if not found: return false
	for i in range(1,course.size()-1):
		if course[i].distance_squared_to(SPLIT)<12.25:
			points = course
			split = i
			return true
	return false

func _post(i: int, center: Vector2, direction: Vector2):
	var offset: Vector2 = Vector2(-direction.y,direction.x)*[-2.57,2.58,2.54][i]
	var pos := center+offset
	# Clear the end of South Hudson Street and the bike lane.
	if i==0: pos += direction*4.6
	var model := MeshInstance3D.new()
	model.name = ["Start","Commons","Finish"][i]
	model.mesh = SIGN
	model.position = _main.ground(pos,true)
	model.rotation.y = atan2(-direction.x,-direction.y)
	model.visibility_range_end = 100.
	add_child(model)
	var base := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.95,1.84,.34)
	collision.shape = box
	collision.position.y = .92
	base.add_child(collision)
	model.add_child(base)
	for side in [-1.,1.]:
		var text := Label3D.new()
		text.font = FONTS.heading()
		text.font_size = 76
		text.pixel_size = .00137 if i==1 else .00188
		text.text = BOARDS[i]
		text.outline_size = 0
		text.modulate = Color("fff1c8")
		text.position = Vector3(0.,1.515,side*.082)
		text.rotation.y = PI if side<0. else 0.
		text.double_sided = false
		text.visibility_range_end = 26.
		text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(text)

func _prepare_course():
	# Bake a few at a time as the rider approaches South Hudson. No
	# per-frame terrain queries while racing and no cost on other rides.
	for path in [points.slice(0,split+1),points.slice(split)]:
		var course := Curve2D.new()
		for p in path: course.add_point(p)
		var total := course.get_baked_length()
		var count := maxi(1,ceili(total/8.4))
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = ARROW
		batch.instance_count = count
		batch.visible_instance_count = 0
		var marks := MultiMeshInstance3D.new()
		marks.multimesh = batch
		marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marks.visible = _leg==_arrows.size()+1
		add_child(marks)
		_arrows.append(marks)
		for i in count:
			var s := (float(i)+.38)*total/count
			var at: Vector3 = _main.ground(course.sample_baked(s),true)
			var to: Vector3 = _main.ground(course.sample_baked(s+.72),true)
			var facing := Basis.looking_at(at.direction_to(to)).scaled(Vector3.ONE*1.46)
			batch.set_instance_transform(i,Transform3D(facing,at+Vector3.UP*.143))
			batch.visible_instance_count = i+1
			if i%5==4: await get_tree().process_frame

func _set_leg(which: int):
	if _leg==which: return
	_leg = which
	line = ""
	route.clear()
	if _leg>0 and split>0:
		route = points.slice(0,split+1) if _leg==1 else points.slice(split)
	for j in _arrows.size(): _arrows[j].visible = j+1==_leg

func _process(dt: float):
	_temp -= dt
	if _temp>0.: return
	_temp = .16
	if not _main.world_ready or _main.party_session or not _main.me():
		if _leg: _set_leg(0)
		return
	var active: bool = _main._optional_trial()
	if active and split>0 and _arrows.is_empty() and flat(_main.me().global_position).distance_squared_to(START)<90.*90.:
		_prepare_course()
	var t: Dictionary = _main.trial.get(multiplayer.get_unique_id(),{})
	_set_leg(int(t.get("next",0)) if active else 0)
	if not _leg: return
	var seconds := maxi(0,int(_main.clock-t.t0))
	var delta := flat(_main.me().global_position).distance_to(flat(_main.checkpoints[_leg]))
	line = "%d:%02d  ·  %s  ·  %s" % [seconds/60,seconds%60,BOARDS[_leg],UNITS.distance(delta)]

# In a Story, and for two players, the clock starts by itself as somebody rides past the first board. Whoever is only on the
# way downtown has left the course a little further on, and nothing holds them any longer (main.busy).
static func left_behind(main: Node, leg: int, where: Vector3) -> bool:
	var goal: Vector3 = main.checkpoints[leg]
	return leg > 0 and where.distance_to(goal) > main.checkpoints[leg - 1].distance_to(goal) + 90.0

# The clock stops: the ending of all outings has the time and the pay on its card. false: there is no card to be had.
func finish(score: String) -> bool:
	var ex: Node = get_node("/root/Interact").get("explore")
	if ex == null or ex.minigames == null: return false
	ex.minigames.adventure("unity_trial", score.trim_prefix("Time trial  ·  "))
	return true

static func result(account: Dictionary, seconds: float, bucks: int) -> String:
	var previous := float(account.get(BEST,INF))
	var prefix := "Time trial"
	if seconds>0. and seconds<previous:
		if is_finite(previous): prefix = "Personal best!"
		account[BEST] = seconds
	return "%s  ·  %.1f s  ·  +%d Rabbit Bucks" % [prefix,seconds,bucks]

extends Node3D
## Betty and Judd Farr Music Garden. Eight coloured keys run along a path
## into the splash plaza. Play them on foot or by rolling over them.
const CENTER := Vector2(-988.2,-769.)
const ANGLE := 62. * PI / 180.
const ALONG := Vector2(cos(ANGLE),sin(ANGLE))
const SIDE := Vector2(-ALONG.y,ALONG.x)
const BASE := 6.1328125
const STEP := 1.78
const HALF := 1.42
const NOTES := [0,2,4,7,9,12,14,16]
const COLORS := [Color("ba5043"), Color("e8753e"), Color("ecaa31"), Color("93b450"),
	Color("27a47e"), Color("3a9bba"), Color("526eba"), Color("87569b")]
const PLAZA := Vector2(-975.5,-743.9)
const REST := .155
const HOME := "res://world/market/"
const NAME := "Farr Music Garden"

signal struck(key: int)

var main: Node
var keys: MultiMesh
var sample: AudioStream
var _heads := {}
var _ages := PackedFloat32Array()
var _voices: Array[AudioStreamPlayer3D]
var _round := 0
var _played := false
var _awake := false

static func center(index: int) -> float:
	return (index-3.5)*STEP

static func lane(s: float, across := 0.) -> Vector2:
	return CENTER + ALONG*s + SIDE*across

static func point(p: Vector2) -> Vector2:
	var delta := p-CENTER
	return Vector2(ALONG.dot(delta),SIDE.dot(delta))

func _ready():
	name = "MusicGarden"
	position = Vector3(CENTER.x,BASE,CENTER.y)
	rotation.y = -ANGLE
	_ages.resize(NOTES.size())
	_ages.fill(1.)
	keys = MultiMesh.new()
	keys.transform_format = MultiMesh.TRANSFORM_3D
	keys.use_colors = true
	keys.use_custom_data = true
	keys.mesh = load(HOME+"farr_key.res")
	keys.instance_count = NOTES.size()
	for i in NOTES.size():
		keys.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3.RIGHT*center(i)))
		keys.set_instance_color(i,COLORS[i].srgb_to_linear())
		keys.set_instance_custom_data(i,Color(1.,0.,0.,0.))
	var instrument := MultiMeshInstance3D.new()
	instrument.name = "Chimes"
	instrument.multimesh = keys
	instrument.visibility_range_end = 112.
	instrument.visibility_range_end_margin = 8.
	instrument.extra_cull_margin = .45
	add_child(instrument)
	sample = load(HOME+"farr_bell.res")

# A fast wheel can enter and leave a key between ticks. Intersect the
# segment at each key in travel order, including a side entry on foot.
static func key_at(p: Vector2) -> int:
	if absf(p.y)>HALF: return -1
	var index := floori(p.x / STEP + 4.)
	return index if index >= 0 and index < NOTES.size() else -1

static func crossed(a: Vector2,b: Vector2) -> PackedInt32Array:
	var result := PackedInt32Array()
	var dist := a.distance_squared_to(b)
	if dist < .000001 or dist > 25.: return result
	var prev := key_at(a)
	if prev >= 0 and prev == key_at(b): return result
	# Clip the chord to the strip before walking its horizontal extent.
	if minf(a.y,b.y)>HALF or maxf(a.y,b.y)<-HALF: return result
	var start := a.x
	var end := b.x
	if absf(a.y)>HALF: start = lerpf(a.x,b.x,inverse_lerp(a.y,b.y,signf(a.y)*HALF))
	if absf(b.y)>HALF: end = lerpf(a.x,b.x,inverse_lerp(a.y,b.y,signf(b.y)*HALF))
	var first := floori(start/STEP + 4.)
	var last := floori(end/STEP + 4.)
	var order := 1 if last>=first else -1
	for index in range(first,last+order,order):
		if index>=0 and index<NOTES.size() and index!=prev:
			result.append(index)
	return result

func _play(i: int):
	if _ages[i]<REST: return
	_ages[i]=0.
	_awake=true
	if _voices.size()<6:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = "SFX"
		voice.stream = sample
		voice.unit_size = 6.
		voice.volume_db = -6.
		voice.max_distance = 36.
		voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(voice)
		_voices.append(voice)
	var sound := _voices[_round]
	_round = (_round + 1) % 6
	sound.position = Vector3(center(i),1.,-.6)
	sound.pitch_scale = pow(2.,NOTES[i]/12.)
	sound.play()
	struck.emit(i)
	var interact := get_node_or_null("/root/Interact")
	if interact and interact.explore and interact.explore.minigames:
		interact.explore.minigames.play_key(i)
	if not _played:
		_played=true
		var cards := main.get_node_or_null("InfoCards")
		if cards:
			cards.remember("unity_music_garden",NAME,"You can play this path both ways. Walk the colors one at a time, or ride across them to hear the whole scale.","Unity Park · Donovan Playground")

func _track(rider: Node3D):
	if not is_instance_valid(rider): return
	var id := rider.get_instance_id()
	var pos := rider.global_position
	if absf(pos.x-CENTER.x)>12. or absf(pos.z-CENTER.y)>13. or absf(pos.y-BASE)>.64 or rider.get("parked"):
		_heads.erase(id)
		return
	var p := point(Vector2(pos.x,pos.z))
	if _heads.has(id):
		for i in crossed(_heads[id],p): _play(i)
	_heads[id]=p

func _physics_process(dt):
	if not main or main.get("party_session") or not main.get("world_ready"):
		_heads.clear()
		return
	_track(main.me())
	if main.get("coop") and main.coop.active():
		for rider in main.coop.riders(): _track(rider)
	if _awake:
		_awake=false
		for i in NOTES.size():
			if _ages[i]>=1.: continue
			_ages[i]=minf(1.,_ages[i]+dt)
			keys.set_instance_custom_data(i,Color(_ages[i],0.,0.,0.))
			_awake=true

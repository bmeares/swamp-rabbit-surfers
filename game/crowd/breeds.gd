extends RefCounted
# The dogs of the town: six breeds with one skeleton and the same seven clips (assets-src/wildlife/dogs.py). Whoever shows a dog
# asks here: the neighbors (world/wildlife.gd), the street (crowd.gd), the bike valet and the trail missions.
const LOAD_GATE = preload("res://world/load_gate.gd")
const PATH := "res://assets/v2/wildlife/%s.glb"
const KINDS := ["dog", "dog_golden", "dog_boykin", "dog_corgi", "dog_husky", "dog_shiba"]      # crowd_lod.gdshader knows them by number
const DYE := {"dog": Color("c8402f"), "dog_golden": Color("4b9a6a"), "dog_boykin": Color("3f57a6"), "dog_corgi": Color("8a5cb0"),
	"dog_husky": Color("e8a531"), "dog_shiba": Color("2e8f88")}      # the collar, and the leash that goes with it
const SIZE := {"dog": 1.0, "dog_golden": 1.27, "dog_boykin": 1.06, "dog_corgi": .92, "dog_husky": 1.3, "dog_shiba": .98}      # against the hound
const MIDDLE := 40.0         # m: from here on the plain model
const WALK := 1.2            # m/s: what the two clips are made for. At another speed they run slower or faster, so no paw slides.
const TROT := 2.4
const HURRY := 1.75          # m/s: from here on it trots
const STANDS := .12          # m/s
# What a dog does while it waits, and for how many seconds. Then from the second one again.
const WAITS := [["idle", 1.4], ["sit", 15.0], ["lie", 36.0], ["sit", 8.0], ["idle", 6.0], ["eat", 4.0]]
const YARD := ["eat", "sit", "idle", "lie", "eat", "sit"]      # alone in a front yard: something else at every stop
static var _scenes := {}     # path -> PackedScene: the second dog of a breed costs no reading

static func _paths() -> Array:
	var out := []
	for kind: String in KINDS: out.append_array([PATH % kind, PATH % (kind + "_lod1")])
	return out

# All of them are read in the background while the town goes up (crowd.gd), and none of them costs a picture on the way.
static func ask():
	if OS.has_feature("web") or DisplayServer.get_name() == "headless": return
	for path: String in _paths():
		if not _scenes.has(path) and ResourceLoader.exists(path) and not ResourceLoader.has_cached(path): LOAD_GATE.request(path)

static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		if not ResourceLoader.exists(path): return null
		var asked := LOAD_GATE.status(path) in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_IN_PROGRESS]
		_scenes[path] = LOAD_GATE.fetch(path) if asked else load(path)
	return _scenes[path]

# One dog, near and far model. far: m from where on nobody draws it.
static func visual(kind: String, far: float) -> Node3D:
	var dog := Node3D.new()
	dog.name = "Dog"
	var players := []
	for lod: String in ["", "_lod1"]:
		var scene := _scene(PATH % (kind + lod))
		if scene == null: continue
		var body: Node3D = scene.instantiate()
		for m: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
			m.visibility_range_begin = 0.0 if lod == "" else MIDDLE
			m.visibility_range_end = minf(MIDDLE, far) if lod == "" else far
		dog.add_child(body)
		players.append_array(body.find_children("*", "AnimationPlayer", true, false))
	for ap: AnimationPlayer in players:
		for clip in ap.get_animation_list(): ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	dog.set_meta("players", players)
	return dog

# v: its speed over the ground, rest: what it does when it stands still, d: m from whoever looks. Only the model that is seen
# moves. While somebody strokes it (dogs.gd) it has eyes for nothing else.
static func act(dog: Node3D, v: float, rest: String, d := 0.0):
	var players: Array = dog.get_meta("players")
	for i in players.size():
		var ap: AnimationPlayer = players[i]
		var seen := players.size() == 1 or (d < MIDDLE + 12.0 if i == 0 else d > MIDDLE - 12.0)
		if ap.active != seen: ap.active = seen
		if seen: play(ap, 0.0 if dog.has_meta("petted") else v, "happy" if dog.has_meta("petted") else rest)

static func play(ap: AnimationPlayer, v: float, rest: String):
	var clip := rest
	var pace := 1.0
	if v > STANDS:
		clip = "trot" if v > (HURRY - .3 if ap.current_animation == "trot" else HURRY) else "walk"
		pace = clampf(v / (TROT if clip == "trot" else WALK), .5, 2.2)
	if ap.speed_scale != pace: ap.speed_scale = pace
	if ap.current_animation == clip or not ap.has_animation(clip): return
	ap.play(clip, .5 if "lie" in [clip, ap.current_animation] else .28)

# t: s since it stopped.
static func waits(t: float) -> String:
	var round_ := 0.0
	for w in WAITS.slice(1): round_ += w[1]
	if t >= WAITS[0][1]: t = WAITS[0][1] + fmod(t - WAITS[0][1], round_)
	for w in WAITS:
		if t < w[1]: return w[0]
		t -= w[1]
	return WAITS[1][0]

extends RefCounted
# Optional, immutable scene reads while the crew chooses their setup. No node
# is instantiated and no World, save, time, quality or physics state is touched.
const GATE = preload("res://world/load_gate.gd")
const ROUTES = preload("res://party/racing_routes.gd")
const RADIUS := 1700.0  # City's 1.5 km landmark range plus its 200 m hysteresis.
var pending: Array[String] = []
var current := ""
var resources: Array[Resource] = []
var completed: Array[String] = []

static func landmark_paths(landmarks: Array, center: Vector2) -> Array[String]:
	var ordered := landmarks.duplicate()
	ordered.sort_custom(func(a, b): return Vector2(a.x, a.z).distance_squared_to(center) < Vector2(b.x, b.z).distance_squared_to(center))
	var paths: Array[String] = []
	for landmark: Dictionary in ordered:
		if bool(landmark.get("hidden", false)) or Vector2(landmark.x, landmark.z).distance_to(center) > RADIUS: continue
		# Match World._model's authored v3 / v2 / original asset precedence.
		var path := "res://assets/v2/landmarks/%s.glb" % landmark.id
		if landmark.id == "falls_park" and ResourceLoader.exists("res://assets/v3/falls_core.glb"):
			path = "res://assets/v3/falls_core.glb"
		elif not ResourceLoader.exists(path):
			path = str(landmark.get("model", ""))
		if path != "" and ResourceLoader.exists(path) and path not in paths: paths.append(path)
	return paths

func begin(center := Vector2.INF):
	# Unity starts both scheduled formats; these same central Greenville assets
	# are reusable if the player chooses a different practice event or Story.
	var landmarks: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	if landmarks is Array: pending = landmark_paths(landmarks, ROUTES.start_xz("unity") if center == Vector2.INF else center)

func poll(allow_requests: bool, retain: bool):
	if not allow_requests: pending.clear()
	if current != "":
		var status := GATE.status(current)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var resource := GATE.fetch(current)
			if resource and retain: resources.append(resource)
			completed.append(current)
			current = ""
		elif status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			# The normal startup may already have consumed the same load.
			current = ""
	if not retain: resources.clear()
	# Only one optional read at once, under the shared engine-worker cap. A
	# quick Start press never queues assets in front of required startup work.
	if allow_requests and current == "" and not pending.is_empty() and GATE.room():
		var path: String = pending.pop_front()
		if ResourceLoader.has_cached(path):
			var resource := ResourceLoader.load(path)
			if resource: resources.append(resource)
			completed.append(path)
		elif GATE.request(path) == OK:
			current = path

func idle() -> bool:
	return current == "" and pending.is_empty()

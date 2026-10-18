extends Node3D
# A temporary fixed-heading view of the humans on this screen. Exploration
# preferences and every borrowed camera remain owned by their original systems.
const FOV := 52.0
const EDGE := 0.80 # reserve screen edges for tags, scoreboard and control hints
var party: Node
var camera: Camera3D
var _previous: WeakRef
var _coop: WeakRef
var _key := ""
var fallback_reason := ""
var _retry_at := 0
var _pitch := 65.0
var _pitch_until := 0

func _init():
 process_priority = 110
 process_physics_priority = 110

func start(owner: Node):
 party = owner

func enabled() -> bool:
 return is_instance_valid(camera)

func _exit_tree():
 stop()

func sync():
 if not is_instance_valid(party) or party.state.is_empty() or not party.main:
  stop()
  return
 var coop: Node = party.main.get("coop")
 if coop and coop.active(): _coop = weakref(coop)
 elif _coop:
  var old = _coop.get_ref()
  if is_instance_valid(old): old.set_party_view(-1)
  _coop = null
 var own_first_person: bool=preload("res://player/feel_prefs.gd").first_person() and party.main.local_riders().size()==1
 var want: bool = not own_first_person and human_riders().size() > 1 and not frame_points().is_empty() and party.camera_view() == "shared"
 if want and Time.get_ticks_msec() < _retry_at: return
 if _coop: _coop.get_ref().set_party_view(1 if want else 0)
 if not want:
  _retry_at = 0
  fallback_reason = ""
  _release_camera()
  return
 var next_key: String = "%s:%s" % [party.state.kind, party.state.round]
 if not enabled():
  var previous: Camera3D = party.main.get_viewport().get_camera_3d()
  _previous = weakref(previous) if previous else null
  camera = Camera3D.new()
  camera.name = "PartyArenaOverview"
  camera.fov = FOV
  camera.keep_aspect = Camera3D.KEEP_HEIGHT
  camera.far = 3000.0
  camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
  add_child(camera)
  camera.make_current()
 if _key != next_key:
  _key = next_key
  _pitch = 65.0 if party.state.kind == "bumper" else 45.0
  _pitch_until = 0
  frame()

func _physics_process(dt: float):
 if not is_instance_valid(party): return
 sync()
 if enabled() and not get_tree().paused: frame(dt)

# Each device frames its own humans. CPUs and remote opponents can roam without
# shrinking the local riders, and one human keeps their normal close follow view.
func human_riders() -> Array:
 var humans: Array = []
 if not is_instance_valid(party) or not party.main: return humans
 for rider in party.main.local_riders():
  if not is_instance_valid(rider) or rider.get_meta("party_bot", false): continue
  var id: String = party._id(rider)
  if party.state.roster.has(id): humans.append(rider)
 return humans

# Fit rider silhouettes, never the whole lawn, course, flags or CPU positions.
# Eliminated riders below the rooftop are spectators rather than fit targets.
func frame_points() -> Array:
 var points: Array = []
 for rider in human_riders():
  var row: Dictionary = party.state.roster[party._id(rider)]
  if bool(row.get("eliminated", false)) or not rider.global_position.is_finite(): continue
  points.append(rider.global_position)
  points.append(rider.global_position + Vector3.UP * 2.5)
 return points

# Exact perspective fit in camera coordinates, including depth, for any aspect.
static func fit_transform(points: Array, aspect: float, pitch := deg_to_rad(65.0)) -> Transform3D:
 var low := Vector3.INF
 var high := -Vector3.INF
 for p: Vector3 in points:
  low = low.min(p)
  high = high.max(p)
 if points.is_empty(): return Transform3D.IDENTITY
 var target := (low + high) * 0.5
 var back := Vector3(0, sin(pitch), cos(pitch))
 var basis := Basis.looking_at(-back, Vector3.UP)
 var vertical := tan(deg_to_rad(FOV * 0.5)) * EDGE
 var horizontal := vertical * maxf(0.1, aspect)
 var distance := 8.0
 for p: Vector3 in points:
  var local: Vector3 = basis.inverse() * (p - target)
  distance = maxf(distance, local.z + maxf(absf(local.x) / horizontal, absf(local.y) / vertical))
 return Transform3D(basis, target + back * (distance + 1.0))

func frame(_dt := 0.0):
 if not enabled(): return
 var points := frame_points()
 if points.is_empty(): return
 var size: Vector2 = party.main.get_viewport().get_visible_rect().size
 var aspect: float = size.x / maxf(1.0, size.y)
 # Increase elevation if scenery blocks a participant, never spin the heading or
 # shorten the arm (which would crop other riders). A near-vertical final view
 # clears surrounding buildings and trees while preserving the same controls.
 var base_pitch := 65.0 if party.state.kind == "bumper" else 45.0
 var desired := fit_transform(points, aspect, deg_to_rad(base_pitch))
 var center := Vector3.ZERO
 for p: Vector3 in points: center += p
 center /= maxf(1.0, points.size())
 var pixels := size.y * 2.5 / (2.0 * tan(deg_to_rad(FOV * 0.5)) * maxf(1.0, desired.origin.distance_to(center)))
 # Below roughly 30 pixels at an 800px window, use each human's follow view.
 # Retry needs a little more space on screen to avoid rapid view switching.
 if pixels < size.y * (36.0 if fallback_reason != "" else 30.0) / 800.0:
  _fallback("Players spread out")
  return
 var riders: Dictionary = party._riders()
 var exclude: Array[RID] = []
 for rider in riders.values():
  if rider is CollisionObject3D: exclude.append(rider.get_rid())
 var targets: Array = []
 for rider in human_riders():
  if not bool(party.state.roster[party._id(rider)].get("eliminated", false)) and rider.global_position.is_finite():
   targets.append(rider.global_position + Vector3.UP * 1.4)
 var blocked := false
 for pitch in ([65.0, 78.0, 86.0] if base_pitch == 65.0 else [45.0, 65.0, 78.0, 86.0]):
  if pitch < _pitch and Time.get_ticks_msec() < _pitch_until: continue
  desired = fit_transform(points, aspect, deg_to_rad(pitch))
  blocked = false
  for target: Vector3 in targets:
   var query := PhysicsRayQueryParameters3D.create(desired.origin, target, 1, exclude)
   if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
    blocked = true
    break
  if not blocked:
   if pitch != _pitch:
    _pitch = pitch
    _pitch_until = Time.get_ticks_msec() + 1200
   break
 if blocked:
  _fallback("Scenery blocks the arena")
  return
 fallback_reason = ""
 if _dt > 0.0:
  var previous := camera.global_transform
  var blend := 1.0 - exp(-4.0 * _dt)
  var calm := Transform3D(previous.basis.slerp(desired.basis, blend).orthonormalized(), previous.origin.lerp(desired.origin, blend))
  # Ease the center and inward zoom; fit every point again at the eased pose.
  # Outward correction is immediate, so smoothing never crops a moving rider.
  var vertical := tan(deg_to_rad(FOV * 0.5)) * EDGE
  var horizontal := vertical * aspect
  var outward := 0.0
  for p: Vector3 in points:
   var local: Vector3 = calm.affine_inverse() * p
   outward = maxf(outward, local.z + maxf(absf(local.x) / horizontal, absf(local.y) / vertical) + 1.0)
  calm.origin += calm.basis.z * outward
  var clear := true
  for target: Vector3 in targets:
   var query := PhysicsRayQueryParameters3D.create(calm.origin, target, 1, exclude)
   if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
    clear = false
    break
  if clear: desired = calm
 camera.global_transform = desired

func _fallback(reason: String):
 fallback_reason = reason + (" · split views" if _coop else " · rider view")
 _retry_at = Time.get_ticks_msec() + 1800
 _release_camera()
 if _coop and is_instance_valid(_coop.get_ref()): _coop.get_ref().set_party_view(0)

func walk_direction(input: Vector2) -> Vector3:
 # Heading is always world north, even when elevation changes for occlusion.
 return Vector3(input.x, 0.0, input.y).limit_length(1.0)

func _release_camera():
 if enabled():
  camera.clear_current(false)
  remove_child(camera)
  camera.queue_free()
 camera = null
 if _previous:
  var previous = _previous.get_ref()
  if is_instance_valid(previous): previous.make_current()
 _previous = null
 _key = ""

func stop():
 _retry_at = 0
 fallback_reason = ""
 _release_camera()
 if _coop:
  var coop = _coop.get_ref()
  if is_instance_valid(coop): coop.set_party_view(-1)
 _coop = null

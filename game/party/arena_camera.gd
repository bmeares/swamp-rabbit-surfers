extends Node3D
# A temporary fixed-heading view of the humans on this screen. Exploration
# preferences and every borrowed camera remain owned by their original systems.
const FOV := 52.0
const EDGE := 0.80 # reserve screen edges for tags, scoreboard and control hints
const KINDS := preload("res://party/game_kinds.gd")
var party: Node
var camera: Camera3D
var _previous: WeakRef
var _coop: WeakRef
var _key := ""
var fallback_reason := ""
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
 _sync(_view_data())

func _sync(view: Dictionary):
 if not is_instance_valid(party) or party.state.is_empty() or not party.main:
  stop()
  return
 var coop: Node = party.main.get("coop")
 if coop and coop.active(): _coop = weakref(coop)
 elif _coop:
  var old = _coop.get_ref()
  if is_instance_valid(old): old.set_party_view(-1)
  _coop = null
 var want: bool = view.humans.size() > 1 and party.camera_view() == "shared"
 if _coop: _coop.get_ref().set_party_view(1 if want else 0)
 if not want:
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
  _pitch = float(KINDS.of(str(party.state.kind)).camera_pitch)
  _pitch_until = 0
  _frame(0.0,view)

func _physics_process(dt: float):
 if not is_instance_valid(party): return
 var view:=_view_data()
 _sync(view)
 if enabled() and not get_tree().paused: _frame(dt,view)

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

# One call-local snapshot per frame: the local humans, the points to fit and the sight-line
# targets. A module with rider_ghost() has riders that are "finished but still playing" (the
# Cup's victory lap): they leave the fit while others race, and once every local rider has
# finished the view follows the first finisher's own camera.
func _view_data() -> Dictionary:
 var view: Dictionary={"local_count":0,"humans":[],"points":[],"targets":[],"race_finished":false,"post_race_rider":null}
 if not is_instance_valid(party) or not party.main or party.state.is_empty(): return view
 var locals: Array=party.main.local_riders()
 view.local_count=locals.size()
 var entries: Array=[]
 var module: RefCounted=party._game_module()
 var finishers: bool=module!=null and module.has_method("rider_ghost")
 for rider in locals:
  if not is_instance_valid(rider) or rider.get_meta("party_bot",false): continue
  var id: String=party._id(rider)
  if not party.state.roster.has(id): continue
  var row: Dictionary=party.state.roster[id]
  view.humans.append(rider)
  entries.append({"position":rider.global_position,"eliminated":bool(row.get("eliminated",false)),"finished":finishers and module.rider_ghost(id,row),"finish":float(row.get("finish",-1)),"rider":rider})
 var live: bool=finishers and entries.any(func(entry):return not entry.finished and not entry.eliminated)
 if finishers and not entries.is_empty() and not live and entries.any(func(entry):return entry.finished):
  view.race_finished=true
  var first: Dictionary=entries[0]
  for entry: Dictionary in entries:
   if entry.finished and (not first.finished or entry.finish<first.finish):first=entry
  view.post_race_rider=first.rider
 for entry: Dictionary in entries:
  if entry.eliminated or not entry.position.is_finite() or (live and entry.finished): continue
  var at: Vector3=entry.position
  view.points.append(at);view.points.append(at+Vector3.UP*2.5)
  view.targets.append(at+Vector3.UP*1.4)
 return view

# Fit rider silhouettes, never the whole lawn, course, flags or CPU positions.
func frame_points() -> Array:
 return _view_data().points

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
 var inverse:=basis.inverse()
 for p: Vector3 in points:
  var local: Vector3 = inverse * (p - target)
  distance = maxf(distance, local.z + maxf(absf(local.x) / horizontal, absf(local.y) / vertical))
 return Transform3D(basis, target + back * (distance + 1.0))

func frame(_dt := 0.0):
 if not enabled(): return
 _frame(_dt,_view_data())

func _frame(_dt: float,view: Dictionary):
 if not enabled(): return
 if view.get("race_finished",false) and is_instance_valid(view.get("post_race_rider")):
  var rider: Node3D=view.post_race_rider
  var target: Transform3D=rider.cam_xf
  if target.is_finite():
   camera.global_transform=camera.global_transform.interpolate_with(target,1-exp(-_dt*2.4) if _dt>0 else 1.0)
   camera.fov=lerpf(camera.fov,float(rider.cam_fov),1-exp(-_dt*2.4) if _dt>0 else 1.0)
   return
 camera.fov=FOV
 var points: Array=view.points
 if points.is_empty(): return
 var size: Vector2 = party.main.get_viewport().get_visible_rect().size
 var aspect: float = size.x / maxf(1.0, size.y)
 var module: RefCounted=party._game_module()
 if module and module.has_method("arena_transform"): # the game frames its own Shared view (Duck Derby looks downstream along the river)
  var own: Transform3D=module.arena_transform(points,aspect)
  if own.origin.is_finite(): camera.global_transform=own if _dt<=0 else Transform3D(camera.global_transform.basis.slerp(own.basis,1.0-exp(-3.0*_dt)).orthonormalized(),camera.global_transform.origin.lerp(own.origin,1.0-exp(-3.5*_dt)))
  return
 # Increase elevation if scenery blocks a participant, never spin the heading or
 # shorten the arm (which would crop other riders). A near-vertical final view
 # clears surrounding buildings and trees while preserving the same controls.
 var base_pitch: float = KINDS.of(str(party.state.kind)).camera_pitch
 var base_fit := fit_transform(points, aspect, deg_to_rad(base_pitch))
 var desired := base_fit
 var center := Vector3.ZERO
 for p: Vector3 in points: center += p
 center /= maxf(1.0, points.size())
 # An explicit one-view choice is stable even when riders spread out.
 # Zoom out to contain everyone; never silently switch the display mode.
 var riders: Dictionary = party._riders()
 var exclude: Array[RID] = []
 for rider in riders.values():
  if rider is CollisionObject3D: exclude.append(rider.get_rid())
 var targets: Array=view.targets
 var space:=get_world_3d().direct_space_state
 var blocked := false
 for pitch in ([65.0, 78.0, 86.0] if base_pitch == 65.0 else [45.0, 65.0, 78.0, 86.0]):
  if pitch < _pitch and Time.get_ticks_msec() < _pitch_until: continue
  desired = base_fit if pitch==base_pitch else fit_transform(points, aspect, deg_to_rad(pitch))
  blocked = false
  for target: Vector3 in targets:
   var query := PhysicsRayQueryParameters3D.create(desired.origin, target, 1, exclude)
   if not space.intersect_ray(query).is_empty():
    blocked = true
    break
  if not blocked:
   if pitch != _pitch:
    _pitch = pitch
    _pitch_until = Time.get_ticks_msec() + 1200
   break
 # Keep the steepest fitted view when every ray is blocked. Temporary scenery
 # must not discard the selected camera or re-enable split viewports.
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
  var calm_inverse:=calm.affine_inverse()
  for p: Vector3 in points:
   var local: Vector3 = calm_inverse * p
   outward = maxf(outward, local.z + maxf(absf(local.x) / horizontal, absf(local.y) / vertical) + 1.0)
  calm.origin += calm.basis.z * outward
  var clear := true
  for target: Vector3 in targets:
   var query := PhysicsRayQueryParameters3D.create(calm.origin, target, 1, exclude)
   if not space.intersect_ray(query).is_empty():
    clear = false
    break
  if clear: desired = calm
 camera.global_transform = desired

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
 fallback_reason = ""
 _release_camera()
 if _coop:
  var coop = _coop.get_ref()
  if is_instance_valid(coop): coop.set_party_view(-1)
 _coop = null

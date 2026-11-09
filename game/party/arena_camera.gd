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
 var own_first_person: bool=preload("res://player/feel_prefs.gd").first_person() and int(view.local_count)==1
 var want: bool = (not own_first_person or view.flying) and (view.humans.size() > 1 or view.flying) and party.camera_view() == "shared"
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
  _pitch = 65.0 if party.state.kind == "bumper" else 45.0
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

# A call-local snapshot: phase_info also computes timers/power, and repeatedly
# querying it from nested flight/watch/target loops dominated six-player views.
# Both phase and bag position belong to the team; read each team once, while
# retaining one fit-point pair per human so centroid/pixel weighting is unchanged.
func _view_data() -> Dictionary:
 var view: Dictionary={"local_count":0,"humans":[],"flying":false,"watch_only":false,"points":[],"targets":[],"race_finished":false,"post_race_rider":null}
 if not is_instance_valid(party) or not party.main or party.state.is_empty(): return view
 var locals: Array=party.main.local_riders()
 view.local_count=locals.size()
 var entries: Array=[]
 var phases: Dictionary={}
 var bags: Dictionary={}
 var baseball: bool=party.state.get("kind","")=="baseball"
 var racing: bool=party.state.get("kind","")=="greenville_race"
 var module: RefCounted=party._game_module() if baseball else null
 var active_batter:=false
 for rider in locals:
  if not is_instance_valid(rider) or rider.get_meta("party_bot",false): continue
  var id: String=party._id(rider)
  if not party.state.roster.has(id): continue
  var row: Dictionary=party.state.roster[id]
  var team: int=party.team_of(id) if baseball else -1
  var target_phase: String=""
  if baseball:
   if not phases.has(team): phases[team]=module.phase_info(id)
   var info: Dictionary=phases[team]
   target_phase=str(info.get("target_phase",""))
   if target_phase in ["flight","landed"] or info.get("phase","") in ["flight","result"]: view.flying=true
   if target_phase in ["rally","launch"]: active_batter=true
  view.humans.append(rider)
  entries.append({"id":id,"team":team,"position":rider.global_position,"eliminated":bool(row.get("eliminated",false)),"target_phase":target_phase,"finished":float(row.get("finish",-1))>=0,"finish":float(row.get("finish",-1)),"rider":rider})
 var racing_live: bool=racing and entries.any(func(entry):return not entry.finished and not entry.eliminated)
 if racing and not entries.is_empty() and not racing_live and entries.any(func(entry):return entry.finished):
  view.race_finished=true
  var first: Dictionary=entries[0]
  for entry: Dictionary in entries:
   if entry.finished and (not first.finished or entry.finish<first.finish):first=entry
  view.post_race_rider=first.rider
 view.watch_only=view.flying and not active_batter
 var seen_targets: Dictionary={}
 for entry: Dictionary in entries:
  if entry.eliminated or not entry.position.is_finite() or (racing_live and entry.finished): continue
  var at: Vector3=entry.position
  if view.flying:
   if not bags.has(entry.team): bags[entry.team]=module.camera_target(entry.id)
   at=bags[entry.team]
  if at.is_finite():
   view.points.append(at);view.points.append(at+Vector3.UP*2.5)
   if view.flying and entry.target_phase in ["rally","launch"]:
    view.points.append(entry.position);view.points.append(entry.position+Vector3.UP*2.5)
  var targets: Array=[at+Vector3.UP*.4] if view.flying else [entry.position+Vector3.UP*1.4]
  # In a mixed phase even the watching team's riders still need a clear view
  # while any local batter remains active, matching the original global policy.
  if view.flying and not view.watch_only: targets.append(entry.position+Vector3.UP*1.4)
  for target: Vector3 in targets:
   if not seen_targets.has(target):
    seen_targets[target]=true
    view.targets.append(target)
 return view

# Fit rider silhouettes, never the whole lawn, course, flags or CPU positions.
# Eliminated riders below the rooftop are spectators rather than fit targets.
func launch_flight() -> bool:
 return _view_data().flying
func launch_watch_only() -> bool:
 return _view_data().watch_only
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
 # Increase elevation if scenery blocks a participant, never spin the heading or
 # shorten the arm (which would crop other riders). A near-vertical final view
 # clears surrounding buildings and trees while preserving the same controls.
 var base_pitch := 65.0 if party.state.kind == "bumper" else 45.0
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
 if view.flying:
  for body in party.toybox()._bodies.values():
   if is_instance_valid(body): exclude.append(body.get_rid())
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

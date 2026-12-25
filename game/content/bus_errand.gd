extends Node
# Ride the Loop: nobody waits ten minutes for a pretend bus. When she comes to the stop for Cameron's errand, the next bus of
# that line is just round the corner; it takes her to the library and lets her off there. A child of content.
const QUEST := "q_bus_loop"
const LINE := "505"
const STOP := "story:greenlink_noma"
const LIBRARY := "hughes_main_library"
const COMES := 70.0           # m: she is on her way to the stop
const SOON := 26.0            # s: a wait that needs no help
const HOLDS := 45.0          # s: so long the driver waits for somebody who is on her way to the door
const RUN_UP := [150.0, 85.0, 240.0]   # m before the stop, where it turns up; out of her sight

var content: Node
var _t := 0.0
var _held := 0.0

func _process(dt: float):
	_t -= dt
	if _t > 0.0 or content == null or content.main == null or content.main.me() == null: return
	_t = .3
	var qs = content.st().get("quests", {}).get(QUEST)
	if not qs is Dictionary or content.main.free_play() or preload("res://ui/input_guard.gd").competition_active(content.main): return
	var sc: Node = content.main.get_node_or_null("StoryCoop")
	if sc and sc.guest() and sc.shared(): return
	if content.riding: _arrive(int(qs.get("step", 0)))
	elif int(qs.get("step", 0)) == 1: _send(content.main.me())

# Here is the library: down she gets, whatever the meter says.
func _arrive(step: int):
	if step not in [1, 2] or content.riding.pause <= 0.0: return
	var to = content.place(LIBRARY)
	if to == null or content.riding.node.global_position.distance_to(to) > 160.0: return
	content.alight(content.main.me())
	content.main.msg = "This is your stop."
	if step == 1: content.advance(QUEST)

func _send(p: Node3D):
	var at = content.place(STOP)
	if at == null or p.global_position.distance_to(at) > COMES: return
	var best := INF
	var bus := {}
	var stop := -1
	for b in content.buses:
		if str(b.route.id) != LINE or b.get("closure_held", false): continue
		var i := _stop(b, at)
		if i < 0 or content.bus_stop_closed(b, i): continue
		var d := fposmod(float(b.route.stops[i][0]) - b.s, b.cum[-1]) if b.pause <= 0.0 or b.next != i + 1 else 0.0
		if d < best:
			best = d
			bus = b
			stop = i
	if best <= 0.0 and bus.pause > 0.0 and _held < HOLDS:      # it is there, and she is not at the door yet
		if bus.pause < 3.0:
			bus.pause += .3
			_held += .3
		return
	_held = 0.0
	if bus.is_empty() or best / content.BUS_V < SOON or _seen(p, bus.node.global_position): return
	for back in RUN_UP:
		var s: float = float(bus.route.stops[stop][0]) - back
		if s < 0.0: continue
		var q: Array = content._pt(bus.pts, bus.cum, s)
		if _seen(p, content.main.ground(Vector2(q[0], q[1]))): continue
		bus.s = s
		bus.pause = 0.0
		bus.next = stop
		return

func _stop(b: Dictionary, at: Vector3) -> int:
	for i in b.get("stop_xz", []).size():
		if b.stop_xz[i].distance_to(Vector2(at.x, at.z)) < 14.0: return i
	return -1

func _seen(p: Node3D, at: Vector3) -> bool:
	return p.cam != null and p.global_position.distance_to(at) < 260.0 and p.cam.is_position_in_frustum(at + Vector3.UP * 1.5)

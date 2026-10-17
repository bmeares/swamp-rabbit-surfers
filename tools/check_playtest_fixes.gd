extends SceneTree
var failures := 0
class GroundMain extends Node3D:
 var players := Node3D.new()
 var save := {"difficulty": 2, "place_tiers": {"pizza_5": 2}}
 func _ready(): add_child(players)
class GroundContent extends Node3D:
 var main: Node
 func _walk_y(at: Vector2) -> Vector3: return Vector3(at.x, 0, at.y)
func check(ok: bool, label: String):
 print("PLAYTEST ", "PASS " if ok else "FAIL ", label)
 if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
 var host := GroundMain.new()
 root.add_child(host)
 var content := GroundContent.new()
 content.main = host
 host.add_child(content)
 var floor := StaticBody3D.new()
 var shape := CollisionShape3D.new()
 shape.shape = WorldBoundaryShape3D.new()
 floor.add_child(shape)
 host.add_child(floor)
 var bridge := StaticBody3D.new()
 var deck := CollisionShape3D.new()
 var box := BoxShape3D.new()
 box.size = Vector3(4, 1, 4)
 deck.shape = box
 bridge.add_child(deck)
 bridge.position = Vector3(10, 16.5, 0)
 host.add_child(bridge)
 for i in 3: await physics_frame
 var delegates = load("res://content/delegates.gd").new()
 delegates.content = content
 var low: Vector3 = delegates._ground(Vector3(0, 7, 0), 7)
 check(absf(low.y) < .01, "delegate descends to ground instead of retaining a floating height")
 var high: Vector3 = delegates._ground(Vector3(10, 17, 0), 17)
 check(absf(high.y - 17) < .01, "delegate stands on elevated bridge deck above analytical ground")
 check(not delegates._ground(Vector3.INF, 0).is_finite(), "invalid footing defers placement")
 delegates.free()
 var difficulty = load("res://content/difficulty.gd")
 for level in [0, 1, 2]:
  host.save.difficulty = level
  check(difficulty.tier_key(host, "pizza_5") == "pizza_5", "pizza destination stays nearby at tier %d, including latched saves" % level)
 host.save.difficulty = 2
 check(is_finite(difficulty.mission_seconds(host, {"steps": [{}, {}]})), "Hard pizza uses mission countdown")
 var audio = root.get_node("Audio")
 for mode in ["walk", "bike"]:
  for stamina in [1.0, .1]:
   var state: Dictionary = audio.rider_state({"mode":mode,"speed":8.0,"top":9.0,"throttle":1.0,"sprinting":true,"stamina":stamina,"floor":true,"surface":"asphalt"})
   check(state.breath == "", "sprint and recovery are silent: %s %.1f" % [mode, stamina])
 var world = load("res://world/world_builder.gd")
 for turn in [-130.0, -90.0, 90.0, 130.0]:
  var line := PackedVector2Array([Vector2(-30,0), Vector2.ZERO, Vector2.from_angle(deg_to_rad(turn))*30])
  var arc: Vector2 = world._fan_arc(line, 1)
  var outside := true
  for sample in range(1, 20):
   var p := Vector2.from_angle(arc.x + arc.y * sample / 20.0)*2
   var incoming_inside := p.x < -.001 and absf(p.y) < 2
   var out_dir := line[2].normalized()
   var outgoing_inside := p.dot(out_dir) > .001 and absf(p.cross(out_dir)) < 2
   if incoming_inside or outgoing_inside: outside = false
  check(outside, "rounded %.0f degree join fills only the exposed corner, leaving painted arms uncovered" % turn)
 var straight := PackedVector2Array([Vector2.ZERO,Vector2(30,0)])
 for end in [0,1]:
  var arc: Vector2 = world._fan_arc(straight,end)
  var middle := Vector2.from_angle(arc.x+arc.y*.5)
  check(middle.x < -.99 if end==0 else middle.x > .99, "road end cap extends outward at end %d" % end)
 host.free()
 print("PLAYTEST DONE failures=", failures)
 quit(1 if failures else 0)

extends Node
# A single lease owned by Main, independent of deferred PartyCourse destruction.
# Greenville stays loaded but neither renders nor streams while a standalone
# venue is active. The original flags return exactly on Greenville/stop/teardown.
var main: Node
var _leased: Array = []
var _world: WeakRef
var _terrain: WeakRef
var _on := false
var _scenery_seen: Dictionary={}
func _init():
 process_mode=Node.PROCESS_MODE_ALWAYS
 process_priority=-2000
 process_physics_priority=-2000
func _process(_dt: float): sync()
func _physics_process(_dt: float): sync()
func active() -> bool: return _on
func _exit_tree(): restore()
func _capture(node: Node,hide:=false):
 if not is_instance_valid(node): return
 for row in _leased:
  if row.ref.get_ref()==node: return
 var row: Dictionary={"ref":weakref(node),"mode":node.process_mode,"process":node.is_processing(),"physics":node.is_physics_processing(),"internal":node.is_processing_internal(),"internal_physics":node.is_physics_processing_internal()}
 if hide and (node is Node3D or node is CanvasLayer or node is CanvasItem): row.visible=node.visible
 if node.name=="World" and main.get("world_ready")==false and row.get("visible",true)==false:
  row.boot_loading=true
 if node.is_class("Terrain3D"):
  row.collision_mode=node.get("collision_mode")
 _leased.append(row)
 _suspend(row)
func _suspend(row: Dictionary):
 var node: Node=row.ref.get_ref()
 if not is_instance_valid(node): return
 if row.has("visible"): node.visible=false
 node.process_mode=Node.PROCESS_MODE_DISABLED
 node.set_process(false);node.set_physics_process(false)
 node.set_process_internal(false);node.set_physics_process_internal(false)
 # Terrain3D's native dynamic collision follows its proxy camera independently
 # of the GDScript terrain streamer. Disabled is enum value0 in the addon.
 if row.has("collision_mode") and int(node.get("collision_mode"))!=0: node.set("collision_mode",0)
func _capture_world(world: Node):
 _world=weakref(world);_capture(world,true)
 var terrain: Node=world.get("terrain")
 if is_instance_valid(terrain):
  _terrain=weakref(terrain);_capture(terrain,true)
  for field in ["t3d","_web"]:
   var render: Node=terrain.get(field)
   if is_instance_valid(render): _capture(render,true)
 # An explicitly Always child does not inherit its parent's disabled mode.
 for child in world.find_children("*","Node",true,false):
  if child.process_mode!=Node.PROCESS_MODE_INHERIT: _capture(child,child.is_class("Terrain3D"))
func _capture_scenery(owner: Node):
 var id:=owner.get_instance_id()
 if _scenery_seen.has(id) and _scenery_seen[id].get_ref()==owner: return
 _scenery_seen[id]=weakref(owner)
 _capture(owner,true)
 for child in owner.find_children("*","Node",true,false):
  if child is CanvasLayer or child is CanvasItem: _capture(child,true)
  elif child.process_mode!=Node.PROCESS_MODE_INHERIT: _capture(child)
func _ambient_owners():
 var protected: Array=[main.get("players"),main.get("party"),main.get("coop"),main.get_node_or_null("World")]
 for child in main.get_children():
  if child is Node3D and child not in protected and not child is Camera3D:
   _capture_scenery(child)
 # Wildlife, traffic and event sets have owners outside World/Main as well.
 var crowd:=main.get_node_or_null("/root/Crowd")
 if is_instance_valid(crowd): _capture_scenery(crowd)
 var events:=main.get_node_or_null("/root/Events")
 var event_props: Node=events.get("root3d") if is_instance_valid(events) else null
 if is_instance_valid(event_props): _capture_scenery(event_props)
 var weather:=main.get_node_or_null("/root/Weather")
 var weather_rig: Node=weather.get("rig") if is_instance_valid(weather) else null
 if is_instance_valid(weather_rig): _capture_scenery(weather_rig)
func sync() -> bool:
 if not is_instance_valid(main): restore();return false
 var want: bool=main.fantasy_venue()
 var world: Node=main.get_node_or_null("World")
 if not want: restore();return false
 if not _on: _on=true
 if is_instance_valid(world) and (not _world or _world.get_ref()!=world):
  restore();_on=true;_capture_world(world)
 var env: Node=main.get("env")
 if is_instance_valid(env): _capture(env,true)
 _ambient_owners()
 # Boot/quality changes can attach a native terrain after the World lease began.
 var terrain: Node=world.get("terrain") if is_instance_valid(world) else null
 if is_instance_valid(terrain):
  _capture(terrain,true)
  for field in ["t3d","_web"]:
   var render: Node=terrain.get(field)
   if is_instance_valid(render): _capture(render,true)
 for row in _leased:
  # The loading card temporarily hides a newly built World. A guest whose first
  # round is on the Moon must still see Greenville after its first venue change.
  if row.get("boot_loading",false) and main.get("world_ready")==true:
   row.visible=true;row.erase("boot_loading")
  _suspend(row)
 return true
func restore():
 if _leased.is_empty(): _on=false;_world=null;_terrain=null;_scenery_seen.clear();return
 # Restore descendants first while their World parent is still stopped.
 for i in range(_leased.size()-1,-1,-1):
  var row: Dictionary=_leased[i]
  var node: Node=row.ref.get_ref()
  if not is_instance_valid(node): continue
  if row.has("collision_mode"): node.set("collision_mode",row.collision_mode)
  node.set_process(bool(row.process));node.set_physics_process(bool(row.physics))
  node.set_process_internal(bool(row.internal));node.set_physics_process_internal(bool(row.internal_physics))
  node.process_mode=int(row.mode)
  if row.has("visible"): node.visible=bool(row.visible)
 _leased.clear();_world=null;_terrain=null;_on=false;_scenery_seen.clear()

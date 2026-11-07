extends SceneTree
class Counter extends Node3D:
 var ticks:=0
 func _process(_dt: float): ticks+=1
class Terrain extends Counter:
 var t3d: Node3D
 var _web:=Node3D.new()
 func _init(): _web.name="WebTerrain";_web.visible=false;add_child(_web)
class World extends Counter:
 var terrain:=Terrain.new()
 func _init(): terrain.name="Terrain";add_child(terrain)
class Host extends Node3D:
 var env:=Counter.new()
 var players:=Counter.new()
 var party:=Counter.new()
 var coop:=Counter.new()
 var theme:="greenville"
 func fantasy_venue() -> bool: return theme!="greenville"
class Party extends Node:
 var state: Dictionary={"venue":{"theme":"moon"}}
 func engaged() -> bool: return not state.is_empty()
 func venue_center() -> Vector2: return Vector2(4500,0)
 func venue_floor() -> float: return 120
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("FANTASY_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Host.new();root.add_child(host);host.add_child(host.env)
 for actor in [host.players,host.party,host.coop]: host.add_child(actor)
 var airport:=Counter.new();airport.name="AirportTraffic";host.add_child(airport)
 var camera:=Camera3D.new();host.add_child(camera)
 var world:=World.new();world.name="World";host.add_child(world)
 var always:=Counter.new();always.process_mode=Node.PROCESS_MODE_ALWAYS;world.add_child(always)
 var lease=load("res://party/fantasy_world.gd").new();lease.main=host;host.add_child(lease)
 await process_frame;await process_frame
 check(world.ticks>0 and always.ticks>0,"Greenville world processes normally before a fantasy round")
 var world_ticks:=world.ticks;var always_ticks:=always.ticks
 var actor_ticks:=host.players.ticks;var airport_ticks:=airport.ticks
 host.theme="moon";check(lease.sync(),"Moon stage acquires World lease immediately")
 await process_frame;await process_frame
 check(not world.visible and not host.env.visible and not world.terrain.visible,"Greenville geometry, terrain and sun are hidden")
 check(world.ticks==world_ticks and always.ticks==always_ticks,"World and explicitly Always descendants stop streaming")
 check(not airport.visible and airport.ticks==airport_ticks,"airport and ambient Main scenery stop rendering and updating")
 check(host.players.visible and host.party.visible and host.coop.visible and host.players.ticks>actor_ticks and camera.visible,"players, Party, local co-op and review cameras remain active")
 check(not world.is_processing_internal() and not world.terrain.is_physics_processing_internal(),"native/internal terrain processing is suspended")
 host.theme="pirate";lease.sync();await process_frame
 check(not world.visible and world.ticks==world_ticks,"fantasy-to-fantasy handoff retains one World lease")
 host.theme="greenville";check(not lease.sync(),"return to Greenville releases World lease")
 await process_frame;await process_frame
 check(world.visible and world.terrain.visible and host.env.visible,"original World, terrain and sunlight visibility restored")
 check(not world.terrain._web.visible,"an originally hidden terrain path stays hidden")
 check(always.process_mode==Node.PROCESS_MODE_ALWAYS and world.process_mode==Node.PROCESS_MODE_INHERIT,"original explicit and inherited process modes restored")
 check(world.ticks>world_ticks and always.ticks>always_ticks,"Greenville streaming resumes after return")
 check(airport.visible and airport.ticks>airport_ticks,"ambient aircraft/scenery restore their exact visible process state")
 if ClassDB.class_exists("Terrain3D"):
  var native: Node3D=ClassDB.instantiate("Terrain3D");native.set("collision_mode",1)
  world.terrain.add_child(native)
  lease._capture(native,true)
  check(int(native.get("collision_mode"))==0 and not native.visible,"native Terrain3D collision and rendering explicitly disabled")
  lease.restore();check(int(native.get("collision_mode"))==1 and native.visible,"native Terrain3D collision and visibility restore exactly")
  native.free()
 var actual: Node=load("res://main.gd").new();var party:=Party.new();actual.party=party
 check(actual.fantasy_venue(),"real Main recognizes standalone fantasy snapshots")
 check(actual.ground(Vector2(4500,0))==Vector3(4500,120,0),"real Main queries the authored stage plane instead of out-of-range DEM")
 actual._keep_in_focus(.1)
 check(actual.boundary_notice_alpha==0,"real Main leaves Party bounds to the game and avoids Greenville return clamps")
 party.state={};check(not actual.fantasy_venue(),"stopping Party immediately clears fantasy detection")
 party.free();actual.players.free();actual.spawner.free();actual.free();host.free();await process_frame
 print("FANTASY_WORLD_RESULT failures=",failures)
 quit(failures)

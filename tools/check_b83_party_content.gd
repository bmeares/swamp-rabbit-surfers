extends SceneTree
# Verify deferred Story actors remain absent through Party and initialize once
# when the same world returns to Story, without losing shared place data.
class FixtureWorld extends Node3D:
 var food_trucks: Array=[]
 var market_tents: Array=[]
 var anchors: Dictionary={}
class FixtureMain extends Node3D:
 var party_session:=true
 var hour:=14.0
 var save: Dictionary={"bucks":321,"outfit":"casual"}
 var econ: Dictionary={}
 func anchor(_id: String,_slot: String,fallback: Vector3)->Vector3:return fallback
 func ground(xz: Vector2,_under:=false,_lift:=true,_near:=NAN)->Vector3:return Vector3(xz.x,0,xz.y) # unity_destinations.gd places its sites
 func me():return null
class WorldEntitySpy extends Node3D:
 var _world_entities_ready:=false
 var talk: Control # content.gd panels that ControllerUI.screen() and explore.gd read from main.content
 var menu: Control
 var log_panel: Control
 var calls:=0
 func prepare_world_entities():
  calls+=1
  _world_entities_ready=true
var probe: GDScript
var checks:=0
var failed:=0
func check(ok: bool, label: String):
 checks+=1
 if not ok:failed+=1;push_error("PARTY_CONTENT83 FAIL "+label)
 else:print("PARTY_CONTENT83 PASS ",label)
func _initialize():call_deferred("run")
func fixture(party: bool)->Array:
 var main:=FixtureMain.new();main.party_session=party
 var world:=FixtureWorld.new();world.name="World";main.add_child(world)
 root.add_child(main)
 var content: Node=probe.new();content.main=main;main.add_child(content)
 main.process_mode=Node.PROCESS_MODE_DISABLED
 return [main,content]
func run():
 # Autoloads (Music, ControllerUI, lore notes) read current_scene.content every frame; the spy below is not a real
 # content node, so keep them idle as the other Party fixtures do.
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 probe=GDScript.new()
 probe.source_code="""extends "res://content/content.gd"
var built: Array=[]
func spawn_npcs(_spread:=false):built.append("residents")
func _markers():built.append("quests")
func _buses():built.append("transit")
func _sync_stop_quality():built.append("quality")
"""
 if probe.reload()!=OK:quit(2);return
 var f:=fixture(true);var main: Node=f[0];var content: Node=f[1]
 check(content.built.is_empty(),"Party does not construct Story residents, quest markers or transit")
 check(not content._world_entities_ready,"Story construction is explicitly pending")
 check(not content.data.is_empty() and not content.places.is_empty(),"shared places and quest definitions remain available")
 var snapshot: Dictionary=main.save.duplicate(true)
 content._physics_process_body(200.0);content._process_body(200.0)
 check(content.built.is_empty() and main.save==snapshot,"elapsed Party frames do not trigger Story spawning or mutate progress")
 main.party_session=false
 content.prepare_world_entities()
 check(content.built==["residents","quests","transit","quality"],"Story prepares the complete world-facing content in original order")
 check(content._world_entities_ready,"Story preparation is marked complete")
 content.prepare_world_entities()
 check(content.built.size()==4,"repeated Story preparation creates no duplicate actors or stops")
 check(main.save==snapshot,"initialization preserves the existing progress dictionary")
 await process_frame;main.queue_free();await process_frame
 f=fixture(false);main=f[0];content=f[1]
 check(content._world_entities_ready and content.built.size()==4,"normal Story boot still constructs content during ready")
 await process_frame;main.queue_free();await process_frame
 # The real Main.begin() hook must prepare pending Story entities on a
 # retained world, rather than relying on the low-level API being called.
 # Stub only the Story exploration actors (community, lifestyle, KGMU planes) that _start_exploration adds since
 # 2.56.0: the flat fixture has no landmarks. content.prepare_world_entities() is called by begin() itself.
 var fixture_script:=GDScript.new()
 fixture_script.source_code='extends "res://../tools/b83_party_loading_fixture.gd"\nfunc _start_exploration(_responsive:=false):_exploration_ready=true\n'
 fixture_script.reload()
 var retained: Node=fixture_script.new();retained.name="Main";root.add_child(retained);current_scene=retained
 var spy:=WorldEntitySpy.new();retained.content=spy;retained.add_child(spy)
 retained.process_mode=Node.PROCESS_MODE_DISABLED # its explore/sit helpers poll a full World; only begin() is under test
 await process_frame;await process_frame
 await retained.begin(false)
 check(spy.calls==1 and spy._world_entities_ready,"real Story begin explicitly completes deferred world entities")
 await retained.begin(false)
 check(spy.calls==1,"retained World Story re-entry never duplicates the deferred entities")
 await process_frame;await process_frame
 retained.queue_free();await process_frame;await process_frame
 print("PARTY_CONTENT83_RESULT checks=",checks," failures=",failed)
 quit(1 if failed else 0)

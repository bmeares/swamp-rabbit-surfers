extends Node
# Loaded into the shipped Web engine's MEMFS; no PCK or production-source rebuild.
var main: Node3D
var party: Node
var callback: JavaScriptObject
var camera: Camera3D
var full:=false
class World extends Node3D:
 var players:=Node3D.new()
 var party: Node
 var save: Dictionary={"free_play":true}
 var menus=null
 var content=null
 var lifestyle=null
 var cutscenes=null
 var world_missions=null
 var trial: Dictionary={}
 var ride: Dictionary={}
 var env=null
 var freecam=null
 var travel_pending:=false
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var msg:=""
 var base_y:=0.0
 var lmx: Dictionary={"fluor_field":Transform3D.IDENTITY}
 func _ready():players.name="Players";add_child(players)
 func me() -> Node:return players.get_node_or_null("1")
 func local_riders() -> Array:return players.get_children()
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3:return Vector3(xz.x,base_y+1.2,xz.y)
 func recover_stuck(_rider=null) -> bool:return false
 func free_play() -> bool:return true
var root: Window:
 get:return get_tree().root
var current_scene: Node:
 get:return get_tree().current_scene
 set(value):get_tree().current_scene=value
func _ready():call_deferred("run")
func frames(n:=4):
 for frame in n:await get_tree().process_frame
func ready(label: String):
 print("WEB_DIAG_READY ",label)
 JavaScriptBridge.eval("window.diagReady="+JSON.stringify(label))
func run():
 full="--full" in OS.get_cmdline_user_args()
 callback=JavaScriptBridge.create_callback(command);JavaScriptBridge.get_interface("window").qa=callback
 if full:await full_setup()
 else:await setup(false)
func setup(world_coords: bool):
 JavaScriptBridge.eval("window.diagReady=null")
 if is_instance_valid(main):
  party.stop_round();main.free();await frames(2)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 main=World.new();main.name="Main"
 if world_coords:main.base_y=22.2;main.lmx.fluor_field=Transform3D(Basis(Vector3.UP,-PI/4),Vector3(-637,22.2,349.2))
 root.add_child(main);current_scene=main
 var human: Script=load("/qa_b81_human.gd")
 var actor=human.new();actor.name="1";actor.mode="walk";main.players.add_child(actor);actor.set_multiplayer_authority(1);actor._build_visual()
 var opponent=human.new();opponent.name="2";opponent.mode="walk";main.players.add_child(opponent);opponent.appearance=opponent.normalize({"outfit":"jogger","gear":{"costume":"party_costume_hero","head":"party_hat_rabbit"}});opponent.set_multiplayer_authority(1);opponent._build_visual()
 party=load("res://party/competition.gd").new();party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 party.start_round("baseball","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"human","id":"2","appearance":opponent.appearance}],"duration":90});party.state.phase="playing";party._prepare();party.toybox().set_physics_process(false);party._arena_camera.set_physics_process(false)
 if is_instance_valid(party._bots):party._bots.set_physics_process(false)
 var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("6d99b0");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=.8;main.add_child(environment)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-45,-35,0);main.add_child(light)
 var floor:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(80,80);floor.mesh=plane;floor.position=actor.position-Vector3.UP*.04;var mat:=StandardMaterial3D.new();mat.albedo_color=Color("5d8647");floor.material_override=mat;main.add_child(floor)
 var game: RefCounted=party._game_module().baseball();camera=Camera3D.new();camera.fov=58;main.add_child(camera);camera.position=actor.position+game.field.basis*Vector3(0,2.4,5.5);camera.look_at(actor.position+Vector3.UP);camera.make_current();root.disable_3d=false
 await frames(12);ready("world" if world_coords else "origin")
func full_setup():
 load("res://world/env.gd").save_quality("Low");load("res://player/feel_prefs.gd").set_first_person(false)
 main=load("res://main.tscn").instantiate();root.add_child(main);current_scene=main;await frames();main._offline();main.party_session=true;await frames()
 if main.menus.title_ui:main.menus.hide_title()
 if main.cutscenes:main.cutscenes.set_process(false)
 party=main.competitive_party();await event("baseball");ready("full-baseball")
func event(kind: String):
 root.disable_3d=false
 party.start_round(kind,"unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]})
 party.state.phase="playing";party._prepare()
 await frames(160)
 camera=main.me().cam
func command(args: Array):
 var name:=str(args[0]) if not args.is_empty() else "dump"
 print("WEB_DIAG_CMD ",name)
 if name.begins_with("eval:"):
  var expression:=Expression.new();var error:=expression.parse(name.trim_prefix("eval:"));print("WEB_DIAG_EVAL ",expression.execute([],self) if error==OK else expression.get_error_text());return
 if name=="coords":call_deferred("setup",true);return
 if name=="origin":call_deferred("setup",false);return
 if name=="soccer" or name=="baseball":call_deferred("switch_event",name);return
 var actor: Node3D=main.me()
 if name=="world" and main.get_node_or_null("World"):main.get_node("World").visible=not main.get_node("World").visible
 elif name=="self":actor.visual.visible=not actor.visual.visible
 elif name=="bots":
  for rider in party._riders().values():
   if rider!=actor:rider.visual.visible=not rider.visual.visible
 elif name=="bats":
  for pose in root.find_children("PartyBatSwing","",true,false):
   for grip in pose.grips:grip.visible=not grip.visible
 elif name=="skin":
  for mesh: MeshInstance3D in actor.visual.find_children("*","MeshInstance3D",true,false):
   if mesh.skin!=null:mesh.visible=not mesh.visible
 elif name=="party":party._world.visible=not party._world.visible
 elif name.begins_with("swing"):
  var offset:=float(name.trim_prefix("swing"));party.state.elapsed=30.0+offset;party.state.roster[party._id(actor)].swing_at=30.0;actor.get_node("PartyBatSwing").sync(party.state.elapsed)
 elif name=="dump":
  var cam: Camera3D=main.get_viewport().get_camera_3d();var ids:=RenderingServer.instances_cull_ray(cam.global_position,cam.global_position-cam.global_basis.z*20,cam.get_world_3d().scenario)
  for id in ids:
   var node=instance_from_id(id)
   if node is GeometryInstance3D:print("WEB_DIAG_MESH ",node.get_path()," at=",node.global_transform," aabb=",node.get_aabb() if node.has_method("get_aabb") else "")
func switch_event(kind: String):
 JavaScriptBridge.eval("window.diagReady=null");await event(kind);ready("full-"+kind)

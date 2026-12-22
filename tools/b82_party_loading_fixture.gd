extends "res://main.gd"
# Exercise the real begin()/launch_party() ordering without rebuilding the city.
class Clock extends Node3D:
 var day:=0
 var hour:=18.5
 var season:="fall"
 var frozen:=false
 var stopped:=false
 func state() -> Dictionary:return {"day":day,"hour":hour,"season":season,"frozen":frozen}
 func load_state(value: Dictionary):day=int(value.get("day",0));hour=float(value.get("hour",18.5));season=str(value.get("season","fall"));frozen=bool(value.get("frozen",false))
 func set_season(value: String):season=value
 func set_hour(value: float):hour=value
 func refresh_session_profile():pass # env.gd hook main.gd calls on entering/leaving a Party session (2.56.0)
class LoadingMenus extends CanvasLayer:
 var progress_src: Callable
 var title_ui=null
 var pause_ui=null
 func show_loading() -> Control:
  var cover:=Control.new();cover.name="LoadingProofCover";add_child(cover);return cover
 func present_loading():pass
 func hide_title():pass
 func make_theme() -> Theme:return load("res://ui/menus.gd").make_theme()
class MapProof extends Control:
 var warms:=0
 var shown:=0
 func _ready():visibility_changed.connect(func():
  if visible:shown+=1)
 func warm():warms+=1
class VenueWorld extends Node3D:
 const STREAM_BUDGET_MS:=2.0
 var pump_budget_ms:=2.0
 var host: Node
 func ground_y(_at: Vector2,_under:=false,_lift:=true,_near:=NAN) -> float:return 0.0
 func ring_progress(_at: Vector2,_radius: float,_scenery: bool) -> float:
  var competition: Node=host.competitive_party()
  host.cover_samples.append({"state":competition.state.duplicate(true),"time":host.env.state(),"cover":host.menus.has_node("LoadingProofCover"),"pending":host.begin_pending})
  competition._physics_process(2.0)
  return 1.0
var cover_samples: Array=[]
var build_time: Dictionary={}
func _ready():
 players.name="Players";add_child(players)
 add_child(spawner)
 menus=LoadingMenus.new();add_child(menus)
 map=MapProof.new();map.hide();add_child(map)
 set_process(false);set_physics_process(false)
func _boot_wait():await get_tree().process_frame
func _start(_responsive:=false):
 if has_node("World"):return
 env=Clock.new();add_child(env);env.load_state(save.get("time",{}));build_time=env.state()
 var world:=VenueWorld.new();world.name="World";world.host=self;add_child(world)
 var rider=load("res://../tools/party_bots_fixture.gd").Human.new();rider.name="1";players.add_child(rider)
 world_ready=true
func local_coop() -> Node:return null

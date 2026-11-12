extends SceneTree
# SRS-CHECK: fixture - extended by the *_net.gd peers; its Cup run is archive/check_b81_party_net_legacy.gd
# b93: FIXTURE ONLY (roles, ENet setup, check/until/mark/seen/freeze) for the *_net.gd peers that extend it. Its own
# three-event Cup run started trail_sprint (unreachable) and lives in tools/archive/check_b81_party_net_legacy.gd.
const CUP=preload("res://party/greenville_cup.gd")
class SessionWorld extends Node3D:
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
 var lmx: Dictionary={"fluor_field":Transform3D.IDENTITY}
 func _ready():players.name="Players";add_child(players)
 func me() -> Node:
  return players.get_node_or_null(str(get_multiplayer().get_unique_id())) if get_multiplayer().has_multiplayer_peer() else null
 func local_riders() -> Array:return [me()] if me()!=null else []
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3:return Vector3(xz.x,0,xz.y)
 func recover_stuck(_rider=null) -> bool:return false
 func free_play() -> bool:return true
const GUEST_NAME:="  Zoë🐸 Guest\n"+"ABCDEFGHIJKLMNOPQRST"
var role:=""
var work:=""
var port:=0
var failures:=0
var party: Node
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--work="): work=arg.trim_prefix("--work=")
  if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
 call_deferred("run")
func check(value: bool,label: String):
 print("PARTY_NET81 ",role," ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func until(test: Callable) -> bool:
 var end:=Time.get_ticks_msec()+10000
 while not test.call() and Time.get_ticks_msec()<end: await process_frame
 return bool(test.call())
func mark(id: String): FileAccess.open(work+"/"+id,FileAccess.WRITE).store_string("ready")
func seen(id: String) -> bool: return FileAccess.file_exists(work+"/"+id)
func freeze():
 party.set_physics_process(false)
 if is_instance_valid(party._bots):
  party._bots.set_physics_process(false)
  for bot in party._bots.actors.values(): bot.set_physics_process(false)
func run():
 print("PARTY_NET81 fixture only since b93: run check_b93_party_net.py / check_b93_party_night_net.py");quit(2)

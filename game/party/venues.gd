extends Node3D
# The actual city supplies each event's terrain, architecture and scenery.
const CAMERA_LEASE:=&"party_venue_camera_lease"
const ROTATING:=[]
const LOCATIONS:=[]
var party: Node
static func select(kind: String,_stage: int) -> Dictionary:
 var name: String={"trail_sprint":"Swamp Rabbit Trail","soccer":"Unity Park","shootout":"Unity Park Foam Tag","baseball":"Fluor Field","market_relay":"Main Street Market","manhunt":"Downtown After Dark"}.get(kind,"Greenville")
 var center: Vector2={"trail_sprint":Vector2(-1088,-736),"soccer":Vector2(-1005,-815),"shootout":Vector2(-950,-455),"baseball":Vector2(-680,380),"market_relay":Vector2(128,-450),"manhunt":Vector2(170,-390)}.get(kind,Vector2.ZERO)
 if kind=="soccer": center=load("res://party/team_games.gd").CENTER
 if kind in ["trail_sprint","market_relay"] and ResourceLoader.exists("res://party/greenville_events.gd"):
  var events=load("res://party/greenville_events.gd")
  if events.has_method("start_xz"): center=events.start_xz(kind)
 if kind=="platform_climb":
  center=load("res://party/bounce_arena.gd").start_xz(_stage);name=load("res://party/bounce_arena.gd").title("",_stage)
 if kind=="greenville_race": center=load("res://party/greenville_racing.gd").start_xz("unity");name="Greenville Cup"
 return {"name":name,"theme":"greenville","at":[center.x,0,center.y]}
func build(): pass

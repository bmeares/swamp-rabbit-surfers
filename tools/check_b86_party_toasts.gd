extends SceneTree
# Actual Home and Explore nodes, with a tiny host and isolated fixture save.
# No world bake, renderer, real player profile or network is involved.
class FixtureEnv extends Node3D:
 var season:="summer"
 var hour:=14.0
 var day:=0
 var night:=0.0
class FixtureWorld extends Node3D:
 const SAVE:="user://b86-party-toasts-save.json"
 var save: Dictionary={"free_play":true,"bucks":123,"position":[0,0,0]}
 var econ: Dictionary={927:{"bucks":456,"home":{"key":false}}}
 var party_session:=false
 var world_ready:=true
 var begin_pending:=false
 var travel_pending:=false
 var menus=null
 var cutscenes=null
 var lifestyle=null
 var content=null
 var map=null
 var menu=null
 var travel=null
 var shop=null
 var msg:="Keep this message"
 var env:=FixtureEnv.new()
 var rider:=Node3D.new()
 func _ready():add_child(env);add_child(rider)
 func me() -> Node3D:return rider
 func local_riders() -> Array:return [rider]
 func free_play() -> bool:return bool(save.get("free_play",false))
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3:return Vector3(xz.x,0,xz.y)
var checks:=0
var failures:=0
var world: FixtureWorld
var home: Node
var party: Node
var explorer: Node
var protected_bytes:=PackedByteArray()
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("PARTY_TOAST86 ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func frames(n:=2):
 for index in n:await process_frame
func fresh_save():
 world.save={"free_play":true,"bucks":123,"position":[0,0,0]}
 world.econ={927:{"bucks":456,"home":{"key":false}}}
 world.msg="Keep this message"
func free_play():
 world.party_session=false;party.state={};party._preparing=false;explorer.main=world
func party_case(standalone: bool,phase: String,preparing:=false):
 free_play();explorer.show_toast("Old cottage","Already visible","Must disappear",20.0)
 var old_tween: Tween=explorer._toast_tw
 check(explorer.toast.visible and old_tween!=null,"fixture starts with visible toast · "+phase)
 world.party_session=standalone
 party.state={} if phase=="lobby" else {"phase":phase,"round":1}
 party._preparing=preparing
 fresh_save();home._toasts=[["Queued cottage","Keep queued","Party must not consume"]]
 var before_save: Dictionary=world.save.duplicate(true)
 var before_econ: Dictionary=world.econ.duplicate(true)
 var queue: Array=home._toasts.duplicate(true)
 home._slow_tick();home._process(1.1)
 var label: String=("standalone " if standalone else "inline ")+("preparation" if preparing else phase)
 check(world.save==before_save and world.econ==before_econ,label+" preserves save and economy")
 check(home._toasts==queue and world.msg=="Keep this message",label+" preserves queued cottage notification and message")
 check(FileAccess.get_file_as_bytes(world.SAVE)==protected_bytes,label+" never writes fixture save")
 check(not home._quiet(),label+" is never quiet for housing prompts")
 explorer._process(0)
 check(not explorer.toast.visible and explorer._toast_tw==null and not old_tween.is_valid(),label+" hides old toast and kills its tween before bind")
 explorer.show_toast("Your cottage","New housing prompt","Must stay suppressed")
 check(not explorer.toast.visible and explorer._toast_tw==null,label+" rejects newly requested toast")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 explorer=root.get_node("Interact").get("explore")
 check(explorer!=null and not explorer.toast.visible,"actual Explore toast is initially hidden")
 world=FixtureWorld.new();world.name="Main";world.process_mode=Node.PROCESS_MODE_DISABLED;root.add_child(world);current_scene=world
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.add_child(party);party.set_physics_process(false)
 home=load("res://home/home.gd").new();home.main=world;world.add_child(home);home.set_process(false)
 await frames(2) # Let the actual Home exterior's deferred setup finish.
 fresh_save();explorer.main=world
 FileAccess.open(world.SAVE,FileAccess.WRITE).store_string("{\"fixture_guard\":true}")
 protected_bytes=FileAccess.get_file_as_bytes(world.SAVE)
 world.party_session=true
 explorer.show_toast("Your cottage","Initial housing prompt")
 check(not explorer.toast.visible and explorer._toast_tw==null,"standalone initial toast request is suppressed")
 explorer.main=null;explorer.show_toast("Your cottage","Request before first bind")
 check(not explorer.toast.visible and explorer._toast_tw==null,"standalone initial request before Explore bind is suppressed")
 explorer.main=world
 for phase in ["lobby","countdown","playing","results"]:party_case(true,phase)
 party_case(true,"countdown",true)
 for phase in ["countdown","playing","results"]:party_case(false,phase)
 party_case(false,"countdown",true)
 # An autoload can still hold a toast after its previous Main was removed.
 # The very first bind to a new Party host must hide that toast in this frame.
 free_play();explorer.show_toast("Old world","Carried-over toast","",20)
 world.party_session=true;explorer.main=null;explorer._process(0)
 check(explorer.main==world and not explorer.toast.visible and explorer._toast_tw==null,"first bind to standalone Party suppresses carried-over toast immediately")
 free_play();explorer.show_toast("Old world","Carried-over toast","",20)
 party.state={"phase":"countdown","round":2};party._preparing=true;explorer.main=null;explorer._process(0)
 check(explorer.main==world and not explorer.toast.visible and explorer._toast_tw==null,"first bind to inline preparation suppresses carried-over toast immediately")
 free_play();fresh_save();home._toasts=[]
 check(home._quiet(),"ordinary Free Play becomes quiet again after Party exit")
 home._slow_tick()
 check(home.has_key() and world.save.home.key_from=="free_play","ordinary Free Play still grants cottage key")
 check(world.save.bucks==123 and world.econ[927].bucks==456,"Free Play key leaves both economies intact")
 # A new Free Play slot starts with a key silently. Trigger an actual queued
 # housing notice to verify the announcement path once Party has ended.
 home._toasts.append(["Your cottage","A new letter","Find it in the mailbox."])
 home._slow_tick()
 check(explorer.toast.visible and explorer.toast.get_node("Kicker").text=="YOUR COTTAGE","ordinary queued cottage toast still appears after Party exit")
 var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.SAVE))
 check(saved is Dictionary and saved.get("home",{}).get("key",false),"ordinary key grant writes only isolated fixture save")
 explorer.show_toast("Sightings","A rabbit after the match","Free Play exploration works",1)
 check(explorer.toast.visible and explorer.toast.get_node("Title").text=="A rabbit after the match","ordinary Explore toast resumes after Party")
 if explorer._toast_tw:explorer._toast_tw.kill();explorer._toast_tw=null
 explorer.toast.hide();explorer.main=null;explorer.world=null
 party.state={};party._preparing=false;world.free();await frames(3)
 print("PARTY_TOAST86_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)

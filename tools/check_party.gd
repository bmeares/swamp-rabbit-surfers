extends SceneTree
const PARTY = preload("res://party/competition.gd")
var fails := 0
class Rider extends CharacterBody3D:
 var coop_index := 0
 var mode := "walk"
 var allowed := ["walk"]
 var air_hops_max := 12
 var speed_mult := 1.8
 var gear_speed := 1.7
 var gear_jump := 1.5
 var party_stats := {}
 var party_locked := false
 var speed := 0.0
 var knock_t := 0.0
 var _cam_fresh := false
 var _knock_vel := Vector2.ZERO
 func knock(push: Vector2): knock_t=2; _knock_vel=push
class World extends Node3D:
 var players := Node3D.new()
 func _ready(): add_child(players)
 func local_riders() -> Array: return players.get_children()
 func ground(v: Vector2) -> Vector3: return Vector3(v.x,0,v.y)
func ok(c: bool, label: String):
 print(("PASS " if c else "FAIL ")+label)
 if not c: fails+=1
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w := World.new()
 w.name="PartyFixture"
 root.add_child(w)
 var a := Rider.new()
 a.name="1"
 var b := Rider.new()
 b.name="2"
 w.players.add_child(a)
 w.players.add_child(b)
 a.position=Vector3(5,0,5)
 b.position=Vector3(8,0,5)
 var party := PARTY.new()
 party.main=w
 w.add_child(party)
 party.set_physics_process(false)
 party.choose_loadout(b,{"build":"nimble","vehicle":"skates"})
 ok(party.start_round("race"),"race starts")
 ok(b.mode=="skates" and b.air_hops_max==3 and a.air_hops_max==2,"individual balanced builds replace progression")
 ok(party.drive_config(a,{"speed":1,"accel":1,"turn":1}).speed==14,"equal speed budget")
 party.state.phase="playing"
 var d: Dictionary = party.state.roster["1"]
 a.position=party.rings[2]
 party._race_tick("1",a,d,0.1)
 ok(d.ring==0,"ordered rings reject skipped checkpoint")
 a.position=party.rings[0]
 d.last=[]
 party._race_tick("1",a,d,0.1)
 ok(d.ring==1,"first ring advances")
 party.state.roster["2"].ring=4
 ok(party.catchup_item("1")=="tailwind","catch-up prioritizes boost")
 party.stop_round()
 ok(a.position==Vector3(5,0,5) and a.air_hops_max==12 and a.mode=="walk" and a.party_stats.is_empty(),"end restores exploration and progression")
 ok(party.start_round("bumper"),"bumper round starts")
 party.state.phase="playing"
 a.position=PARTY.TOWER
 b.position=PARTY.TOWER+Vector3.RIGHT
 for item in party.state.roster.values(): item.shield=0
 party._bumper_tick(party._riders())
 ok(a.knock_t>0 and b.knock_t>0 and a._knock_vel.length()>=15,"bumper bilateral high recoil")
 b.position=PARTY.TOWER-Vector3.UP*5
 party._physics_process(0.1)
 ok(party.state.phase=="results","knock-off ends round with results")
 ok(party.scores.size()==2,"match points awarded")
 party.start_round("shootout")
 party.state.phase="playing"
 party._prepare()
 for item in party.state.roster.values(): item.shield=0
 a.position=Vector3(0,0,0)
 a.rotation=Vector3.ZERO
 b.position=Vector3(0,0,-2)
 party._action("1","use")
 party._projectile_tick(0.1,party._riders())
 ok(party.state.roster["1"].points==1 and b.knock_t>0,"foam projectile tags and ragdolls opponent")
 party._action("1","use")
 ok(party.projectiles.is_empty(),"fire cooldown cannot be bypassed")
 var wall:=StaticBody3D.new()
 var col:=CollisionShape3D.new()
 col.shape=BoxShape3D.new()
 col.shape.size=Vector3(5,4,0.2)
 wall.position=Vector3(0,1,-1)
 wall.add_child(col)
 w.add_child(wall)
 await physics_frame
 await physics_frame
 party.state.roster["1"].ready=0
 party.state.roster["2"].shield=0
 party._action("1","use")
 party._projectile_tick(0.1,party._riders())
 ok(party.state.roster["1"].points==1,"wall blocks tags behind occluder")
 wall.queue_free()
 party._action("missing","use")
 party._respawn("2")
 ok(party.state.roster["2"].shield==3,"spawn protection")
 party._finish()
 ok(party.rematch() and party.state.phase=="countdown","rematch starts fresh countdown")
 party.stop_round()
 ok(not party.start_round("invalid"),"invalid mode rejected")
 # A circuit keeps the original exploration snapshot through every stage.
 party.start_round("race")
 party.state.phase="playing"
 party.state.roster["1"].ring=party.rings.size()
 party.state.roster["1"].finish=0.5
 party._physics_process(0.1)
 ok(party.state.phase=="results" and party.state.roster["2"].finish<0,"first race finisher ends immediately")
 ok(party.state.next_in==4 and party.state.next_kind=="bumper" and not paused,"brief automatic results do not pause play")
 party.open_menu()
 party._physics_process(8)
 ok(party.state.next_in==4,"explicit menu pause holds circuit clock")
 party._close_menu()
 party._physics_process(4.1)
 ok(party.state.kind=="bumper" and party.state.phase=="countdown" and party.state.countdown==3,"race automatically rotates to bumper countdown")
 ok(party.exploration_position(a)==Vector3(5,0,5) and b.air_hops_max==3,"stage transition keeps exploration and individual tuning")
 party.state.phase="playing"
 b.position=PARTY.TOWER-Vector3.UP*5
 party._physics_process(0.1)
 ok(party.state.phase=="results" and party.state.next_kind=="shootout","last standing bumper ends and schedules shootout")
 party._physics_process(4.1)
 party.state.phase="playing"
 party.state.roster["1"].points=10
 party._physics_process(0.1)
 ok(party.state.phase=="results" and party.state.next_kind=="race","shootout target ends round")
 var totals: Dictionary=party.scores.duplicate()
 party._physics_process(4.1)
 ok(party.state.kind=="race" and party.state.course=="downtown" and party.state.remaining==60,"circuit returns to fresh race course with short default timer")
 ok(party.scores==totals and party.exploration_position(a)==Vector3(5,0,5),"session scores and exploration snapshot persist")
 party.state.phase="playing"
 party.state.remaining=0.01
 party._physics_process(0.1)
 ok(party.state.phase=="results","timer fallback ends unfinished stage")
 party.stop_round()
 ok(a.position==Vector3(5,0,5) and b.position==Vector3(8,0,5),"circuit exit restores original positions")
 # Online co-op may have eight peers; only six compete at a time.
 var extras: Array=[]
 for id in range(3,8):
  var r:=Rider.new()
  r.name=str(id)
  w.players.add_child(r)
  extras.append(r)
 party.start_round("race")
 ok(party.state.roster.size()==6 and party.state.spectators==["7"] and extras[4].party_stats.is_empty(),"six active players and seventh explicit spectator")
 extras[0].queue_free()
 await process_frame
 party._finish()
 party._physics_process(4.1)
 ok(party.state.roster.size()==6 and party.state.roster.has("7"),"spectator fills free spot at next stage")
 party.stop_round()
 for r in extras:
  if is_instance_valid(r): r.queue_free()
 await process_frame
 var replaced:=Rider.new()
 replaced.name="3"
 replaced.position=Vector3(20,0,20)
 w.players.add_child(replaced)
 party.start_round("race")
 replaced.queue_free()
 await process_frame
 var replacement:=Rider.new()
 replacement.name="3"
 replacement.position=Vector3(30,0,30)
 w.players.add_child(replacement)
 party._prepare()
 ok(party.exploration_position(replacement)==Vector3(30,0,30),"same-id replacement captures fresh exploration snapshot")
 party.stop_round()
 ok(replacement.position==Vector3(30,0,30),"same-id replacement restores its own snapshot")
 replacement.queue_free()
 await process_frame
 party.open_menu()
 ok(paused,"party menu pauses play")
 party.open_menu()
 await process_frame
 ok(party.get_children().filter(func(n): return n is CanvasLayer).size()==2,"reopening menu replaces its layer")
 party._close_menu()
 ok(not paused,"closing menu restores previous pause state")
 await process_frame
 ok(party.get_children().filter(func(n): return n is CanvasLayer).size()==1,"closing menu removes overlay layer")
 print("PARTY CHECK ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)

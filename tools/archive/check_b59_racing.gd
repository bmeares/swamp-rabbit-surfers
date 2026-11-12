extends "res://../tools/check_party.gd"
# ARCHIVED b93: starts the unreachable race / jetpack_race kinds; hub rings, stations and rockets are gone; see check_b87_racing_items, check_cup_items
const GUIDE=preload("res://party/race_guidance.gd")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var world:=World.new(); root.add_child(world)
 var a:=Rider.new(); a.name="1"; world.players.add_child(a)
 var b:=Rider.new(); b.name="2"; world.players.add_child(b)
 var party: Node=HumanParty.new(); party.main=world; world.add_child(party); party.set_physics_process(false)
 ok(party.normalized_config({}).duration==120,"new match defaults to two minutes")
 ok(party.normalized_config({"duration":60}).duration==90,"saved short rounds migrate to at least ninety seconds")
 for course in ["unity","falls","downtown"]:
  party.start_round("jetpack_race",course)
  var first: Vector3=party.rings[0]
  var delta:=first-a.global_position
  ok(delta.dot(-a.global_basis.z)>10 and absf(delta.y)<=4.01,"first "+course+" ring starts ahead at launch height")
  party.state.phase="playing"
  var row: Dictionary=party.state.roster["1"]
  row.last=[first.x-20,first.y,first.z]
  a.position=first+Vector3.RIGHT*20
  party._game_module().tick(.1,party._riders())
  ok(row.ring==0 and row.last[0]==a.position.x,"flight correction rejects checkpoint sweep and rebases")
  a.position=first; row.last=[]
  party._game_module().tick(.1,party._riders())
  ok(row.ring==1,"flight checkpoint accepts legitimate next contact after correction")
  row.ring=0
  party.state.roster["2"].ring=2
  party._rocket_tick(party._riders())
  ok(row.rocket==8 and row.shield>=8,"trailing jetpack gets protected rocket burst")
  var boosted:=party.drive_config(a,{"speed":9.0,"accel":18.0,"turn":110.0})
  ok(boosted.speed>19 and boosted.accel>40,"rocket raises ordinary collision-driven speed and acceleration")
  row.rocket=0; party._rocket_tick(party._riders())
  ok(row.rocket==0,"rocket cannot retrigger during cooldown")
  party._clock+=23; party._rocket_tick(party._riders()); row.ring=2; party._rocket_tick(party._riders())
  ok(row.rocket==0,"rocket ends when rider catches leader")
  party.stop_round()
 var area:=Rect2(640,0,640,400)
 for relative in [Vector3(1,0,-5),Vector3(-10,20,-2),Vector3(0,0,5),Vector3(10,0,5)]:
  var hint:=GUIDE.marker(relative,Vector2(900,-500),area)
  ok(area.has_point(hint.point) and hint.point.y>=124,"offscreen or rear gate arrow remains inside its split viewport")
 party.start_round("race","falls",{"items":false})
 party.state.phase="playing"; party.state.roster["2"].ring=4
 party._rocket_tick(party._riders())
 ok(party.state.roster["1"].rocket==0,"items-off race has no surprise rocket assist")
 party.stop_round()
 party.start_round("race","unity",{"vehicle":"ebike","build":"cruiser"})
 party.state.phase="playing"; party.state.roster["1"].rocket=8.0
 var fast:=party.drive_config(a,load("res://player/player.gd").MODES.ebike)
 ok(fast.speed<=38.0,"fastest rocket build retains sweep-validation headroom")
 var tray: Node3D=load("res://party/pickup_visuals.gd").station("return")
 var basket: Node3D=load("res://party/pickup_visuals.gd").station("gift")
 ok(tray.get_child_count()!=basket.get_child_count(),"return station is a distinct tray instead of an uncollectible basket")
 tray.free(); basket.free(); party.stop_round(); world.free()
 print("B59_RACING failures=",fails); quit(1 if fails else 0)

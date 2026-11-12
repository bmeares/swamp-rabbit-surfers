extends "res://../tools/check_party.gd"
# ARCHIVED b93: starts the unreachable race kind; hub item stations are gone; see check_cup_items, check_b87_racing_items
class Surfaces extends Node:
 func ground_y(_p: Vector2, under := false) -> float: return 2.0 if under else 18.0
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w:=World.new()
 root.add_child(w)
 var surface:=Surfaces.new()
 surface.name="World"
 w.add_child(surface)
 var a:=Rider.new()
 a.name="1"
 var b:=Rider.new()
 b.name="2"
 w.players.add_child(a)
 w.players.add_child(b)
 var party: Node=PARTY.new()
 party.main=w
 w.add_child(party)
 party.set_physics_process(false)
 party.start_round("race","falls")
 party.state.phase="playing"
 ok(is_equal_approx(party.rings[4].y,3.2),"Falls rings follow trail beneath street deck")
 ok(party.stations.size()>0,"items enabled builds visible picnic stations")
 var station: Dictionary=party.stations[0]
 a.position=station.at
 var prompts=load("res://ui/input_prompts.gd")
 prompts.last_device="pad"
 party._station_prompts()
 ok(station.tag.key_label.text=="" and not station.tag.badge.visible and station.tag.row.visible,"nearby basket explains touch pickup without a controller button")
 prompts.last_device="kb"
 party._station_prompts()
 ok(not station.tag.badge.visible and station.tag.verb_label.text=="Touch to collect","keyboard basket also explains automatic collection")
 a.position=station.at+Vector3.RIGHT*7
 party._station_prompts()
 ok(not station.tag.row.visible,"interaction badge hides outside collection reach")
 a.position=station.at
 var d: Dictionary=party.state.roster["1"]
 var goal: Vector3=party.rings[0]
 d.last=[goal.x+100,goal.y,goal.z]
 a.position=goal
 party._race_tick("1",a,d,.1)
 ok(d.ring==0 and Vector3(d.last[0],d.last[1],d.last[2])==goal,"large correction rejects checkpoint sweep and rebases sample")
 a.position=goal+Vector3.RIGHT*.2
 party._race_tick("1",a,d,.1)
 ok(d.ring==1,"normal movement can reach checkpoint after correction")
 d.ring=0
 a.position=station.at
 d.last=[]
 party._race_tick("1",a,d,.1)
 ok(d.item!="","riding through a picnic basket automatically grants an item")
 var before:=a.position
 party._race_tick("1",a,d,.1)
 ok(d.item!="" and a.position==before,"touch pickup does not relocate the rider")
 var collected: String=d.item
 party._race_tick("1",a,d,.1)
 ok(d.item==collected,"continued basket contact cannot replace a held item")
 d.item=""
 party._race_tick("1",a,d,.1)
 ok(d.item=="","basket refill respects pickup cooldown")
 party._clock+=3.1
 a.position=station.at+Vector3.RIGHT*5
 d.last=[station.at.x-5,station.at.y,station.at.z]
 party._race_tick("1",a,d,.3)
 ok(d.item!="","fast movement across a basket collects even with endpoints outside it")
 a.position=Vector3(0,3.2,0)
 b.position=Vector3(0,3.2,4)
 var target: Dictionary=party.state.roster["2"]
 for kind in PARTY.RACE_ITEMS:
  party._clock+=1
  d.ready=0.0
  d.item=kind
  d.boost=0.0
  d.shield=0.0
  d.slow=3.0
  target.shield=0.0
  target.slow=0.0
  party._action("1","use")
  ok(d.item=="","using "+kind+" consumes exactly one item")
  match kind:
   "tailwind": ok(d.boost==5,"tailwind provides timed speed boost")
   "bubble": ok(d.shield==8,"bubble provides timed protection")
   "confetti": ok(target.slow==3,"confetti slows nearby unprotected friend")
   "snack": ok(d.slow==0 and d.boost==2.5,"snack clears slowdown and gives brief boost")
 d.item="confetti"
 d.ready=0
 target.shield=4
 target.slow=0
 party._clock+=1
 party._action("1","use")
 ok(target.slow==0,"bubble blocks confetti")
 target.shield=0
 b.position=Vector3(100,3.2,0)
 d.item="confetti"
 d.ready=0
 party._clock+=1
 party._action("1","use")
 ok(target.slow==0,"confetti cannot affect distant riders")
 d.item=""
 d.pickup=0
 a.position=station.at+Vector3.RIGHT*4.4
 d.last=[]
 party._race_tick("1",a,d,.1)
 ok(d.item!="","generous touch radius works at prompt distance")
 party.stop_round()
 party.start_round("race","falls",{"items":false})
 party.state.phase="playing"
 ok(party.stations.is_empty(),"items disabled removes race stations")
 var saved: Dictionary=PARTY.SESSION_CONFIG.read_saved()
 ok(saved.config.items==false and not saved.config.has("participants"),"items toggle persists without participant identities")
 d=party.state.roster["1"]
 d.item="tailwind"
 d.boost=0.0
 party._action("1","use")
 ok(d.boost==0,"items disabled rejects stale item activation")
 party.stop_round()
 party.start_round("race","downtown")
 ok(is_equal_approx(party.rings[0].y,1.2),"street course retains normal street surface")
 party.state.phase="results"
 party.state.vote_open=true
 party.state.next_in=4.0
 party.state.votes={}
 party.state.roster["2"].bot=true
 ok(not party._cast_vote("2","unity",int(party.state.round),1),"NPC cannot cast a human course ballot")
 party.stop_round()
 var model: Node3D=load("res://party/pickup_visuals.gd").station("gift")
 ok(model.name=="PicnicBasket" and model.get_child_count()>1,"picnic pickup is modeled basket with fruit and handle")
 model.free()
 w.queue_free()
 print("PARTY_ITEMS failures=",fails)
 quit(1 if fails else 0)

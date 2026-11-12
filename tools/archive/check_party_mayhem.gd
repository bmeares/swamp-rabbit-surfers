extends SceneTree
# ARCHIVED b93: tests mayhem_games.gd, deleted in b93; no live equivalent (the game is gone)
# Isolated real-body regression: scoring, throws, fragile impacts, round safety,
# ordered cart gates and ordinary CPU locomotion on the physical downhill road.
var failures:=0
var world: Node3D
var party: Node
var human: Node3D
var module: RefCounted
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("PARTY_MAYHEM ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func begin(kind: String,count:=2):
 if not party.state.is_empty(): party.stop_round()
 var cards: Array=[{"type":"human","id":"1"}]
 for _i in range(count-1): cards.append({"type":"bot","difficulty":"normal"})
 check(party.start_round(kind,"unity",{"duration":45,"participants":cards}),"%s starts with %d participants" % [kind,count])
 party.set_physics_process(false); party._bots.set_physics_process(false)
 for bot in party._bots.actors.values(): bot.set_physics_process(false)
 party._prepare(); module=party._game_module()
 await physics_frame; await physics_frame
func playing():
 party.state.phase="playing"; party._prepare()
func step(dt:=1.0/60):
 party._clock+=dt; party.state.elapsed+=dt; party.state.remaining=maxf(0,float(party.state.remaining)-dt)
 party.toybox().tick(dt,party._riders()); module.tick(dt,party._riders())
func run():
 for node in root.get_children(): node.set_process(false); node.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 world=fx.World.new();world.name="Main";root.add_child(world)
 human=fx.Human.new();human.name="1";world.players.add_child(human)
 party=load("res://party/competition.gd").new();party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 for kind in ["hot_potato","delivery_disaster","cart_race"]:
  for count in [1,2,6]:
   await begin(kind,count)
   check(party.state.roster.size()==count,"%s retains all %d seats" % [kind,count])
   var safe:=true
   for id in party.state.roster:
    var spawn: Vector3=module.spawn(id,party.state.roster.keys().find(id))
    safe=safe and spawn.is_finite()
    var ray:=PhysicsRayQueryParameters3D.create(spawn+Vector3.UP,spawn-Vector3.UP*3)
    var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
    safe=safe and not hit.is_empty()
   check(safe,"%s has physical support under every launch seat" % kind)
   var before: Dictionary=party.state.duplicate(true)
   module.action("1","use");module.tick(.2,party._riders())
   check(party.state==before,"%s countdown holds clocks, props and scores" % kind)
   playing();party.state.circuit_paused=true
   before=party.state.duplicate(true);module.action("1","use");module.tick(.2,party._riders())
   check(party.state==before,"%s pause rejects actions and scoring" % kind)
   party.state.circuit_paused=false
 await begin("hot_potato",2);playing();step()
 var box: Node=party.toybox()
 var potato: String=str(party.state.mayhem.potato)
 check(box.held_prop("1")==potato,"Hot Potato starts in a player's actual hands")
 var bot: Node3D=party._bots.actors.values()[0]
 bot.position=human.position+Vector3(0,0,-20)
 human.set_meta("party_shot_aim",Vector3(0,.15,-1).normalized())
 module.action("1","use")
 var state: Dictionary=box.prop_state(potato)
 var start: Vector3=module._prop_at(state)
 var body: RigidBody3D=box.body(potato)
 check(box.held_prop("1")=="" and body.linear_velocity.length()>8,"Use throws the ticking RigidBody with real velocity")
 for _i in 16: step();await physics_frame
 var travelled: float=body.global_position.distance_to(start)
 check(travelled>2,"Thrown potato travels through the physical arena")
 # Bring the recipient into its physical flight path; the next swept catch
 # transfers the same body instead of minting an inventory-only potato.
 bot.position=body.global_position-Vector3.UP*1.1
 human.position=Vector3(-975,65.2,-430)
 party.state.elapsed=maxf(float(party.state.elapsed),.8);step()
 check(box.held_prop(str(bot.name))==potato,"Thrown potato can be caught and passed between players")
 party.state.elapsed=float(party.state.mayhem.fuse)+.01;module.tick(.016,party._riders())
 check(int(party.state.roster[str(bot.name)].hits)==1 and int(party.state.roster["1"].points)>=2,"Potato burst bonks its holder and rewards escaping the blast")
 check(box.prop_state(potato).is_empty() and str(party.state.mayhem.potato)=="","Burst removes the physical prop and clears held references")
 party.state.elapsed+=1;module.tick(.016,party._riders())
 check(str(party.state.mayhem.potato)!="" and int(party.state.mayhem.cycle)==1,"Short repeated heats immediately put a fresh potato into play")
 await begin("delivery_disaster",2);playing();step();box=party.toybox()
 var parcel: String=str(party.state.mayhem.parcels.keys()[0])
 var at: Vector3=module._prop_at(box.prop_state(parcel));human.position=at-Vector3(.7,1.1,0)
 check(box.grab_prop("1",parcel),"Delivery uses a real grabbable parcel")
 human.position=module.delivery_goal("1")+Vector3.UP*.2
 box.tick(.016,party._riders());module.tick(.016,party._riders())
 check(int(party.state.roster["1"].deliveries)==1 and int(party.state.roster["1"].points)==3,"Carrying cargo into the matching bay awards exactly one delivery")
 module.tick(.016,party._riders())
 check(int(party.state.roster["1"].points)==3 and box.held_prop("1")=="","Delivered parcels cannot score twice and release their carrier")
 var center: Vector2=module.center()
 var fragile: RigidBody3D=box.spawn_prop("mayhem_impact_test","parcel",Vector3(center.x,module.floor_y()+4,center.y),{"fragile":true,"durability":12.0,"mass":2.0,"size":Vector3(.8,.8,.8)})
 fragile.linear_velocity=Vector3(0,-45,0)
 for _i in 30: step();await physics_frame
 state=box.prop_state("mayhem_impact_test")
 print("PARTY_MAYHEM_IMPACT at=",fragile.position," velocity=",fragile.linear_velocity," freeze=",fragile.freeze," contacts=",fragile.get_contact_count()," state=",state)
 check(bool(state.get("broken",false)) or float(state.get("damage",0))>0,"Hard floor impacts physically damage fragile cargo")
 await begin("cart_race",2);playing();party._prepare()
 var row: Dictionary=party.state.roster["1"]
 var points: Array=module.cart_points()
 check(human.mode=="longboard" and human.party_stats.speed==17.5,"Shopping cart uses balanced real rolling physics")
 check(is_instance_valid(human.visual.find_child("PartyShoppingCart",true,false)),"Borrowed board is replaced by a distinct wire shopping-cart mesh")
 human.position=points[0];row.last=[];module.tick(.016,party._riders())
 check(int(row.ring)==1,"First cart gate collects in forward order")
 var target: Vector3=points[1]
 human.position=target+Vector3.RIGHT*30;row.last=[target.x-30,target.y,target.z];module.tick(.016,party._riders())
 check(int(row.ring)==1,"Cart teleport cannot sweep through checkpoints")
 human.position=target;row.last=[];module.tick(.016,party._riders())
 check(int(row.ring)==2,"Cart collection resumes from a legitimate contact after rebasing")
 var speed: float=party.drive_config(human,human.MODES.longboard).speed
 module.action("1","use")
 check(float(row.boost)>0 and party.drive_config(human,human.MODES.longboard).speed>speed,"Cart turbo is a real, cooldown-limited speed boost")
 await begin("cart_race",2);playing()
 bot=party._bots.actors.values()[0]
 var bot_id:=str(bot.name);var start_at: Vector3=bot.position;var distance:=0.0
 human.position=Vector3(-920,150,-420)
 for frame in 60*65:
  var previous: Vector3=bot.position
  party._clock+=1.0/60;party.state.elapsed+=1.0/60
  bot._physics_process(1.0/60);module.tick(1.0/60,party._riders())
  distance+=previous.distance_to(bot.position)
  if frame%15==0: await physics_frame
  if float(party.state.roster[bot_id].finish)>=0: break
 print("PARTY_MAYHEM_CART_CPU gates=",party.state.roster[bot_id].ring," elapsed=",party.state.elapsed," distance=",distance," at=",bot.position)
 check(float(party.state.roster[bot_id].finish)>=0,"Normal CPU completes the physical downhill course")
 check(distance>300 and bot.position.distance_to(start_at)>250,"CPU cart travels the full downhill road with ordinary rider movement")
 party.stop_round();world.free();await process_frame
 print("PARTY_MAYHEM_RESULT failures=",failures)
 quit(failures)

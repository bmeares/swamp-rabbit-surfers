extends SceneTree
# ARCHIVED b93: drives race, crown_chase, cornhole, jetpack_race, rabbit_rally; see check_b93_round_flow
var FIXTURE
var failures:=0
var world: Node
var party: Node
func check(value: bool,label: String):
 print(("PASS " if value else "FAIL ")+label)
 if not value: failures+=1
func _initialize(): call_deferred("run")
func start(kind: String,config: Dictionary={}):
 party.stop_round()
 var c: Dictionary=config.duplicate(true)
 c.participants=[{"type":"human","id":"1"},{"type":"human","id":"2"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]
 check(party.start_round(kind,"unity",c),kind+" starts")
 party.state.phase="playing"; party._prepare()
func run():
 FIXTURE=load("res://../tools/party_bots_fixture.gd")
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 world=FIXTURE.World.new(); root.add_child(world); current_scene=world
 for i in 2:
  var rider=FIXTURE.Human.new(); rider.name=str(i+1); world.players.add_child(rider)
 party=load("res://party/competition.gd").new(); party.main=world; world.add_child(party); party.set_physics_process(false)
 var a: Node=world.players.get_node("1"); var b: Node=world.players.get_node("2")
 check("cornhole" not in party.CIRCUIT,"Cornhole removed from playable rotation")
 party.open_menu()
 var picker: OptionButton=party.panel.find_child("GameChoice",true,false)
 check(party.CIRCUIT[picker.selected]=="crown_chase","recommended lobby shows the actual Crown Chase opening stage")
 check(party.panel.find_children("*","Label",true,false).any(func(label): return "Home Run Derby" in label.text and "Sky Treasure" in label.text),"recommended lobby describes the rebuilt playlist")
 party._close_menu()
 for course in party.COURSES:
  party.stop_round()
  check(party.start_round("race",course,{"participants":[{"type":"human","id":"1"},{"type":"human","id":"2"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]}),"bike "+course)
  var to_gate: Vector3=(party.rings[0]-a.global_position).normalized()
  check((-a.global_basis.z).dot(to_gate)>.7,"first bike gate ahead on "+course)
  check(party._world.get_node_or_null("RaceRoute")!=null,"connected route for "+course)
 start("rabbit_rally")
 var rally: RefCounted=party._game_module()
 check(party.state.remaining==240,"rally allows four minutes")
 check(party.rings.size()==24 and party.stations.size()==6,"rally has 24 physical gates and six item baskets")
 check((-a.global_basis.z).dot((party.rings[0]-a.global_position).normalized())>.7,"first rally gate ahead")
 var row: Dictionary=party.state.roster["1"]
 for gate in range(24*3):
  a.global_position=party.rings[gate%24]+Vector3.UP*1.2; row.last=[]
  rally.tick(.05,party._riders())
 check(row.ring==72 and row.finish>=0,"three ordered laps finish")
 var held: Dictionary=party.state.roster["2"]
 held.item="tailwind"; held.ready=0
 party._action("2","use")
 check(held.item=="" and held.boost>0,"rally item uses host-owned speed boost")
 start("baseball")
 var derby: RefCounted=party._game_module()
 row=party.state.roster["1"]
 check(derby.balls.size()==2,"each batter has a simultaneous pitch")
 for index in 12:
  party.state.elapsed=index*5.0+derby._pitch_time(index)
  derby.tick(.01,party._riders())
  party._action("1","use"); party._action("1","use")
 check(row.points==36 and row.best==140,"sweet spots score once per pitch")
 party.state.elapsed=60.1; derby.tick(.01,party._riders())
 check(derby.finished(),"derby ends after twelve pitches")
 start("platform_climb")
 var bounce: RefCounted=party._game_module()
 check(bounce.pads.size()==5,"Bounce Brawl builds five real trampolines")
 a.global_position=Vector3(-950,bounce.floor_y+.8,-455); a.velocity=Vector3.DOWN
 bounce.tick(.016,party._riders())
 check(a.velocity.y>=18,"descending rider automatically super bounces")
 a.global_position.y=bounce.floor_y-10
 bounce.tick(.016,party._riders())
 check(a.global_position.y>bounce.floor_y and party.state.roster["1"].hits==1,"falling returns rider to action")
 a.global_position=Vector3(-950,bounce.floor_y+4,-455); a.rotation=Vector3.ZERO
 b.global_position=a.global_position+Vector3(0,0,-2)
 for d in party.state.roster.values(): d.shield=0; d.ready=0
 party._action("1","use"); party._projectile_tick(.08,party._riders())
 check(party.state.roster["1"].points==1,"airborne foam tags score")
 start("jetpack_race")
 var sky: RefCounted=party._game_module(); row=party.state.roster["1"]
 check(a.party_stats.get("flight_float",false),"Sky Treasure enables forgiving auto hover")
 check((-a.global_basis.z).dot((party.rings[0]-a.global_position).normalized())>.7,"first sky hoop ahead")
 a.global_position=party.rings[2]; row.last=[]; sky.tick(.016,party._riders())
 check(row.points==3 and row.collected.has(2),"gold treasure can be collected out of order")
 sky.tick(.016,party._riders())
 check(row.points==3,"hovering in hoop cannot farm points")
 for i in party.rings.size():
  a.global_position=party.rings[i]; row.last=[]; sky.tick(.016,party._riders())
 check(row.points==14 and row.collected.is_empty(),"complete set gives bonus and respawns treasure")
 check(not sky.finished(),"treasure is a score chase rather than a precision race")
 party.stop_round(); world.queue_free(); await process_frame
 print("B78_PARTY_RESULT failures=",failures)
 quit(failures)

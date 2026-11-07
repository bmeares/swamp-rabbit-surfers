extends "res://../tools/check_b85_racing_bots.gd"
class CityMain extends World:
 var wj: Dictionary={}
 var wildlife=null
 var econ: Dictionary={}
 func ground(xz: Vector2,under:=false,lift:=true,near_y:=NAN) -> Vector3:
  var world:=get_node_or_null("World")
  return Vector3(xz.x,world.ground_y(xz,under,lift,near_y),xz.y) if world else Vector3(xz.x,0,xz.y)
class Clock extends Node:
 signal changed
 var hour:=14.0
func setup(count: int):
 main=CityMain.new();main.name="Main";root.add_child(main);current_scene=main
 main.menus=load("res://ui/menus.gd").new();main.menus.main=main;main.add_child(main.menus);main.menus.set_process(false)
 main.env=Clock.new();main.add_child(main.env)
 main.coop=LocalViews.new();main.add_child(main.coop)
 for i in count:
  var actor=fixture.Human.new();actor.name="1";main.players.add_child(actor);actor.set_multiplayer_authority(1);actor.add_to_group("collide_focus")
 main.wj=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"));load("res://world/deck_clean.gd").clean(main.wj)
 var world=load("res://world/world_builder.gd").new();world.name="World";world.async_boot=true;world.party_boot=true;world.force_quality="Ultra";world.world_json=main.wj;world.stream_focus=Vector2(-947.5,-492.4)
 main.add_child(world);await world.build();world.set_process(false);world.set_physics_process(false)
 main.env=null # Atmosphere is irrelevant to this Dummy-renderer movement fixture.
 party=load("res://party/competition.gd").new();party.name="Party";party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 tags=load("res://party/participant_labels.gd").new();tags.party=party;party.add_child(tags);tags.set_process(false)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1)
 var world: Node=main.get_node("World");var courses: Array=["unity","downtown","falls"]
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--course="):courses=[arg.trim_prefix("--course=")]
 for course in courses:
  var start: Vector2=load("res://party/racing_routes.gd").start_xz(course)
  main.me().position=main.ground(start,course=="unity")+Vector3.UP
  world.terrain.stream(start);world.stream([start],32.0)
  for frame in 8:world._pump(32);world._stream_glbs([start],-1,-1,true);await physics_frame
  check(party.start_round("greenville_race",course,{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","vehicle":"bike","difficulty":"hard"}]}),"genuine city CPU starts "+course)
  freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze()
  var game: RefCounted=party._game_module();var bot: Node3D=party._bots.actors.values()[0];var id:=str(bot.name);var row: Dictionary=party.state.roster[id]
  main.me().position+=Vector3(20,0,20)
  for frame in 8:world.terrain.stream(Vector2(bot.position.x,bot.position.z));world.update_colliders([bot.position]);await physics_frame
  var steps:=0
  while steps<240*60 and row.finish<0:
   party._bots._physics_process(1.0/60);bot._physics_process(1.0/60);party._physics_process(1.0/60);steps+=1
   if steps%10==0:
    var xz:=Vector2(bot.position.x,bot.position.z)
    world.stream([xz],16);world._pump(16);world._stream_glbs([xz],-1,-1,true);world.terrain.stream(xz);world.update_colliders([bot.position]);await physics_frame
   if steps%600==0:print("CITY_CPU_TRACE ",course," t=",party.state.elapsed," ring=",row.ring," recoveries=",row.race.recoveries," at=",bot.position)
  check(row.finish>=0,"ordinary CPU drives two complete laps on genuine Greenville collision "+course)
  print("RACING85_CITY_CPU ",course," finish=",row.finish," recoveries=",row.race.recoveries," ring=",row.ring)
  party.stop_round();await frames(2)
 await clear();print("RACING85_CITY_CPU_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

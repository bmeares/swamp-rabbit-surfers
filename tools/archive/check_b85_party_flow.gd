extends "res://../tools/check_b81_party_ui.gd"
# ARCHIVED b93: tests removed 2.54-era flows (CircuitFormat/Ride OptionButtons replaced by format cards and the vehicle carousel in 2.59.0; Bounce Blasters foam darts and party._projectile_tick removed for Bounce Bump); see check_b91_lobby, check_b85_couch_ui, check_b93_cup_lifecycle, check_b93_cup_kart, check_b88_bounce_bump, check_b93_party_night
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 await setup(2)
 var config: Dictionary=party.normalized_config({"format":"racing"})
 check(config.format=="racing" and config.playlist.size()==3 and config.items and config.arena_camera=="split","racing is a separate three-course competition")
 var panel: Control=party.open_menu();await frames()
 var selector: OptionButton=panel.find_child("CircuitFormat",true,false)
 check(selector.item_count==3 and selector.get_item_text(0).begins_with("Party Games") and selector.get_item_text(1).begins_with("Greenville Cup"),"three clear controller-selectable formats")
 check(panel.find_child("CupSeason",true,false)==null,"seasons have no menu control")
 selector.select(1);selector.item_selected.emit(1);await frames()
 var cards=panel.get_meta("participant_cards")
 cards.edit(0);await frames()
 var ride: OptionButton=cards.editor.find_child("Ride",true,false)
 check(ride!=null and ride.item_count==9,"every racing rider can choose nine vehicles")
 if ride:
  ride.select(cards.VEHICLES.find("bmx"));ride.item_selected.emit(ride.selected)
  cards.editor.find_child("ApplyParticipant",true,false).pressed.emit();await frames()
  check(cards.cards[0].vehicle=="bmx","vehicle choice survives the participant editor")
 party._close_menu()
 for kind in ["platform_climb","greenville_race"]:
  var settings: Dictionary={"format":"practice","participants":[{"type":"human","id":"1","vehicle":"bmx"},{"type":"human","id":"local2","vehicle":"skates"}]}
  check(party.start_round(kind,"unity",settings),kind+" starts")
  party._prepare();await frames()
  var module: RefCounted=party._game_module()
  check(module!=null and not module.camera_points().is_empty(),kind+" builds actual arena and camera targets")
  party.state.phase="playing";party.state.elapsed=10;party._clock=10
  if kind=="platform_climb":
   check(module.pads.size()==7 and main.me().air_hops_max==3,"Bounce Blasters has seven trampolines and three air hops")
   party.state.roster["1"].ready=0
   party._action("1","use")
   check(party.projectiles.size()==1 and main.me().get_node_or_null("PartyToy")!=null,"a real foam shot has a detailed recoil weapon")
   party.projectiles.clear()
   var shooter: CharacterBody3D=main.me();var target: CharacterBody3D=main.players.get_node("local2")
   shooter.global_position=Vector3(-950,module.floor_y+8,-455);target.global_position=shooter.global_position+Vector3.RIGHT*3
   party.state.roster["local2"].shield=0
   party.projectiles.append({"owner":"1","at":shooter.global_position+Vector3.UP,"vel":Vector3.RIGHT*27,"life":2.0,"weapon":"foam","airborne":true})
   party._projectile_tick(.15,party._riders())
   check(party.state.roster["1"].points==2 and party.state.roster["local2"].hits==1,"a swept airborne dart awards two team points and one tag")
   party.state.roster["local2"].shield=0;party.state.roster["local2"].team=party.team_of("1")
   party.projectiles.append({"owner":"1","at":shooter.global_position+Vector3.UP,"vel":Vector3.RIGHT*27,"life":2.0,"weapon":"foam","airborne":true})
   party._projectile_tick(.15,party._riders())
   check(party.state.roster["1"].points==2,"teammates cannot farm tags by shooting one another")
   party.projectiles.clear()
   party.state.roster["1"].points=9
   check(module.team_score(party.team_of("1"))==9,"air tags contribute to the team objective")
  else:
   check(main.me().party_stats.racing and main.me().party_stats.race_vehicle=="bmx","selected vehicle supplies racing physics")
   check(party.rider_status(main.me())!="0 tags · Foam","racing HUD uses lap/place/item guidance")
  party.stop_round();await frames()
 var first: Dictionary=load("res://party/round_atmosphere.gd").look_for(1,"soccer")
 var second: Dictionary=load("res://party/round_atmosphere.gd").look_for(2,"soccer")
 check(first.season!=second.season and first.hour!=second.hour,"match atmosphere changes without a preference")
 main.queue_free();await frames(4)
 print("PARTY85_FLOW ",checks," checks ",failures," failures")
 quit(1 if failures else 0)

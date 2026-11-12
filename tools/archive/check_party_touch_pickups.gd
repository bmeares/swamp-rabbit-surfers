extends "res://../tools/check_party.gd"
# ARCHIVED b93: hub stations and jetpack_battle are gone; see check_b93_touch_kinds
const FREE_FIXTURE=preload("res://../tools/check_freeplay_toys.gd")
class TestParty extends "res://party/competition.gd":
 var host_owned:=true
 func _authority() -> bool: return host_owned
class TestToys extends "res://party/freeplay_toys.gd":
 var host_owned:=true
 func _authority() -> bool: return host_owned
class Modal extends Node:
 func blocks_gameplay() -> bool: return true
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var world:=World.new(); root.add_child(world)
 var rider:=Rider.new(); rider.name="1"; world.players.add_child(rider)
 var party:=TestParty.new(); party.main=world; world.add_child(party); party.set_physics_process(false)
 var seats: Array=[]
 for _i in 6: seats.append({"type":"open"})
 for kind in ["shootout","jetpack_battle"]:
  party.start_round(kind,"unity",{"participants":seats})
  var paint: Dictionary=party.stations.filter(func(s): return s.kind=="paint")[0]
  var foam: Dictionary=party.stations.filter(func(s): return s.kind=="foam")[0]
  var row: Dictionary=party.state.roster["1"]
  rider.position=paint.at
  party._weapon_pickup_tick(party._riders(),.1)
  ok(row.weapon=="foam",kind+" countdown does not collect weapons")
  party.state.phase="playing"
  party.host_owned=false
  party._weapon_pickup_tick(party._riders(),.1)
  ok(row.weapon=="foam",kind+" client cannot award itself a weapon")
  party.host_owned=true
  paused=true
  party._weapon_pickup_tick(party._riders(),.1)
  paused=false
  ok(row.weapon=="foam",kind+" paused round does not collect weapons")
  rider.mode="bike" if kind=="shootout" else "jetpack"
  rider.speed=7.0
  var stats: Dictionary=rider.party_stats.duplicate()
  party._weapon_pickup_tick(party._riders(),.1)
  ok(row.weapon=="paint" and rider.speed==7.0 and rider.party_stats==stats and rider.mode==("bike" if kind=="shootout" else "jetpack"),kind+" touch equips weapon and preserves movement")
  party._station_prompts()
  ok(not paint.tag.badge.visible and paint.tag.verb_label.text=="Touch to collect",kind+" weapon hint has no interaction button")
  row.item="bubble"
  party._clock+=2.0
  row.weapon="pickleball"
  party._weapon_pickup_tick(party._riders(),.1)
  ok(row.weapon=="pickleball" and row.item=="bubble",kind+" continued rack contact preserves current weapon and held consumable")
  rider.position=paint.at+Vector3.UP*3
  party._weapon_pickup_tick(party._riders(),.1)
  rider.position=paint.at
  party._weapon_pickup_tick(party._riders(),.1)
  ok(row.weapon=="paint",kind+" leaving and reentering rack collects again")
  party._clock+=2.0
  rider.position=foam.at+Vector3.UP*3
  party._weapon_positions["1"]=foam.at-Vector3.UP*3
  party._weapon_contacts["1"]=[]
  party._weapon_pickup_tick(party._riders(),.2)
  ok(row.weapon=="foam",kind+" swept contact collects between frames")
  row.weapon="paint"; row.pickup=party._clock+1
  rider.position=foam.at; party._weapon_positions["1"]=foam.at; party._weapon_contacts["1"]=[]
  party._weapon_pickup_tick(party._riders(),.1)
  party._clock+=2
  party._weapon_pickup_tick(party._riders(),.1)
  ok(row.weapon=="paint",kind+" cooldown entry cannot trigger a delayed swap while stationary")
  party._weapon_contacts["1"]=[]; party._weapon_positions["1"]=foam.at+Vector3.UP*30
  party._weapon_pickup_tick(party._riders(),.1)
  ok(row.weapon=="paint",kind+" correction segment does not collect")
  if kind=="jetpack_battle":
   var module=party._game_module()
   party.host_owned=false
   module.prepare_rider(rider,row)
   row.weapon="pickleball"
   module.prepare_rider(rider,row)
   ok(rider.get_node("PartyToy").get_meta("weapon")=="pickleball","peer jetpack toy mesh follows synchronized weapon")
   party.host_owned=true
  else:
   var vehicle: Dictionary=party.stations.filter(func(s): return s.kind=="ride")[0]
   rider.position=vehicle.at; party._weapon_positions["1"]=rider.position
   party._weapon_pickup_tick(party._riders(),.1)
   ok(rider.mode=="bike","touching a vehicle station does not mount it")
  party.stop_round()
 var host:=FREE_FIXTURE.Host.new(); root.add_child(host)
 var a:=FREE_FIXTURE.Rider.new(); a.name="1"; host.players.add_child(a)
 var toys:=TestToys.new(); toys.main=host; host.add_child(toys); toys.set_physics_process(false); toys._build()
 a.position=toys.stations[1].at
 toys.host_owned=false; toys._touch_pickups(toys._riders(),.1)
 ok(toys.inventory.is_empty(),"Free Play client cannot award a weapon")
 toys.host_owned=true
 paused=true; toys._touch_pickups(toys._riders(),.1); paused=false
 ok(toys.inventory.is_empty(),"paused Free Play cannot collect")
 var original_controller: Node=root.get_node_or_null("ControllerUI")
 if original_controller: root.remove_child(original_controller)
 var modal:=Modal.new(); modal.name="ControllerUI"; root.add_child(modal)
 toys._touch_pickups(toys._riders(),.1)
 ok(toys.inventory.is_empty(),"local modal blocks Free Play touch pickup")
 root.remove_child(modal); modal.free()
 if original_controller: root.add_child(original_controller)
 a.position+=Vector3.UP*3; toys._touch_pickups(toys._riders(),.1)
 a.position=toys.stations[1].at; toys._touch_pickups(toys._riders(),.1)
 ok(toys.inventory["1"].weapon=="paint" and a.mode=="bike","Free Play touch equips paint and preserves vehicle")
 toys.inventory["1"].item="bubble"; toys.inventory["1"].weapon="foam"; toys.clock=5
 toys._touch_pickups(toys._riders(),.1)
 ok(toys.inventory["1"].weapon=="foam" and toys.inventory["1"].item=="bubble","Free Play stationary contact preserves weapon and consumable")
 a.position=toys.stations[2].at+Vector3.FORWARD*3
 toys.pickup_positions["1"]=toys.stations[2].at-Vector3.FORWARD*3
 toys._touch_pickups(toys._riders(),.2)
 ok(toys.inventory["1"].weapon=="pickleball" and toys.inventory["1"].item=="bubble","Free Play swept weapon contact preserves consumable")
 toys.weapon_contacts["1"]=[]; toys.weapon_cooldowns["1"]=toys.clock+1
 a.position=toys.stations[0].at; toys.pickup_positions["1"]=a.position
 toys._touch_pickups(toys._riders(),.1); toys.clock+=2; toys._touch_pickups(toys._riders(),.1)
 ok(toys.inventory["1"].weapon=="pickleball","Free Play cooldown entry cannot swap later while stationary")
 a.position=toys.stations[4].at; toys.pickup_positions["1"]=a.position
 toys._touch_pickups(toys._riders(),.1)
 ok(toys.inventory.has("1"),"touching return rack does not remove gear")
 toys._action("1","borrow")
 ok(not toys.inventory.has("1"),"return rack still requires deliberate action")
 host.free(); world.free()
 print("PARTY_TOUCH_PICKUPS failures=",fails)
 quit(1 if fails else 0)

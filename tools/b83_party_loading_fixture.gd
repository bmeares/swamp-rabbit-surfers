extends "res://../tools/b82_party_loading_fixture.gd"
class LocalCrew extends Node:
 var host: Node
 var members: Array=[]
 var restore_calls:=0
 func active() -> bool:return not members.is_empty()
 func effective_shared() -> bool:return true
 func set_party_view(_value: int):pass
 func riders() -> Array:return members.map(func(member):return member.rider)
 func restore_pending():
  restore_calls+=1
  var pending: Array=get_tree().get_meta("coop_pending",[]);get_tree().remove_meta("coop_pending")
  for entry in pending:
   var actor=load("res://../tools/party_bots_fixture.gd").Human.new();actor.name="Local%d" % int(entry.index);actor.coop_index=int(entry.index);add_child(actor);actor.set_physics_process(true)
   members.append({"index":entry.index,"rider":actor,"device":int(entry.index),"appearance":actor.appearance})
var graphics_samples: Array=[]
var graphics_late_pending:=false
func local_coop() -> Node:
 if coop==null:
  coop=LocalCrew.new();coop.host=self;add_child(coop)
 return coop
func _set_loading_stage(text: String):
 super._set_loading_stage(text)
 if text!="Preparing graphics" or not party_session:return
 var match_party:=competitive_party()
 var before: Dictionary=match_party.state.duplicate(true)
 var clock: float=match_party._clock
 var actor_count:=local_riders().size()
 var frozen: bool=local_riders().all(func(actor):return not actor.is_physics_processing() and actor.party_locked)
 var prepared: bool=match_party.preparing_round()
 var cover: bool=menus.has_node("LoadingProofCover") and begin_pending and get_viewport().disable_3d
 for index in 4:
  match_party._physics_process(30.0)
  match_party._action("1","use")
 var same_state: bool=before==match_party.state and clock==match_party._clock
 graphics_samples.append({"prepared":prepared,"same_state":same_state,"frozen":frozen,"cover":cover,"count":actor_count,"round":int(match_party.state.get("round",-1)),"elapsed":float(match_party.state.get("elapsed",-1)),"countdown":float(match_party.state.get("countdown",-1)),"roster":match_party.state.get("roster",{}).size(),"event_world":is_instance_valid(match_party._world),"audio_silent":not match_party.get_node("PartyAudio").is_processing()})
 if graphics_late_pending:get_tree().set_meta("coop_pending",[{"index":6}])

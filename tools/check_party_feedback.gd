extends SceneTree
# Loaded in run(), not preloaded: participant_labels -> profiles -> player.gd uses the ControllerUI autoload
# (docs/TEST-SUITE.md "compile-time preload trap").
var LABELS: GDScript
var VICTORY: GDScript
var checks:=0
var failures:=0
class RiderStub extends Node3D:
 var visual: Node3D
 var coop_index:=0  # player.gd field read by first_person_visual.head_layer (label owner layer)
class PartyStub extends Node3D:
 var state: Dictionary={}
 var main: Node
 var actors: Dictionary={}
 var places: Array=[1,1,3]
 func _id(rider: Node) -> String: return str(rider.name)
 func _riders() -> Dictionary: return actors
 func _result_ranking() -> Array: return state.get("ranking",[])
 func _result_place(index: int) -> int: return places[index]
func ok(on: bool, detail: String):
 checks+=1
 if not on: failures+=1
 print("PARTY_FEEDBACK ","PASS " if on else "FAIL ",detail)
func _initialize(): call_deferred("run")
func run():
 LABELS=load("res://party/participant_labels.gd")
 VICTORY=load("res://party/victory_feedback.gd")
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var roster: Dictionary={"bot2":{"bot":true},"local2":{"bot":false},"1":{"bot":false},"bot4":{"bot":true},"remote":{"bot":false}}
 var identities: Dictionary=LABELS.identities(roster,["1","local2"])
 ok(identities["1"].text=="P1" and identities.local2.text=="P2" and identities.remote.text=="P3","human numbers follow local roster order despite interleaved CPUs")
 ok(identities.bot2.text=="CPU 1" and identities.bot4.text=="CPU 2" and identities.bot2.color==LABELS.CPU_COLOR,"CPUs have separate unique gray numbers")
 var party:=PartyStub.new()
 root.add_child(party)
 for id in roster:
  var rider:=RiderStub.new(); rider.name=id; party.add_child(rider); party.actors[id]=rider
  rider.visual=Node3D.new(); rider.add_child(rider.visual)
  var original:=Label3D.new(); original.name="CoopTag"; rider.add_child(original)
 var labels: Node3D=LABELS.new(); labels.party=party; party.add_child(labels); labels.set_process(false)
 var locals: Array=[party.actors["1"],party.actors.local2]
 labels.sync(roster,party.actors,locals)
 ok(labels.labels.size()==5 and labels.labels["1"].text=="P1","one readable participant label per active rider")
 ok(not party.actors["1"].get_node("CoopTag").visible,"original co-op tag hidden to prevent duplicates")
 party.actors["1"].position=Vector3(4,2,1)
 party.actors["1"].reset_physics_interpolation()
 labels.sync(roster,party.actors,locals)
 ok(labels.labels["1"].global_position==Vector3(4,4.1,1),"tag follows rider without changing rider transform")
 ok(labels.labels["1"].physics_interpolation_mode==Node.PHYSICS_INTERPOLATION_MODE_OFF,"tag uses rendered rider transform without applying interpolation twice")
 labels.sync({},party.actors,locals)
 ok(labels.labels.is_empty() and party.actors["1"].get_node("CoopTag").visible,"leaving Party releases labels and restores exploration tags")
 var victory: Node=VICTORY.new(); victory.party=party; party.add_child(victory); victory.set_process(false)
 party.state={"phase":"results","round":1,"ranking":["1","local2","remote"]}
 ok(victory.winners()==["1","local2"],"shared first place celebrates every winner")
 victory.celebrate(victory.winners(),party.actors,false,false)
 ok(victory._poses.size()==2 and not party.actors["1"].visual.visible,"winner gets short visual-only hop/wave")
 for pose in victory._poses: pose._process(0.55)
 ok(victory._poses[0].rotation!=victory._poses[1].rotation,"winners use distinct bounded celebration patterns")
 for pose in victory._poses: pose._process(3.0)
 ok(party.actors["1"].visual.visible and party.actors.local2.visual.visible,"expired victory poses restore both original visuals")
 ok(victory._badges.size()==2 and victory._bits.multimesh.instance_count==24,"round has winner badges and one bounded 24-piece confetti draw")
 victory._round=1
 victory._process(0.5)
 ok(party.actors["1"].position==Vector3(4,2,1),"celebration leaves gameplay transforms untouched")
 var bits: MultiMeshInstance3D=victory._bits
 victory._process(0.1)
 ok(victory._bits==bits,"duplicate held result snapshots do not restart celebration")
 victory._process(3.0)
 ok(not is_instance_valid(victory._bits) and victory._badges.size()==2,"confetti expires while winner remains readable")
 victory.celebrate(["1"],party.actors,true,false)
 ok(victory._bits.multimesh.instance_count==VICTORY.MAX_CONFETTI and victory._badges["1"].text.contains("CHAMPION"),"cup finale has distinct champion badge and capped 48-piece burst")
 victory.celebrate(["1"],party.actors,true,true)
 ok(party.actors["1"].visual.visible,"reduced motion restores original rider visual")
 ok(not is_instance_valid(victory._bits) and victory._badges.size()==1,"reduced motion keeps a static badge with no moving confetti")
 party.state={}
 victory._process(0.1)
 ok(victory._badges.is_empty(),"leaving results frees every presentation node")
 var audio: Node=root.get_node("Audio")
 for event in ["party_round","party_cup"]:
  ok(audio.VARIANTS[event]==3,"three original fanfare variations registered: "+event)
  for i in range(1,4):
   var key: String="%s_%d"%[event,i]
   var stream: AudioStream=audio.stream(key)
   ok(stream!=null and stream.get_length()<3.0 and not stream.loop,"short non-looping variant loads: "+key)
   var voice: Node=audio.play_event(key)
   ok(voice!=null and voice.bus=="SFX" and voice.volume_db<=0,"variant uses existing Effects voice pool: "+key)
 ok(audio.voices().total<=audio.MAX_VOICES,"fanfare variants keep existing voice cap")
 party.free()
 print("PARTY_FEEDBACK_CHECK ","PASS" if failures==0 else "FAIL"," ",checks," checks")
 quit(0 if failures==0 else 1)

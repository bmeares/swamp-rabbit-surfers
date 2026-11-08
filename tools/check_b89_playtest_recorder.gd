extends SceneTree
class Rider extends Node3D:
 var coop_index:=0
 var velocity:=Vector3.ZERO
 var knock_t:=0.0
class Crew extends Node:
 var riders: Array=[]
 func local_riders() -> Array:return riders
class Party extends Node:
 var main: Node
 var state: Dictionary={"round":4,"kind":"soccer","course":"unity","phase":"playing","config":{"format":"practice"},"roster":{},"event_metrics":[1,0]}
 func _id(rider: Node) -> String:return str(rider.name)

var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("B89_RECORDER ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var party:=Party.new();root.add_child(party)
 var crew:=Crew.new();party.add_child(crew);party.main=crew
 for index in [0,2,3]:
  var rider:=Rider.new();rider.coop_index=index;rider.name="Private_Name_%d"%index;crew.add_child(rider);crew.riders.append(rider)
  party.state.roster[str(rider.name)]={"name":"Sensitive profile","shield":0,"device":57,"address":"192.0.2.17"}
 var recorder: Node=load("res://party/playtest_recorder.gd").new();recorder.party=party;recorder.set_process(false);party.add_child(recorder)
 var opted_in: bool="--party-playtest" in OS.get_cmdline_user_args()
 if not opted_in:
  recorder._process(.25);recorder.choice("rematch")
  check(recorder._file==null and recorder._seats.is_empty(),"without explicit opt-in no file or observations are created")
 else:
  check(recorder._file!=null,"explicit opt-in opens only a local user file")
  var path: String=recorder._file.get_path_absolute()
  recorder._process(.25)
  crew.riders.remove_at(1);recorder._process(.25)
  check(recorder._seats.keys()==["1","2","3"] and is_equal_approx(recorder._seats["2"].playing,.25) and is_equal_approx(recorder._seats["3"].playing,.5),"middle-seat departure cannot merge or renumber remaining seat samples")
  party.state.phase="results";recorder._process(.016);recorder.choice("rematch")
  recorder.free()
  var text:=FileAccess.get_file_as_string(path)
  check(not "Private_Name" in text and not "Sensitive" in text and not "192.0.2.17" in text and not '"device"' in text and not '"roster"' in text,"log excludes names, controller identifiers, addresses and roster data")
  var events: Array=[]
  for line in text.split("\n",false):events.append(JSON.parse_string(line))
  check(events.all(func(row):return row is Dictionary) and events.any(func(row):return row.get("event")=="result") and events.any(func(row):return row.get("event")=="choice" and row.get("action")=="rematch") and events[-1].event=="end","local log closes with readable result, choice and end records")
 party.queue_free();await process_frame
 print("B89_RECORDER_RESULT checks=",checks," failures=",failures)
 quit(1 if failures else 0)

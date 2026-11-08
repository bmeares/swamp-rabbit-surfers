extends Node
# Opt-in, local-only observations for a real party night. No names, saves,
# controller identifiers or network addresses are written or transmitted.
var party: Node
var _file: FileAccess
var _round:=-1
var _phase:=""
var _sample:=0.0
var _seats: Dictionary={}
var _elapsed:=0.0

func _ready():
 if "--party-playtest" not in OS.get_cmdline_user_args():set_process(false);return
 var path: String="user://party-playtest-%s.jsonl" % Time.get_datetime_string_from_system().replace(":","-")
 _file=FileAccess.open(path,FileAccess.WRITE)
 if _file==null:set_process(false);return
 print("PARTY_PLAYTEST ",ProjectSettings.globalize_path(path))
 _write({"event":"session","version":ProjectSettings.get_setting("application/config/version",""),"schema":1})

func _write(value: Dictionary):
 if _file==null:return
 value["seconds"]=snappedf(Time.get_ticks_msec()/1000.0,.01)
 _file.store_line(JSON.stringify(value));_file.flush()

func choice(action: String):
 if _file!=null:_write({"event":"choice","round":_round,"action":action})

func _process(dt: float):
 if _file==null or not is_instance_valid(party) or party.state.is_empty():return
 var state: Dictionary=party.state
 if state.config.get("warmup",false):return
 var round_id:=int(state.round)
 if round_id!=_round:
  _round=round_id;_phase="";_seats.clear();_elapsed=0;_sample=0
  _write({"event":"round","round":_round,"kind":state.kind,"course":state.course,"format":state.config.get("format","practice"),"humans":party.main.local_riders().size()})
 if str(state.phase)!=_phase:
  _phase=str(state.phase)
  _write({"event":"phase","round":_round,"phase":_phase})
  if _phase=="results":_write({"event":"result","round":_round,"playing_seconds":snappedf(_elapsed,.1),"seats":_seats.duplicate(true),"team_metrics":state.get("event_metrics",[])})
 if _phase!="playing" or get_tree().paused or state.get("circuit_paused",false):return
 _elapsed+=dt;_sample+=dt
 if _sample<.25:return
 var window:=_sample;_sample=0
 var riders: Array=party.main.local_riders()
 for index in riders.size():
  var rider: Node3D=riders[index]
  var id: String=party._id(rider)
  var row: Dictionary=state.roster.get(id,{})
  if row.is_empty():continue
  var seat_number:=clampi(int(rider.get("coop_index")),1,6)
  var seat: Dictionary=_seats.get_or_add(str(seat_number),{"playing":0.0,"stationary":0.0,"knocked":0.0,"protected":0.0})
  seat.playing=snappedf(float(seat.playing)+window,.001)
  if rider.velocity.length_squared()<.25:seat.stationary=snappedf(float(seat.stationary)+window,.001)
  if float(rider.get("knock_t"))>0 or row.get("eliminated",false):seat.knocked=snappedf(float(seat.knocked)+window,.001)
  if float(row.get("shield",0))>0:seat.protected=snappedf(float(seat.protected)+window,.001)

func _exit_tree():
 if _file!=null:_write({"event":"end"});_file.close();_file=null

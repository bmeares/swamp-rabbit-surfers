extends "res://party/bat_chaos.gd"
# Test-only observation around the unchanged authoritative implementation.
# The optional ack mode reproduces the former send policy on matched sources.
var observations: Array=[]
func _send_shaft_packet(sample: Dictionary):
 if OS.get_environment("SRS_B89_SHAFT_DELIVERY")=="ack":
  var actor: Node3D=party._riders().get(str(party.multiplayer.get_unique_id()))
  var pose: Node=actor.get_node_or_null("PartyBatSwing") if is_instance_valid(actor) else null
  if pose and not pose._prediction.is_empty():return
 super._send_shaft_packet(sample)
func receive_owned_shaft(sender: int,round_id: int,heat: int,seq: int,phase_name: String,at: float,base: Vector3,tip: Vector3,root_at: Vector3,previous_at: float=-99.0) -> bool:
 var id:=str(sender);var row: Dictionary=party.state.roster.get(id,{})
 var now:=float(party.state.get("elapsed",0));var history:=_history_at(at,team_of(id),id)
 var previous: Dictionary=_owned_previous.get(id,{})
 var old: Array=[base,tip]
 if not previous.is_empty() and int(previous.seq)==seq and at-float(previous.at)<=.08 and absf(previous_at-float(previous.at))<.00001:old=[previous.base,previous.tip]
 var entry: Dictionary={"seq":seq,"at":at,"receipt_at":now,"previous_at":previous_at,"phase":at-float(row.get("swing_at",-99)),"admitted_seq":row.get("swing_seq",0),"prior_hit_swing":row.get("hit_swing",-1),"prior_sample_at":previous.get("at",-99),"contact_cooldown":now-float(_team_row(team_of(id)).get("last_contact",-99)),"root":_array(root_at),"base":_array(base),"tip":_array(tip)}
 if not history.is_empty():
  entry.bag=_array(history.bag);entry.history_root=_array(history.root);entry.root_error=root_at.distance_to(history.root)
  entry.root_bag_distance=root_at.distance_to(history.bag);entry.shaft_distance=_shaft_distance(history.bag,[base,tip],old)
 var count_before:=owned_sample_count;var hits_before:=int(row.get("bat_hits",0))
 var accepted:=super.receive_owned_shaft(sender,round_id,heat,seq,phase_name,at,base,tip,root_at,previous_at)
 entry.accepted=accepted;entry.new_sample=owned_sample_count>count_before;entry.scored=int(row.get("bat_hits",0))>hits_before
 observations.append(entry)
 return accepted

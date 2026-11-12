extends "res://../tools/check_party.gd"
# ARCHIVED b93: asserts the legacy thirteen-game circuit, race/bumper stages and sixteen-stage playlists; the four-event Party Games playlist is covered by check_b93_round_flow and check_greenville_cup.
func _initialize(): call_deferred("playlist_run")
func playlist_run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w := World.new()
 root.add_child(w)
 for index in 6:
  var rider := Rider.new()
  rider.name=str(index+1)
  if index>0: rider.coop_index=index+1
  w.players.add_child(rider)
 var party: Node=PARTY.new()
 party.main=w
 w.add_child(party)
 party.set_physics_process(false)
 var authored := [{"kind":"shootout","course":"falls"},{"kind":"race","course":"unity"},{"kind":"bumper","course":"downtown"}]
 ok(PARTY.normalized_config({"playlist":"bad"}).playlist.is_empty(),"wrong-type playlist rejected")
 ok(PARTY.normalized_config({"playlist":[{"kind":"oops","course":"unity"}]}).playlist.is_empty(),"unknown stages rejected")
 var long_list := []
 for index in 30: long_list.append(authored[0])
 ok(PARTY.normalized_config({"playlist":long_list}).playlist.size()==16,"playlist bounded to sixteen stages")
 var all_games: Array=[]
 for kind in PARTY.CIRCUIT: all_games.append({"kind":kind,"course":"falls"})
 ok(PARTY.normalized_config({"playlist":all_games}).playlist==all_games,"all thirteen games fit one authored custom cup")
 ok(party.start_round("race","falls",{"playlist":authored}) and party.state.kind=="shootout","playlist starts authored first game")
 ok(party.stations.all(func(st): return Vector2(st.at.x,st.at.z).distance_to(PARTY.SHOOTOUT_CENTER)<PARTY.SHOOTOUT_RADIUS),"all shootout stations remain within compact Unity Park footprint")
 var spawn_positions: Array=[]
 for id in party.state.roster:
  var rider: Node3D=party._riders()[id]
  spawn_positions.append(rider.global_position)
  ok(is_equal_approx(Vector2(rider.global_position.x,rider.global_position.z).distance_to(PARTY.SHOOTOUT_CENTER),PARTY.SHOOTOUT_RADIUS*0.55),"shootout spawn uses compact arena center "+id)
 var unique_spawns := {}
 for position in spawn_positions: unique_spawns[position]=true
 ok(unique_spawns.size()==6,"six distinct shootout spawn slots")
 party.state.phase="playing"
 var first: Node3D=party._riders()["1"]
 first.global_position=party._ground(PARTY.SHOOTOUT_CENTER+Vector2(PARTY.SHOOTOUT_RADIUS+11,0))
 party._physics_process(0.01)
 ok(Vector2(first.global_position.x,first.global_position.z).distance_to(PARTY.SHOOTOUT_CENTER)<PARTY.SHOOTOUT_RADIUS,"leaving shootout bounds returns rider to safe spawn")
 party._finish()
 ok(party.state.next_kind=="race" and party.state.scheduled_course=="unity" and party.state.next_in==4.0,"authored next stage opens vote within existing results")
 var token := int(party.state.round)
 var held := float(party.state.next_in)
 for id in party.state.roster: ok(party._cast_vote(id,"downtown",token,1),"actual local rider ballot "+id)
 ok(party.state.votes.size()==6 and party.state.next_in==held,"six ballots preserve result clock")
 ok(not party._cast_vote("spectator","falls",token,1),"spectator cannot vote")
 ok(not party._cast_vote("local2","falls",token,99),"remote sender cannot spoof local rider")
 ok(not party._cast_vote("1","falls",token-1,1),"old round packet rejected")
 ok(party._cast_vote("1","falls",token,1) and party.state.votes.size()==6,"ballot changes replace one vote")
 party._remove_rider("local6")
 ok(not party.state.votes.has("local6"),"departing ballot removed")
 party._physics_process(4.1)
 ok(party.state.kind=="race" and party.state.course=="downtown" and party.state.stage_number==2,"deadline resolves plurality and authored game")
 ok(not party._cast_vote("1","unity",token,1),"late ballot cannot change active stage")
 party.state.phase="playing"
 party._finish()
 party.advance_stage()
 ok(party.state.kind=="bumper" and party.state.course=="downtown","ordered third authored stage")
 party.state.phase="playing"
 party._finish()
 ok(party.state.cup_complete and party.state.stage_number==3,"custom length ends with final podium")
 ok(party.rematch() and party.state.kind=="shootout" and party.scores.is_empty(),"custom restart starts first stage and clears points")
 party.stop_round()
 party.start_round("race","falls",{"playlist":authored,"course_vote":false})
 party.state.phase="playing"
 party._finish()
 ok(not party.state.vote_open,"fixed playlist can disable voting")
 party.advance_stage()
 ok(party.state.course=="unity","disabled voting preserves authored course")
 var helper := preload("res://party/playlist.gd")
 ok(helper.winner({"a":"unity","b":"falls"},{"a":{},"b":{}},"unity")=="unity","scheduled course wins equal vote tie")
 ok(helper.winner({"a":"unity","b":"falls"},{"a":{},"b":{}},"downtown")=="falls","canonical order resolves remaining tie")
 party.stop_round()
 # Launch restoration reads only bounded validated settings and normalizes them again.
 var saved := party.SESSION_CONFIG.read_saved()
 ok(saved.config.playlist==authored and saved.config.course_vote==false,"last successfully started custom settings saved")
 var restored: Node=PARTY.new()
 restored.main=w
 w.add_child(restored)
 restored.set_physics_process(false)
 ok(restored._last_config.playlist==authored and not restored._last_config.course_vote,"new Party instance restores custom settings")
 for kind in PARTY.FAIRGROUND:
  ok(party.SESSION_CONFIG.write_saved(kind,"falls",PARTY.normalized_config({"playlist":all_games})),kind+" settings fit bounded saved-session file")
  var new_saved: Dictionary=party.SESSION_CONFIG.read_saved()
  ok(new_saved.get("kind","")==kind and new_saved.get("config",{}).get("playlist",[])==all_games,kind+" restores with all thirteen custom stages")
 var file := FileAccess.open(party.SESSION_CONFIG.PATH,FileAccess.WRITE)
 file.store_string('{"schema":1,"kind":"race","course":"unity","config":{"duration":[],"score_target":{},"playlist":"bad","build":"invalid"}}')
 file.close()
 var filtered := party.SESSION_CONFIG.read_saved()
 var normalized: Dictionary=PARTY.normalized_config(filtered.config)
 ok(normalized.duration==120 and normalized.score_target==3 and normalized.playlist.is_empty() and normalized.build=="balanced","malformed saved fields safely normalized")
 file=FileAccess.open(party.SESSION_CONFIG.PATH,FileAccess.WRITE)
 file.store_string('{"schema":[],"kind":"race","course":"unity","config":{}}')
 file.close()
 ok(party.SESSION_CONFIG.read_saved().is_empty(),"invalid saved schema rejected")
 file=FileAccess.open(party.SESSION_CONFIG.PATH,FileAccess.WRITE)
 file.store_string("x".repeat(9000))
 file.close()
 ok(party.SESSION_CONFIG.read_saved().is_empty(),"oversized settings rejected before parse")
 party.start_round("bumper")
 party.state.phase="playing"
 party._riders()["1"].global_position=PARTY.TOWER-Vector3.UP*1.7
 party._physics_process(0.01)
 ok(party.state.roster["1"].eliminated,"falling below raised bumper deck eliminates before rooftop furniture can catch rider")
 party.stop_round()
 print("PARTY PLAYLIST ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)

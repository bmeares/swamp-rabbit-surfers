extends "res://../tools/render_party_ui.gd"
# ARCHIVED b93: lays out the legacy HUD (14-round circuit, next ring race, CTF flag status) on render_party_ui.gd; see check_b93_cup_hud, check_b91_fort_hud, check_b88_soccer_ui
# Lightweight ten-game HUD/results geometry, including six human panes and readable backed cards.
func _initialize(): call_deferred("hud_run")
func hud_run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Fixture.new()
 root.add_child(host)
 host.menus=load("res://ui/menus.gd").new()
 var party:=PARTY.new()
 party.main=host
 host.add_child(party)
 party.set_physics_process(false)
 load("res://ui/input_prompts.gd").last_device="pad"
 var round_id:=0
 for human_count in [1,6]:
  for child in host.players.get_children(): child.free()
  for index in human_count:
   var rider:=Rider.new()
   rider.name=str(index+1)
   rider.coop_index=index+1 if index>0 else 0
   host.players.add_child(rider)
  for scale in ["Standard","Large","Larger"]:
   root.size=Vector2i(1280,800)
   load("res://ui/ui_size.gd").apply(root,scale)
   await settle()
   for kind in PARTY.CIRCUIT:
    round_id+=1
    var roster: Dictionary={}
    party.scores={}
    for index in 6:
     var id: String=str(index+1) if index==0 else "local%d"%(index+1) if index<human_count else "bot%d"%(index+1)
     roster[id]={"name":"Player %d"%(index+1) if index<human_count else "Juniper · CPU","bot":index>=human_count,"team":index%2,"ring":index,"points":index,"item":"bubble","weapon":"foam","eliminated":false,"finish":-1.0}
     party.scores[id]=6-index
    party.rings.resize(8)
    party.state={"kind":kind,"course":"falls","phase":"countdown","countdown":3.0,"remaining":60.0,"stage_number":1,"round":round_id,"config":party.normalized_config({"circuit_rounds":14}),"roster":roster,"ranking":roster.keys(),"next_kind":"race","next_in":4.0,"spectators":[],"vote_open":false,"team_game":{"scores":[2,1],"flags":[{"carrier":""},{"carrier":"1"}]}}
    for phase in ["countdown","playing","settled"]:
     party.state.phase="playing" if phase=="settled" else phase
     party.state.elapsed=5.0 if phase=="settled" else 0.0
     party._hud_text()
     await settle()
     party._hud_text()
     var area:=party.local_hud_area().grow(1)
     ok(area.encloses(party._play_card.get_global_rect()),"%s %s %dhuman %s match card fits"%[scale,kind,human_count,phase])
     ok(party._play_card.get_global_rect().grow(1).encloses(party._label.get_global_rect()),"warm card contains its personal status and button hints")
     ok(party._play_goal.text.find("%d")==-1,"objective is fully formatted")
     ok(party._play_card.get_global_rect().grow(1).encloses(party._play_controls.get_global_rect()),"controller glyphs fit their compact card")
     if phase=="settled": ok(not party._play_title.visible and not party._play_goal.visible and party._play_controls.visible,"introduction expires while button hints remain")
    party.state.phase="results"
    party._hud_text()
    party._show_result_controls()
    await settle()
    party._hud_text()
    ok(root.get_visible_rect().grow(1).encloses(party._result_card.get_global_rect()),"%s %s results card fits"%[scale,kind])
    if kind=="ctf": ok(party.rider_status(host.me()).contains("Bring flag to your end zone"),"flag carrier sees a clear return-home cue")
    party._results_scroll.free()
    party._results_scroll=null
    party._results_controls=null
 host.menus.free()
 host.free()
 print("PARTY_HUD_LAYOUT failures=",fails)
 quit(1 if fails else 0)

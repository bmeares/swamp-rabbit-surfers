extends "res://../tools/render_b54_party_ui.gd"
# ARCHIVED b93: b54 phone pill fixture for the ring-race / weapon-rack HUD (next_kind race) on render_b54_party_ui.gd; see check_b90_shared_pills, check_b93_touch_kinds
# Actual Co-op pill layout, six riders, physical phone bounds and ballot preview.
class PillHost extends Fixture:
 var coop: Node
 var cutscenes: Node
 var map: Control
 var content: Node
 var travel: Control
 var menu: Control
 var shop: Control
class FixtureParty extends "res://party/competition.gd":
 func _publish(): _hud_text() # State/UI fixture: no 3D stage preparation.
func _initialize(): call_deferred("pills_run")
func pills_run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
 if out=="": out="/tmp/srs-b54-party-pills"
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.mode=Window.MODE_WINDOWED
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 ok(load("res://ui/touch_controls.gd").wanted(),"phone pill fixture requires --touch")
 var host:=PillHost.new()
 host.name="Main"
 root.add_child(host)
 host.menus=load("res://ui/menus.gd").new()
 var party:=FixtureParty.new()
 party.main=host
 host.add_child(party)
 party.set_physics_process(false)
 capture_party=party
 host.coop=load("res://coop/coop.gd").new()
 host.coop.main=host
 host.add_child(host.coop)
 host.coop.set_process(false)
 host.coop.set_physics_process(false)
 host.coop._party_view=1
 var roster: Dictionary={}
 for i in range(1,7):
  var rider:=Rider.new()
  rider.name=str(i)
  rider.coop_index=i if i>1 else 0
  host.players.add_child(rider)
  roster[party._id(rider)]={"name":"Player %d" % i,"points":0,"weapon":"pickleball","eliminated":false,"ring":0,"item":""}
  if i>1: host.coop.members.append({"index":i,"device":75+i,"rider":rider,"note_t":0.0,"note":""})
 party.state={"kind":"shootout","course":"falls","phase":"playing","roster":roster,"config":PARTY.normalized_config({}),"countdown":3.0,"remaining":60,"round":1,"stage_number":1}
 for scale_name in ["Standard","Large","Larger"]:
  load("res://ui/ui_size.gd").apply(root,scale_name)
  for physical in [Vector2i(390,844),Vector2i(844,390)]:
   root.size=physical
   capture_size=physical
   await hold_viewport()
   party._hud_text()
   host.coop._tick_pills()
   await settle()
   host.coop._tick_pills()
   await settle()
   var transform: Transform2D=root.get_final_transform()
   var view:=Rect2(Vector2.ZERO,Vector2(physical))
   var pills: Control=host.coop._pills
   var hud: Rect2=transform*party._label.get_global_rect()
   var dp: float=party._party_dp()
   var insets: Array=load("res://ui/hud.gd").safe_insets(root)
   var bottom: float=(root.get_visible_rect().size.y-float(insets[3])-maxf(240.0,130*dp))*transform.y.length()
   ok(pills.get_child_count()==5 and party._label.text.contains("P1"),"six riders have five guest pills plus P1 HUD")
   ok(host.coop._pill_layer.visible and view.encloses(transform*pills.get_global_rect()),"actual shared pills fit physical %s %s" % [scale_name,physical])
   var previous: Array[Rect2]=[]
   for label: Label in pills.get_children():
    var bounds: Rect2=transform*label.get_global_rect()
    ok(label.get_theme_font_size("font_size")*transform.y.length()>=14,"guest score font remains physically readable")
    ok(view.encloses(bounds) and bounds.end.y<=bottom+1 and not bounds.intersects(hud),"guest score avoids P1 HUD and bottom thumb strip")
    for other: Rect2 in previous: ok(not bounds.intersects(other),"guest score rows do not overlap")
    previous.append(bounds)
   await capture("shared_pills_%s_%dx%d" % [scale_name,physical.x,physical.y])
 party.state.phase="results"
 party.state.next_kind="race"
 party.state.scheduled_course="downtown"
 party.state.vote_open=true
 party.state.votes={}
 party.state.next_in=4.0
 party.state.ranking=roster.keys()
 for id in roster: party.scores[id]=1
 party._show_result_controls()
 var event:=InputEventJoypadButton.new()
 event.device=77
 event.pressed=true
 event.button_index=JOY_BUTTON_DPAD_RIGHT
 party._input(event)
 party._refresh_vote_rows()
 party._hud_text()
 party._refresh_vote_rows()
 var vote: OptionButton=party._vote_rows["local2"]
 ok(vote.text.contains("Unity Park") and vote.text.contains("A to vote") and party.state.votes.is_empty(),"Dpad preview survives periodic refresh until confirmation")
 event.button_index=JOY_BUTTON_A
 party._input(event)
 party._refresh_vote_rows()
 ok(party.state.votes.get("local2","")=="unity" and not vote.text.contains("A to vote"),"A confirms preview and restores committed ballot text")
 host.coop._tick_pills()
 ok(not host.coop._pill_layer.visible,"results hide shared gameplay pills")
 host.coop.members.clear()
 host.menus.free()
 print("B54_PARTY_PILLS ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)

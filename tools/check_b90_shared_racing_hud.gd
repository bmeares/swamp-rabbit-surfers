extends "res://../tools/check_b81_party_ui.gd"
# Exercise the production renderer's model with six actual local participants.
var dashboard: Control
var evidence: Dictionary={"layouts":[],"checks":[]}
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.checks.append({"ok":ok,"label":label,"detail":str(detail) if not ok else ""})
 print("SHARED90_HUD ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func geometry_cases():
 var script:=load("res://party/racing_dashboard.gd")
 for size_value: Vector2 in [Vector2(1280,800),Vector2(1280,720),Vector2(960,540),Vector2(640,360),Vector2(390,844),Vector2(844,390)]:
  for count in range(2,7):
   var area:=Rect2(Vector2(17,23),size_value);var layout: Dictionary=script.shared_layout(area,count)
   var rectangles: Array=layout.cards.duplicate();rectangles.append_array([layout.map,layout.timer,layout.title])
   var valid: bool=layout.cards.size()==count
   for i in rectangles.size():
    valid=valid and area.encloses(rectangles[i])
    for j in range(i+1,rectangles.size()):valid=valid and not rectangles[i].intersects(rectangles[j])
   var readable:=true
   for card: Rect2 in layout.cards:
    var limit:=card.size.x-20
    for text in ["POPPER · HOP / GUARD","POPPER · GUARD ON","WRONG WAY","F · RETURN TO ROAD"]:
     readable=readable and ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x<=limit
    # These two independent readouts share a line inside each card.
    var lap_end:=10+ThemeDB.fallback_font.get_string_size("LAP 2/2",HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
    var hops_start:=card.size.x-50-ThemeDB.fallback_font.get_string_size("Space HOPS",HORIZONTAL_ALIGNMENT_LEFT,-1,11).x
    readable=readable and hops_start>=lap_end+3
   check(valid and readable,"%d seats at %s: disjoint cards/map/clock and readable urgent text"%[count,size_value],layout)
   evidence.layouts.append({"size":str(size_value),"seats":count,"valid":valid,"readable":readable})
func card(model: Dictionary,id: String) -> Dictionary:
 for entry: Dictionary in model.cards:
  if entry.id==id:return entry
 return {}
func state_cases():
 var game: RefCounted=party._game_module();var local: Array=dashboard.views()
 party.state.phase="playing";party.state.elapsed=20;party._clock=20;party.state.remaining=121
 var order: Array=party.state.roster.keys();var names: Array=["River","Clover","Moss","Fern","Reedy","Sunny"]
 for i in local.size():
  var id:=str(local[i].id);var row: Dictionary=party.state.roster[id];var actor: Node3D=local[i].rider
  row.name=names[i];row.race.place=6-i;row.race.lap_times=[31.0] if i%2 else [];row.item=["tailwind","bubble","confetti",""][i%4]
  row.finish=-1;row.shield=0;row.boost=0;row.race.feedback={};row.race.wrongway=0;row.race.offtrack=0;row.race.recovery_until=0
  actor.air_hops_max=1+i%3;actor.air_hops_used=i%2;actor.speed=4+i
  actor.position=game.at_distance(30)+Vector3(0,0,100+i*20)
 dashboard._process(0);dashboard.set_process(false)
 var before: Dictionary=party.state.duplicate(true);var model: Dictionary=dashboard.shared_model()
 var ownership: bool=model.cards.size()==6 and model.clock=="2:01"
 for i in local.size():
  var id:=str(local[i].id);var entry:=card(model,id)
  ownership=ownership and entry.number==i+1 and entry.name==names[i] and entry.place==6-i and entry.lap==1+i%2 and entry.item==["tailwind","bubble","confetti",""][i%4] and entry.hops=={"maximum":1+i%3,"remaining":1+i%3-i%2} and entry.color==party.COLORS[order.find(id)]
 check(ownership,"six cards consume their own authoritative rank/lap/item and rider hop budget",model.cards)
 check(party.state==before,"building Shared presentation never mutates the race ledger")
 check(model.map.racers.all(func(racer):return racer.own and racer.number==order.find(racer.id)+1),"all local map arrows keep their own visible participant numbers")
 # A real item use produces the same incoming query used by production UI.
 var sender: Node3D=local[0].rider;var target: Node3D=local[1].rider;var forward: Vector3=game.forward_at(30)
 sender.position=game.at_distance(30);sender.rotation.y=atan2(-forward.x,-forward.z);target.position=sender.position+forward*14
 party.state.roster[local[0].id].item="confetti";party.state.roster[local[0].id].ready=0
 game.action(local[0].id,"use")
 party.state.roster[local[2].id].race.wrongway=1.2
 party.state.roster[local[3].id].race.offtrack=2
 party.state.roster[local[4].id].finish=45
 model=dashboard.shared_model()
 check(party.state.racing.shots.size()==1 and str(card(model,local[1].id).notice.text)=="POPPER · HOP / GUARD" and str(card(model,local[0].id).notice.text).find("POPPER")<0,"real Trail Popper warns its threatened local rider without borrowing the sender's card")
 check(card(model,local[2].id).notice.text=="WRONG WAY" and "RETURN TO ROAD" in card(model,local[3].id).notice.text and "FINISHED" in card(model,local[4].id).notice.text,"different per-seat warnings and finish state coexist")
 party.state.roster[local[1].id].shield=2.5;model=dashboard.shared_model()
 check(card(model,local[1].id).notice.text=="POPPER · GUARD ON" and card(model,local[1].id).notice.urgent,"threatened rider's own live guard changes only their counterplay cue")
 var supply_count: int=game.supplies.size()
 for view: Dictionary in local:
  for i in supply_count:party.state.roster[view.id].race.pickup_ready[str(i)]=100
 party.state.roster[local[5].id].race.pickup_ready["0"]=0
 check(dashboard.shared_model().map.items.size()==1,"single common map shows supplies still collectable by seat six")
 party.state.roster[local[5].id].race.pickup_ready["0"]=100
 check(dashboard.shared_model().map.items.is_empty(),"common map hides supplies when every local seat is on cooldown")
 party.state.config.items=false
 check(dashboard.shared_model().map.items.is_empty(),"no-items rules remove common pickup diamonds")
 var source:=GDScript.new()
 source.source_code='extends "res://party/racing_dashboard.gd"\nvar shared_calls:=0\nvar view_calls:=0\nvar recap_calls:=0\nvar last_model: Dictionary={}\nfunc _shared(model: Dictionary):shared_calls+=1;last_model=model\nfunc _view(_view: Dictionary):view_calls+=1\nfunc _recap():recap_calls+=1\n'
 check(source.reload()==OK,"production drawing dispatch recorder compiles")
 var recorder: Control=source.new();recorder.party=party;root.add_child(recorder);recorder.set_process(false)
 recorder._draw()
 check(recorder.shared_calls==1 and recorder.view_calls==0 and recorder.last_model.cards.size()==6,"Shared renderer dispatches one common model rather than six full viewport dashboards")
 main.coop.set_party_view(0);recorder._draw()
 check(recorder.shared_calls==1 and recorder.view_calls==6 and recorder.shared_model().is_empty(),"separate views retain their original per-camera drawing path")
 main.coop.set_party_view(1);party.state.phase="results";recorder._draw()
 check(recorder.recap_calls==1 and recorder.shared_calls==1,"results retain the existing common Cup recap")
 check(not recorder.shared_view(local.slice(0,1)),"one rider retains their original dashboard even if Shared is selected")
 recorder.free()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 geometry_cases();fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var crew: Array=[]
 for actor in main.local_riders():crew.append({"type":"human","id":party._id(actor),"vehicle":"bmx"})
 check(party.start_round("greenville_race","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"actual six-local Shared Cup starts")
 freeze();dashboard=party._hud.get_node("RaceDashboard");dashboard.set_process(false);state_cases()
 await clear();evidence.check_count=checks;evidence.failures=failures
 var path:="res://../build/b90/cup/shared-hud-check.json"
 FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(evidence,"\t"))
 print("SHARED90_HUD_RESULT checks=",checks," failures=",failures);quit(int(failures>0))

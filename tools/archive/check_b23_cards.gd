extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 print("B23_CARDS ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
 host._offline();await process_frame;host.menus.hide_title();host.save.free_play=true
 host.SAVE="user://b23-cards-test.json"
 host.save.quests={};host.econ[1]=host.save
 var cards=host.get_node("InfoCards");cards.set_process(false);cards.state().history=[];cards.state().hidden=false
 cards.remember("test","Unity Park","A readable local story.");cards._process(.1)
 check(cards.panel.visible and cards.panel.size.x>100,"new card visible and laid out")
 cards._process(9);check(cards.dot.visible and not cards.panel.visible,"automatic minimize")
 cards.dot.pressed.emit();cards._process(.1);check(cards.panel.visible,"tap restores card")
 cards.dismiss();cards._process(.1);check(not cards.panel.visible and not cards.dot.visible and cards.state().history.size()==1,"dismiss preserves archive")
 cards.remember("test","Unity Park","A readable local story.");check(cards.current.is_empty(),"repeat discovery does not interrupt again")
 cards.state().hidden=true;cards.remember("test2","Cleveland Park","Flowers and gardens.");check(cards.current.is_empty() and cards.state().history.size()==2,"hidden cards still archived")
 cards.state().hidden=false;host.save.free_play=false;cards.remember("test3","West Greenville","Art and industry.");cards._process(.1);check(not cards.panel.visible and not cards.dot.visible,"story mission suppresses cards")
 cards.open_library();await process_frame
 check(host.lifestyle.panel!=null,"archive opens while in story")
 cards.read_entry(cards.state().history[0]);await process_frame
 check(host.lifestyle.panel!=null,"saved story retrievable")
 host.lifestyle.close_panel();await process_frame
 for size in [Vector2i(720,1280),Vector2i(1280,720),Vector2i(1280,800)]:
  root.size=size;await process_frame;cards.layout();await process_frame
  check(cards.panel.position.x>=0 and cards.panel.position.x+cards.panel.size.x<=root.get_visible_rect().size.x+1,"card fits "+str(size))
 host.save.mission_guidance_hidden=true;var guide=host.lifestyle.guide;guide._process(.3)
 check(not guide.panel.visible and not guide.dot.visible,"mission guidance can be hidden")
 host.save.mission_guidance_hidden=false;guide.minimized=true;guide.summary=host.content.mission_text();guide._process(.3)
 check(guide.dot.visible,"manual mission minimization retains retrieval dot")
 cards.persist();var saved=JSON.parse_string(FileAccess.get_file_as_string(host.SAVE));check(["test","test2","test3"].all(func(id):return saved.info_cards.history.any(func(entry):return entry.id==id)),"archive persisted per slot")
 DirAccess.remove_absolute(host.SAVE)
 quit(1 if failures else 0)

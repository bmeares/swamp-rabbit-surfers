extends "res://../tools/check_b81_party_ui.gd"
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 fixture=load("res://../tools/party_bots_fixture.gd")
 await setup(1)
 var profiles=load("res://party/profiles.gd")
 profiles.save("1","Original River",load("res://player/player.gd").normalize({}))
 party._last_config={};party.open_menu();await frames(4)
 var cards=party.panel.get_meta("participant_cards");var open_index:=-1;var cpu_index:=-1
 for index in cards.cards.size():
  if cards.cards[index].type=="open" and open_index<0:open_index=index
  if cards.cards[index].type=="bot" and cpu_index<0:cpu_index=index
 var before: Dictionary=profiles.read_saved().get("1",{}).duplicate(true)
 cards.edit(open_index);await frames(2);cards.editor.find_child("ApplyParticipant",true,false).pressed.emit();await frames(3)
 check(profiles.read_saved().get("1",{})==before,"Ready on an open seat cannot overwrite player one's saved name or costume")
 cards.edit(cpu_index);await frames(2);cards.editor.find_child("PlayerName",true,false).text="Coach Moss"
 var costume: OptionButton=cards.editor.find_child("CostumeChoice",true,false);costume.select(1);costume.item_selected.emit(1)
 cards.editor.find_child("ApplyParticipant",true,false).pressed.emit();await frames(3)
 var chosen: Dictionary=cards.cards[cpu_index].duplicate(true)
 party._close_menu();await frames(2);party._last_config={};party.open_menu();await frames(3)
 cards=party.panel.get_meta("participant_cards")
 var restored: Dictionary=cards.cards[cpu_index]
 check(restored.get("name","")=="Coach Moss" and restored.get("appearance",{})==chosen.appearance,"edited CPU name and costume survive closing and reopening setup")
 party._close_menu();cards=null;await frames(8);await clear();await frames(4)
 print("PROFILE_EDGES_RESULT checks=",checks," failures=",failures);quit(failures)

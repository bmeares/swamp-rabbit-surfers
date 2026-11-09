extends SceneTree
# Two real game processes through the room relay. Each uses isolated userdata.
var role := "host"
var folder := ""
var host: Node
var fails := 0
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--dir="): folder=arg.trim_prefix("--dir=")
 call_deferred("run")
func ok(condition: bool, label: String):
 print("LOBBY_ONLINE ",role," ","PASS " if condition else "FAIL ",label)
 if not condition: fails+=1
func until(test: Callable, seconds:=120) -> bool:
 var deadline:=Time.get_ticks_msec()+seconds*1000
 while not test.call():
  if Time.get_ticks_msec()>deadline: return false
  await process_frame
 return true
func mark(file: String): FileAccess.open(folder+"/"+file,FileAccess.WRITE).store_string("ready")
func files() -> Dictionary:
 var out: Dictionary={}
 for file in DirAccess.get_files_at("user://"):
  if file=="save.json" or file=="slots.json" or file.begins_with("slot_"): out[file]=FileAccess.get_file_as_bytes("user://"+file)
 return out
func run():
 load("res://world/env.gd").save_quality("Basic")
 host=load("res://main.tscn").instantiate()
 root.add_child(host)
 current_scene=host
 await process_frame
 var net: Node=root.get_node("Net")
 net.my_name="Lobby Host" if role=="host" else "Lobby Friend"
 var before: Dictionary=files()
 var save_before: Dictionary=host.save.duplicate(true)
 if role=="host":
  host.begin_party()
  var panel: Control=host.party.panel
  var online: Node=panel.find_child("OnlineFriends",true,false)
  ok(online!=null and not host.world_ready,"cold lobby exposes online invitation")
  var format: OptionButton=panel.find_child("CircuitFormat",true,false)
  format.selected=2; format.item_selected.emit(2)
  var picker: OptionButton=panel.find_child("GameChoice",true,false)
  picker.selected=host.party.CIRCUIT.find("baseball")
  picker.item_selected.emit(picker.selected)
  panel.find_child("AddCPU",true,false).pressed.emit()
  var relay: String=net.relay_url()
  OS.set_environment("SRS_RELAY_URL","ws://127.0.0.1:1/")
  panel.find_child("InviteOnline",true,false).pressed.emit()
  ok(await until(func(): return not is_instance_valid(online) or not online.busy),"unreachable relay finishes with an error")
  ok(is_instance_valid(online) and not net.online() and online.error!="" and not online.invite.disabled,"failed invitation preserves lobby and enables retry")
  OS.set_environment("SRS_RELAY_URL",relay)
  panel.find_child("InviteOnline",true,false).pressed.emit()
  ok(await until(func(): return not is_instance_valid(online) or not online.busy),"invitation finishes")
  ok(net.online() and net.room.length()==5,"room opens from cold lobby")
  ok(host.party_session,"host retains temporary Party session after invitation retry")
  ok(host.party.panel==panel and panel.visible and paused,"same lobby returns after world preparation")
  ok(host.party.CIRCUIT[picker.selected]=="baseball" and panel.get_meta("participant_cards").config().any(func(card): return card.type=="bot"),"game choice and CPU survive preparation")
  FileAccess.open(folder+"/code",FileAccess.WRITE).store_string(net.room)
  ok(await until(func(): return FileAccess.file_exists(folder+"/guest_lobby")),"friend reaches lobby")
  panel.get_meta("participant_cards").refresh()
  ok(panel.get_meta("participant_cards").cards.any(func(card): return card.get("name","")=="Lobby Friend"),"online friend's name appears in roster")
  panel.find_child("StartParty",true,false).pressed.emit()
  ok(await until(func(): return host.party.active() and not paused),"host starts chosen game")
  ok(host.party.state.kind=="baseball" and host.party.state.config.format=="practice","visual Practice choice launches the selected baseball event")
  ok(await until(func(): return FileAccess.file_exists(folder+"/guest_round")),"friend enters same round")
  host.to_title()
  ok(await until(func(): return FileAccess.file_exists(folder+"/guest_left")),"friend handles host departure")
 else:
  ok(await until(func(): return FileAccess.file_exists(folder+"/code")),"host publishes room code")
  net.join(FileAccess.get_file_as_string(folder+"/code"))
  ok(await until(func(): return host.me()!=null and is_instance_valid(host.party) and is_instance_valid(host.party.panel)),"guest joins waiting lobby")
  ok(host.party_session and paused,"guest uses temporary Party context")
  ok(host.party.panel.find_child("StartParty",true,false).disabled,"guest cannot start host's match")
  mark("guest_lobby")
  ok(await until(func(): return host.party.active()),"round replicates")
  ok(host.party.state.kind=="baseball" and not is_instance_valid(host.party.panel) and not paused,"guest lobby closes into selected game")
  mark("guest_round")
  ok(await until(func(): return not net.online()),"host departure disconnects guest")
  if host.save!=save_before: print("LOBBY_SAVE expected=",save_before," actual=",host.save)
  ok(not host.party_session and host.save==save_before,"host departure restores guest save context")
  mark("guest_left")
 ok(files()==before,"Party does not write game saves")
 print("LOBBY_ONLINE ",role," DONE bad=",fails)
 quit(0 if fails==0 else 1)

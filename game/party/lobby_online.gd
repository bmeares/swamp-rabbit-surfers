extends VBoxContainer
# The lobby owns the invitation, including cold session preparation and retry.
var party: Node
var invite: Button
var status: Label
var copy: Button
var busy := false
var error := ""

func setup(owner_party: Node, density := 1.0):
 party=owner_party
 name="OnlineFriends"
 add_theme_constant_override("separation",roundi(4*density))
 var row:=HBoxContainer.new()
 add_child(row)
 invite=Button.new()
 invite.name="InviteOnline"
 invite.text="Invite online friends"
 invite.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 invite.custom_minimum_size.x=216*density
 invite.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 invite.pressed.connect(_invite)
 row.add_child(invite)
 copy=Button.new()
 copy.name="CopyRoomCode"
 copy.text="Copy code"
 copy.pressed.connect(func():
  var net:=get_node_or_null("/root/Net")
  if net: DisplayServer.clipboard_set(net.room))
 row.add_child(copy)
 status=Label.new()
 status.name="RoomStatus"
 status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 status.add_theme_font_size_override("font_size",roundi(14*density))
 add_child(status)
 var timer:=Timer.new()
 timer.wait_time=0.25
 timer.autostart=true
 timer.timeout.connect(refresh)
 add_child(timer)
 refresh()

func refresh():
 var net:=get_node_or_null("/root/Net")
 var online: bool=net!=null and net.online()
 var coop: Node=party.main.get("coop")
 var local: bool=coop!=null and coop.active()
 invite.disabled=busy or online or local or net==null
 invite.text="Preparing your room..." if busy else "Room code  "+net.room if online and net.room!="" else "Connected on local network" if online else "Invite online friends"
 copy.visible=online and net.room!=""
 status.text="Friends join from Play with Friends > Join a friend online." if online else "Remove extra local players to invite online friends. One player per device." if local else error if error!="" else "Play online with a room code, or press Start on another controller."
 status.visible=online or busy or error!=""
 invite.tooltip_text="Online rooms use one player per device" if local else "Invite friends with a room code"
 var start: Button=party.panel.find_child("StartParty",true,false) if is_instance_valid(party.panel) else null
 if start: start.disabled=busy or not party._authority()
 if is_instance_valid(party.panel):
  party.panel.set_meta("inviting_online",busy)
  var back: Button=party.panel.find_child("BackLobby",true,false)
  if back: back.disabled=busy

func _invite():
 var net:=get_node_or_null("/root/Net")
 if busy or net==null or net.online(): return
 var coop: Node=party.main.get("coop")
 if coop and coop.active(): return
 busy=true
 error=""
 refresh()
 # Keep the same panel and selections alive while the cold world loads.
 var was_paused: bool=get_tree().paused
 if party.main.me()==null:
  party.panel.hide()
  get_tree().paused=false
  await party.main.begin(false)
  if not is_instance_valid(party.panel): return
  party.panel.show()
 get_tree().paused=was_paused
 if party.main.me()==null:
  error="The session could not load. Try inviting again."
 else:
  await party.main.menus.invite_online()
  if not net.online(): error=net.status
 busy=false
 refresh()
 if is_instance_valid(party.panel): invite.grab_focus()

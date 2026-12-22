extends SceneTree
class Host:
 extends Node
 var player: Node
 var msg := ""
 var lifestyle: Node
 var save := {"quests":{}}
 func me():return player
class Life:
 extends Node
 var main: Node
 var inside := false
 var director: Node
 var concert_return := {}
 func close_panel():pass
var failures: Array[String] = []
func check(ok: bool, label: String):
 if not ok: failures.append(label); push_error(label)
func _initialize(): call_deferred("run")
func run():
 var vp := SubViewport.new()
 vp.size = Vector2i(390,844)
 root.add_child(vp)
 var ui := Control.new()
 vp.add_child(ui)
 var talk = load("res://ui/conversation.gd").new()
 ui.add_child(talk)
 await process_frame
 var label := Label.new()
 label.text = "A long conversation about Greenville and the community. ".repeat(35)
 label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 talk.add_child(label)
 for i in 5:
  var button := Button.new()
  button.text = "Choose this detailed answer about the community and the next activity."
  talk.add_child(button)
 for screen in [Vector2i(390,844),Vector2i(844,390),Vector2i(1280,800)]:
  vp.size=screen
  talk.layout()
  for i in 4: await process_frame
  talk.layout()
  await process_frame
  check(talk.frame.get_rect().position.y >= 15, "dialogue top stays inside screen " + str(screen))
  check(talk.frame.get_rect().end.y <= screen.y-15, "dialogue bottom stays inside screen " + str(screen))
  check(talk.frame.size.x <= screen.x-30, "dialogue width stays inside screen " + str(screen))
  check(talk.scroll.get_v_scroll_bar().max_value > talk.scroll.size.y, "long dialogue can scroll " + str(screen))
  check(talk.footer.get_global_rect().end.y <= screen.y-15, "leave conversation stays visible " + str(screen))
  talk.scroll.scroll_vertical=0
  var start:Vector2=talk.scroll.get_global_rect().get_center()
  talk.scroll._press(0,start)
  talk.scroll._move(0,start-Vector2(0,70))
  talk.scroll._release(0)
  check(talk.scroll.scroll_vertical>50,"touch drag scrolls dialogue " + str(screen))
  var last: Button = talk.get_child(-1)
  last.release_focus()
  last.grab_focus()
  for i in 3: await process_frame
  print("UI_FOCUS ", screen, " last=",last.get_global_rect()," scroll=",talk.scroll.get_global_rect()," value=",talk.scroll.scroll_vertical," max=",talk.scroll.get_v_scroll_bar().max_value)
  check(last.get_global_rect().end.y <= talk.scroll.get_global_rect().end.y+1, "controller focus reveals last choice " + str(screen))
 var scene := Node3D.new()
 root.add_child(scene)
 var floor := StaticBody3D.new()
 var shape := CollisionShape3D.new()
 shape.shape=BoxShape3D.new();shape.shape.size=Vector3(40,1,40)
 floor.position.y=-.5;floor.add_child(shape);scene.add_child(floor)
 var player=load("res://player/player.gd").new()
 player.name="1";player.mode="bike";player.position.y=.05;scene.add_child(player)
 player.set_physics_process(false)
 for i in 10:
  await physics_frame
  player.velocity=Vector3(0,-1,0);player.move_and_slide()
 player.speed=7;player.throttle=1
 var angle:float=player.wheel_angle
 player._animate(.1)
 check(player.rider_anim.current_animation==player.MODES.bike.anims[1],"blocked rider coasts despite commanded speed")  # feet still, not pedaling
 check(absf(player.wheel_angle-angle)<.001,"blocked wheels stop spinning")
 var host := Host.new();host.player=player
 var life := Life.new();life.main=host;host.lifestyle=life
 var events=root.get_node("Events")
 check(not events._presentation_blocked(host),"district event cards are allowed during exploration")
 host.save.quests={"q_cleanville":{"step":1}}
 check(events._presentation_blocked(host),"district event cards are hidden during active missions")
 host.save.quests={}
 life.concert_return={"position":Vector3.ZERO}
 check(events._presentation_blocked(host),"district event cards are hidden during dedicated activities")
 life.concert_return={}
 life.director=load("res://content/story_director.gd").new();life.director.panel=Control.new()
 check(events._presentation_blocked(host),"district event cards are hidden during chapter scenes")
 life.director.panel.free();life.director.free();life.director=null
 var actions=load("res://content/actions.gd").new();actions.life=life;scene.add_child(actions)
 player.parked=true;player.hold_clip="coast"
 actions.start(actions.ITEMS[4])
 check(actions.active=="Read a book" and player.mode=="walk" and player.hold_clip=="activity/pose","book activity starts with its pose")
 actions.stop()
 check(player.mode=="bike" and player.parked and player.hold_clip=="coast","activity cancellation restores previous ride and parked pose")
 check(not player.rider_anim.has_animation_library("activity"),"cancelled activity releases temporary clip")
 check(is_zero_approx(player.visual.position.y),"cancelled activity preserves restored ride height")
 host.free();life.free()
 scene.free();vp.queue_free()
 print("B28_POLISH ","PASS" if failures.is_empty() else "FAIL"," failures=",failures)
 quit(int(not failures.is_empty()))

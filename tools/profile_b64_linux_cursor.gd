extends SceneTree
# Run with a real Linux display (or Xvfb), --display-driver x11 --rendering-method gl_compatibility.
class MenuStub extends Node:
 var pause_ui: Control
var failures:=0
func check(ok: bool, description: String):
 print("LINUX_CURSOR ","PASS " if ok else "FAIL ",description)
 if not ok: failures+=1
func _initialize(): call_deferred("run")
func run():
 if DisplayServer.get_name()=="headless" or OS.get_name()!="Linux": quit(77); return
 var display=load("res://ui/display_prefs.gd")
 display.write("fullscreen",true)
 var menu:=MenuStub.new(); root.add_child(menu)
 var prefs=display.new(); menu.add_child(prefs)
 await process_frame
 menu.pause_ui=Control.new(); menu.add_child(menu.pause_ui)
 Input.mouse_mode=Input.MOUSE_MODE_HIDDEN; prefs.cursor_hidden=true
 prefs._cursor(.1)
 check(prefs.pause_cursor_active and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and prefs.pause_cursor.get_size()==Vector2(40,48),"pause installs the stylized cursor and makes it visible")
 var key:=InputEventKey.new(); key.keycode=KEY_SPACE; key.pressed=true
 prefs._input(key); prefs._cursor(4.0)
 check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"keyboard input and idle time keep the pause cursor visible")
 menu.pause_ui.queue_free(); menu.pause_ui=null
 prefs._cursor(.1)
 check(not prefs.pause_cursor_active and Input.mouse_mode==Input.MOUSE_MODE_HIDDEN and prefs.cursor_hidden,"resume restores the hidden gameplay cursor")
 prefs._show_cursor()
 check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"mouse movement can wake the cursor after resume")
 Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
 menu.pause_ui=Control.new(); menu.add_child(menu.pause_ui); prefs._cursor(.1)
 check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"pause releases a captured gameplay cursor")
 menu.pause_ui.queue_free(); menu.pause_ui=null; prefs._cursor(.1)
 check(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"resume restores cursor capture")
 check(Engine.max_fps==120,"desktop frame cap is 120")
 print("LINUX_CURSOR_DONE failures=",failures)
 quit(1 if failures else 0)

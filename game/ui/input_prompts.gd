extends RefCounted
# Presentation only: input bindings and save content remain unchanged.
# b32: prompts follow the device the player last used (keyboard/mouse, gamepad or touch), not only
# whether a pad is plugged in. A Steam Deck or a laptop with a pad attached shows keyboard keys as soon
# as a key is pressed, and pad buttons again on the next button press. ui/onboarding.gd feeds note_event.
static var last_device := ""

static func note_event(e: InputEvent) -> void:
 if e is InputEventScreenTouch or e is InputEventScreenDrag: last_device = "touch"
 elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5): last_device = "pad"
 elif (e is InputEventKey or e is InputEventMouseButton) and e.device != InputEvent.DEVICE_ID_EMULATION: last_device = "kb"

# "touch", "pad" or "kb".
static func device() -> String:
 if preload("res://ui/touch_controls.gd").wanted(): return "touch"
 if last_device == "pad" or last_device == "kb": return last_device
 # No bare autoload name here: checks preload this script before the autoloads exist.
 var tree := Engine.get_main_loop() as SceneTree
 var cui: Node = tree.root.get_node_or_null("ControllerUI") if tree else null
 return "pad" if cui and cui.get("pad_active") else "kb"

static func pad() -> bool:
 return device() == "pad"

const LABELS := {"bell":["Dive","Y","B"],"party_fire":["Fire","B","Left click / G"],"toggle_view":["View","D-pad left","V"],"gear":["Item","B","G"],"trick":["Trick","R3","K"],"use":["Use","X","F"],"interact":["Use","X","F"],"photo":["Camera","RB","P"],"photo_save":["Save photo","RT","Enter"],"map":["Map","LB","M"],"quest_log":["Mission card","D-pad up","J"],"board":["Use","X","E"],"jump":["Jump","A","Space"],"sprint":["Sprint","RT","Shift"],"cycle_mode":["Wheels","Y","Tab"],"pause":["Pause","Start","Esc"],"move":["the left joystick","the left stick","WASD or the arrow keys"],"look":["a drag on the right side of the screen","the right stick","the mouse"],"skip_tips":["Skip","View (hold)","Backspace"],"hammock":["Hammock","L3","H"],"turret_aim":["Drag","Sticks","WASD"]}

# The bare key / button / touch name, e.g. "F", "X", "Use".
static func key(id: String) -> String:
 var dev := device()
 if id=="party_fire": return "Left click / "+key("gear") if dev=="kb" else "Fire" if dev=="touch" else key("gear")
 if dev != "touch":  # b40 UX: a rebound action shows the player's own key / button
  var mine: String = load("res://ui/a11y_prefs.gd").rebound_label({"board": "interact"}.get(id, id), dev == "pad")
  if mine != "" and mine != "—": return mine
 var keys: Array = LABELS.get(id, [id.capitalize(), id.capitalize(), id.capitalize()])
 return keys[{"touch": 0, "pad": 1, "kb": 2}[device()]]

static func action(id:String)->String:
 return ("Tap " + key(id)) if device() == "touch" else ("Press " + key(id))

static func adapt(text:String)->String:
 if device() == "kb":return text
 var replacements:Dictionary={"F":"use","E":"board","P":"photo","J":"quest_log","M":"map"}
 for k in replacements:
  var phrase:=action(replacements[k])
  var short:=phrase.trim_prefix("Tap ").trim_prefix("Press ")
  text=text.replace("Press "+k+" / X / Use",phrase).replace("F / X / Use",action("use"))
  text=text.replace("Press "+k+" to",phrase+" to").replace("press "+k+" to",phrase+" to")
  var re:=RegEx.create_from_string("\\b"+k+" (to|for)\\b")
  text=re.sub(text,phrase+" $1",true)
  text=text.replace("("+k+":", "("+short+":").replace("("+k+")","("+short+")")
  if text.begins_with(k+":"):text=short+text.substr(1)
 text=RegEx.create_from_string("\\b(?:[Pp]ress\\s+)?F\\b").sub(text,action("use"),true)
 return text

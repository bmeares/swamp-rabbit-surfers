extends RefCounted
## One player of the party: a person with a controller or the keyboard, a CPU, or a friend online.
const PLAYER := preload("res://player/player.gd")
const KIT := preload("res://games/kit.gd")
const KEYS := -1        # device number of the keyboard
const TOUCH := -2       # device number of the glass (touch.gd)
const NOBODY := -9
enum {HUMAN, CPU, FAR}

var id := 0             # 0..11, also the color
var kind := HUMAN
var device := NOBODY
var peer := 1           # who sits here in an online party
var name := ""
var look := {}
var kart := 0
var level := 1          # CPU: 0 easy, 1 fair, 2 sharp
var team := 0
var carrots := 0        # this night's total
var queue := []         # a friend online: what their hands did, one entry a tick
var gone := false       # controller unplugged

# ---- what this player's hands do. Filled once per physics tick (read) or by a CPU (put).
var move := Vector2.ZERO        # x right, y down, length 0..1
var gas := 0.0                  # right trigger
var brake := 0.0
var down := {}
var was := {}

func color() -> Color: return KIT.SEAT[id % KIT.SEAT.size()]
func human() -> bool: return kind != CPU
func hit(b: String) -> bool: return down.get(b, false) and not was.get(b, false)
func held(b: String) -> bool: return down.get(b, false)
func let(b: String) -> bool: return was.get(b, false) and not down.get(b, false)

const BUTTONS := {"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y, "lb": JOY_BUTTON_LEFT_SHOULDER, "rb": JOY_BUTTON_RIGHT_SHOULDER, "start": JOY_BUTTON_START, "back": JOY_BUTTON_BACK}
const KEYMAP := {"a": [KEY_SPACE, KEY_ENTER], "b": [KEY_SHIFT, KEY_ESCAPE], "x": [KEY_E, KEY_J], "y": [KEY_Q, KEY_K], "lb": [KEY_Z], "rb": [KEY_C, KEY_CTRL], "start": [KEY_TAB], "back": [KEY_BACKSPACE]}

func read():
	was = down
	down = {}
	if gone or device == NOBODY:
		move = Vector2.ZERO; gas = 0.0; brake = 0.0
		return
	if device == KEYS:
		for b in KEYMAP: down[b] = KEYMAP[b].any(func(k): return Input.is_physical_key_pressed(k))
		var v := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
		move = v.limit_length(1.0)
		gas = maxf(0.0, -v.y); brake = maxf(0.0, v.y)
		return
	if device == TOUCH:
		var t := preload("res://games/touch.gd")
		down = t.down.duplicate()
		move = t.stick
		gas = float(down.get("rt", false)); brake = float(down.get("lt", false))
		return
	for b in BUTTONS: down[b] = Input.is_joy_button_pressed(device, BUTTONS[b])
	var s := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	var l := s.length()
	move = s / l * clampf((l - .18) / .77, 0, 1) if l > .18 else Vector2.ZERO
	var d := Vector2(float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT)),
		float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP)))
	if d != Vector2.ZERO: move = d.normalized()
	gas = Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT)
	brake = Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT)

func read_far():
	was = down
	if queue.is_empty(): down = down.duplicate(); return
	while queue.size() > 8: queue.pop_front()
	var r: Array = queue.pop_front()
	down = {}
	for i in 8: down[["a", "b", "x", "y", "lb", "rb", "start", "back"][i]] = bool(r[1] & (1 << i))
	move = r[0].limit_length(1.0); gas = clampf(float(r[2]), 0, 1); brake = clampf(float(r[3]), 0, 1)

## A CPU (or a friend's packet) decides: seat.put(direction, ["a"]).
func put(m: Vector2, buttons := [], g := 0.0, b := 0.0):
	was = down
	down = {}
	for k in buttons: down[k] = true
	move = m.limit_length(1.0)
	gas = g; brake = b

func still():
	down = {"a": true, "b": true, "x": true, "y": true, "start": true}; was = down; move = Vector2.ZERO; gas = 0.0; brake = 0.0

func rumble(weak: float, strong: float, secs: float):
	if kind == HUMAN and device >= 0 and not gone and preload("res://ui/comfort_prefs.gd").on("vibration"): Input.start_joy_vibration(device, weak, strong, secs)

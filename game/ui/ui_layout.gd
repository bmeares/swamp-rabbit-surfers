extends Node
# b39 UI (Bennett: "the tips info cards draw over each other; remove and prevent all this UI overlap"). One layout
# arbiter for every transient HUD panel. Panels register with a region and a priority; once per frame, after every
# owner has run (process_priority 1000), the arbiter places them:
#   - in priority order (lower number first), each panel starts at its region's anchor and slides along the region
#     (down for top regions, up for the bottom one) past every rect already placed and every fixed obstacle (touch
#     buttons, the stick zone). Nothing placed can overlap anything placed before it, by construction.
#   - a panel that runs out of room is HELD: parked off screen with the "ui_held" meta. Cooperative owners (info
#     cards, Greenville notes, the tutorial tip, the mission card) pause their timers while held, so they wait for
#     the space instead of being lost.
#   - notices (group "notice": info cards, Greenville notes, unlock toasts, journal toasts): one voice, see below.
# Regions: "tl" top-left column, "tc" top centre, "tr" top-right column, "bc" bottom centre (stacks upwards), "free"
# (stays where its owner put it but still takes part in the overlap rule), and obstacles (never moved or held).
# Owners register once: UILayout.add(control, region, prio, {"group": "notice", "coop": true}). The arbiter itself is
# a child of the HUD (ui/hud.gd), so it exists wherever the game runs. It also discovers the few panels that live in
# other systems' files (journal toast, Three Parks Loop / event pills, quest log, arena banner, co-op line), so those
# files need no edits. tools/check_b39_ui.gd asserts no two visible transient rects intersect at desktop, Deck and
# phone sizes.
# One voice at a time (December 2026: "a little bit more minimalist ... it feels a bit cluttered"). While she rides nothing
# but the small map is on the screen. Everything that is said there (a panel with a `voice`) asks for the floor, and one
# panel has it: the one that is up finishes, the most urgent of those that wait comes next, and only something much more
# urgent (CUT) makes a quiet line step aside, which gets YIELD_MS to fade. Whoever has waited PATIENCE seconds is dropped
# (`drop`) instead of coming minutes late: it is all in the Scrapbook, on the map or behind D-pad up. The order, from
# urgent to idle, is in VOICE. What a mission counts (`status`) shows while it changes and then rests. The hello of a
# neighbor is a voice too, but it hangs over a head and not here: content/hellos.gd asks silent() and tells hello().
# While she rides, most panels are hidden and the few on screen stand still. So every frame only asks whether anything has
# moved, grown, appeared or gone (_moved), and arranges when it has.
const GAP := 10.0
const EDGE := 16.0
const HELD_X := -40000.0

# Not a voice (-1): the map, the button for the thing in front of her, the ear hops, what she is playing right now.
const VOICE := {"warning": 0, "reply": 1, "speech": 2, "count": 3, "notice": 4, "tip": 5, "goal": 6, "glance": 7, "hello": 8}
const TOGETHER := [1, 3, 6, 7]     # what D-pad up shows at once: the card of the mission, its count, the goal, the glances
const CUT := 2               # so much more urgent, and it need not wait for the other to finish
const YIELD_MS := 260
const PATIENCE := 6.0        # s
const REST_MS := 4500        # a count that stands still for so long goes away again
const ASK_MS := 7000         # D-pad up: everything for a moment
static var speaker: Control = null
static var _yield_until := 0       # ms: the speaker is fading out for somebody more urgent
static var asked_until := 0        # ms
static var hello_until := 0        # ms: a neighbor is speaking in passing, the idle lines wait
static var entries: Array = []     # [{c: Control, region, prio, group, coop, seq, voice, ...}]
static var _seq := 0
static var obstacles: Array = []   # [Rect2] this frame's fixed rects (touch buttons)
static var _stale := true          # a panel joined, left or got another place in the order
static var boards: Array = []      # [[Control, Rect2]] the panels as they lie on the screen now (the arbiter's `placed`)

var main: Node
var hud: Node
var placed: Array = []             # [[Control, Rect2]] last frame's visible placements (checks)
var _discover_t := 0.0
const QUIET = preload("res://world/quiet.gd")
var _look_t := 0.0  # until the next look whether anything moved
var _was_view := Rect2()
var _was_paused := false
var _was_asked := false
var _was_hailed := false

static func add(c: Control, region: String, prio: int, opts := {}) -> void:
	if c == null: return
	for e in entries:
		if e.c == c:
			var was := [e.region, e.prio, e.group, e.reserve]
			e.region = region; e.prio = prio; e.group = str(opts.get("group", "")); e.coop = bool(opts.get("coop", false)); e.reserve = bool(opts.get("reserve", false))
			if was != [e.region, e.prio, e.group, e.reserve]: _stale = true
			for k in ["tween", "drop", "patience", "status"]:
				if opts.has(k): e[k] = opts[k]
			if opts.has("voice"): e.voice = VOICE.get(opts.voice, -1)
			return
	_seq += 1
	_stale = true
	entries.append({"c": c, "region": region, "prio": prio, "group": str(opts.get("group", "")), "coop": bool(opts.get("coop", false)),
		"reserve": bool(opts.get("reserve", false)), "seq": _seq, "tween": opts.get("tween", Callable()), "drop": opts.get("drop", Callable()),
		"patience": float(opts.get("patience", PATIENCE)), "status": bool(opts.get("status", region == "tc" and prio == 5)),
		"voice": VOICE.get(opts.get("voice", _voice_of(c, region, prio, str(opts.get("group", "")))), -1), "since": 0, "said": "", "changed": 0, "ticking": false, "awake": false, "plays": false})

# Panels of the missions register without a word about their voice. Their captions stand third at the bottom, their
# lessons (how to change to the bike) third at the top, what they count fifth at the top.
static func _voice_of(c: Control, region: String, prio: int, group: String) -> String:
	if group == "notice": return "notice" if prio >= 0 else "warning"   # below 0: a scene that keeps the others waiting
	if region == "bc" and prio == 3 and c is Label: return "speech"
	if region == "tc" and prio == 3: return "speech"     # before birds and notes: the mission waits for it
	return "count" if region == "tc" and prio == 5 else ""

static func set_voice(c: Control, voice: String) -> void:
	for e in entries:
		if e.c == c and e.voice != VOICE.get(voice, -1):
			e.voice = VOICE.get(voice, -1)
			_stale = true

# A neighbor says something in passing for so many seconds.
static func hello(seconds: float) -> void:
	hello_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	_stale = true

static func _hailed() -> bool:
	return Time.get_ticks_msec() < hello_until

# Is there room for something small, a neighbor's hello? Nobody speaks.
static func silent() -> bool:
	return not asked() and not (is_instance_valid(speaker) and showing(speaker))

# May this panel be seen now? A panel that wants to speak and may not yet stays at ASKING, just enough to be counted.
const ASKING := 0.05
static func may(c: Control) -> bool:
	if held(c): return false
	for e in entries:
		if e.c == c: return e.voice < 0 or c == speaker or (asked() and e.voice in TOGETHER)
	return true

# Something that matters is being said, more than the goal or the time.
static func busy() -> bool:
	if not (is_instance_valid(speaker) and showing(speaker)): return false
	for e in entries: if e.c == speaker: return e.voice < VOICE.goal
	return false

# The speaker should fade: somebody more urgent waits.
static func yielding(c: Control) -> bool:
	return c == speaker and _yield_until > 0

# D-pad up: the goal, the clock, the money and the place together, for as long as it takes to read them.
static func ask(ms := ASK_MS) -> void:
	asked_until = Time.get_ticks_msec() + ms if ms > 0 else 0
	_stale = true

static func asked() -> bool:
	return Time.get_ticks_msec() < asked_until

static func remove(c: Control) -> void:
	_stale = true
	entries = entries.filter(func(e): return is_instance_valid(e.c) and e.c != c)

# True while the arbiter parks this panel (no room, or another notice is up). Owners pause their timers.
static func held(c: Control) -> bool:
	return c != null and c.has_meta("ui_held") and bool(c.get_meta("ui_held"))

# Where a small mark (the goal arrow) may lie: down past every panel that would be under it, but not below `lowest`.
static func beside(at: Vector2, margin: float, lowest: float) -> Vector2:
	var free := at
	for _i in 4:
		var hit := false
		for b in boards:
			if not (b[1] as Rect2).grow(margin).has_point(free): continue
			free.y = b[1].end.y + margin
			hit = true
		if not hit: return free if free.y <= lowest else at
	return at

func _init(m: Node = null, h: Node = null):
	main = m
	hud = h
	name = "UILayout"
	process_priority = 1000
	process_mode = Node.PROCESS_MODE_ALWAYS

# Effective opacity: the control's modulate times every CanvasItem ancestor's (owners fade with modulate).
static func alpha(c: Control) -> float:
	var a := 1.0
	var n: Node = c
	while n != null:
		if n is CanvasItem:
			if not (n as CanvasItem).visible: return 0.0
			a *= (n as CanvasItem).modulate.a
		elif n is CanvasLayer:
			if not (n as CanvasLayer).visible: return 0.0
			break
		n = n.get_parent()
	return a

static func showing(c: Control) -> bool:
	return is_instance_valid(c) and c.is_inside_tree() and alpha(c) > 0.02

# A reserved panel (the HUD card, the minimap) keeps its slot while it is faded out, so the column never jumps.
static func occupies(e: Dictionary) -> bool:
	if e.get("reserve", false): return is_instance_valid(e.c) and e.c.is_visible_in_tree()
	return showing(e.c)

static func size_of(c: Control) -> Vector2:
	var s := c.size
	var m := c.get_combined_minimum_size()
	return Vector2(maxf(s.x, m.x), maxf(s.y, m.y)) * c.get_global_transform().get_scale()  # b51: the scaled co-op HUD

# For panels whose anchor changes during play.
static func set_region(c: Control, region: String) -> void:
	for e in entries:
		if e.c == c and e.region != region:
			e.region = region
			_stale = true

func _process(dt: float):
	_discover_t -= dt
	if _discover_t <= 0.0:
		_discover_t = 0.5
		_discover()
	_look_t -= dt
	if not _stale:
		if not QUIET.due(_look_t): return
		_look_t = 0.03
	if _stale or _moved(): arrange()

# Would arranging again give another result than last time? A toast with its own fade tween is always looked after.
func _moved() -> bool:
	if get_tree().paused != _was_paused or _view() != _was_view or _obstacles() != obstacles: return true
	var now := Time.get_ticks_msec()
	if _yield_until > 0 and now >= _yield_until: return true
	if asked() != _was_asked or _hailed() != _was_hailed: return true
	for e in entries:
		var c = e.c
		if not is_instance_valid(c): return true
		if e.status and _count(e, now): return true
		if e.since > 0 and e.drop.is_valid() and now - int(e.since) > e.patience * 1000.0: return true
		var on: bool = _occupies_now(e)
		if on != e.get("on", false) or (e.reserve and showing(c) != e.get("seen", false)): return true
		if on and (e.tween.is_valid() or c.get_global_transform() != e.at or c.size != e.size or c.get_combined_minimum_size() != e.least): return true
	return false

func _remember(live: Array, view: Rect2) -> void:
	_stale = false
	_was_view = view
	_was_paused = get_tree().paused
	_was_asked = asked()
	_was_hailed = _hailed()
	for e in live:
		e.at = e.c.get_global_transform()
		e.size = e.c.size
		e.least = e.c.get_combined_minimum_size()
		e.seen = showing(e.c)

# A count of a mission ("Wishes heard 2 / 5", "Now on: ..."): awake while its words change. True when that has just changed.
# One that changes all the time (a clock, a score) is part of what she is playing and is never hidden.
func _count(e: Dictionary, now: int) -> bool:
	var words := ""
	var played := false          # a gauge or the faces of a crew under the words
	if e.c.is_visible_in_tree():
		if e.c is Label: words = e.c.text
		for part in e.c.get_children():
			if part is Label and words == "": words = part.text
			elif part is Control and not part is Label and part.visible: played = true
	if words != e.said:
		if e.said != "" and words != "":     # the first words ("0 / 5") are no news
			e.ticking = now - int(e.changed) < 1600
			e.changed = now
		e.said = words
	elif e.ticking and now - int(e.changed) > 3000: e.ticking = false
	var plays: bool = words != "" and (e.ticking or played)
	var awake: bool = words != "" and (plays or asked() or (e.changed > 0 and now - int(e.changed) < REST_MS))
	if awake == e.get("awake", false) and plays == e.get("plays", false): return false
	e.awake = awake
	e.plays = plays
	return true

# Who may speak now. Everybody else who wants to is held.
func _give_floor(live: Array) -> void:
	var now := Time.get_ticks_msec()
	var next: Dictionary = {}
	var has: Dictionary = {}
	for e in live:
		if e.voice < 0 or not showing(e.c) or (e.status and (e.plays or not e.awake)): continue
		if e.c == speaker: has = e
		if _hailed() and e.voice >= VOICE.goal: continue
		if next.is_empty() or e.voice < next.voice or (e.voice == next.voice and e.prio < next.prio): next = e
	var rank: int = VOICE.notice if next.is_empty() and _hailed() else 99 if next.is_empty() else int(next.voice)
	if has.is_empty():
		speaker = next.c if not next.is_empty() else null
		_yield_until = 0
	elif rank <= has.voice - CUT:
		if _yield_until == 0: _yield_until = now + YIELD_MS
		elif now >= _yield_until:
			speaker = next.c if not next.is_empty() else null
			_yield_until = 0
	else: _yield_until = 0

# Held for want of the floor?
func _waits(e: Dictionary) -> bool:
	if e.status and not e.awake: return true
	if e.voice <= 0 or e.c == speaker or (e.status and e.plays) or not showing(e.c): return false
	return not (asked() and e.voice in TOGETHER)

# A scene (the card of a finished mission) keeps the others waiting, and that does not count as their waiting.
func _scene() -> bool:
	for e in entries:
		if e.voice == VOICE.warning and showing(e.c): return true
	return false

# The view's usable rect (phone safe area aside, the HUD's own insets).
func _view() -> Rect2:
	if hud and hud.get("area") is Rect2 and hud.area.has_area(): return hud.area  # b48: split screen, player 1's view
	var vp := get_viewport()
	var s := vp.get_visible_rect().size
	var ins: Array = hud.safe_insets(vp) if hud else [0.0, 0.0, 0.0, 0.0]  # never preload hud.gd here (checks load this early)
	return Rect2(Vector2(ins[0], ins[1]), s - Vector2(ins[0] + ins[2], ins[1] + ins[3]))

func _split() -> bool:
	return hud and hud.get("area") is Rect2 and hud.area.has_area()

# A faded clock or balance must not push the next message into the rider.
func _occupies_now(e: Dictionary) -> bool:
	return showing(e.c) if e.reserve and _split() else occupies(e)

func _obstacles() -> Array:
	var out := []
	if _split() and main and main.get("coop") and main.coop.has_method("navigation_rects"):
		out.append_array(main.coop.navigation_rects())
	var t: Control = hud.get("touch") if hud else null
	if t == null or not t.is_visible_in_tree(): return out
	for b in t.buttons:
		if t._shown(b) and b.c != Vector2.ZERO:
			out.append(Rect2(b.c - Vector2.ONE * (b.r + 6.0), Vector2.ONE * (b.r + 6.0) * 2.0))
	var sr: float = t.STICK_R + t.KNOB_R
	out.append(Rect2(t.stick_home - Vector2.ONE * sr, Vector2.ONE * sr * 2.0))
	return out

func arrange():
	var view := _view()
	obstacles = _obstacles()
	var taken: Array = obstacles.duplicate()
	var center := Rect2(view.position + view.size * Vector2(.25, .44), view.size * Vector2(.5, .12))
	placed.clear()
	boards = placed
	var live: Array = []
	var keep: Array = []
	for e in entries:
		if not is_instance_valid(e.c): continue
		keep.append(e)
		if e.has("original_scale"):
			e.c.scale = e.original_scale
			e.erase("original_scale")
		e.on = _occupies_now(e)
		if e.on: live.append(e)
		else:
			e.since = 0
			if held(e.c): e.c.set_meta("ui_held", false)  # gone or faded: nothing to hold
	entries = keep
	if get_tree().paused:  # b39: nothing transient draws behind the pause menu (paused owners cannot hide themselves)
		for e in live:
			if e.get("reserve", false): continue
			e.c.set_meta("ui_held", true)
			if e.c.global_position.x != HELD_X: e.c.global_position = Vector2(HELD_X, e.c.global_position.y)
		_remember(live, view)
		return
	for e in live: if e.status: _count(e, Time.get_ticks_msec())
	_give_floor(live)
	live.sort_custom(func(a, b): return a.prio < b.prio or (a.prio == b.prio and a.seq < b.seq))
	for e in live:
		var c: Control = e.c
		var sz := size_of(c)
		# Some mission panels live on their own CanvasLayer sized to the
		# whole window. Shrink the actual control, not just its collision rect.
		if _split() and e.region != "free" and sz.x > 0 and sz.y > 0:
			var k := minf((view.size.x - 16.0) / sz.x, view.size.y * 0.26 / sz.y)
			if k < 1.0:
				e.original_scale = c.scale
				c.scale *= k
				sz = size_of(c)
		var hold := _waits(e)
		if e.region == "free" and c.global_position.x != HELD_X: e.home = c.global_position   # its owner's spot, remembered while it is parked off screen
		var r := Rect2()
		if not hold:
			var start := _anchor(e.region, c, sz, view)
			if e.region == "free": start = e.get("home", c.global_position)
			r = _fit(Rect2(start, sz), e.region, taken, view)
			# When the top corners fill, try the opposite edge before
			# covering the middle. Optional notices can wait their turn.
			if _split() and e.region != "free" and center.intersects(r):
				var alternate := "tc" if e.region == "bc" else "bc"
				var other := _fit(Rect2(_anchor(alternate, c, sz, view), sz), alternate, taken, view)
				if other.has_area() and not center.intersects(other):
					r = other
				elif e.drop.is_valid() or e.reserve:
					r = Rect2()
			hold = r.size == Vector2.ZERO
		_tween(e, hold)
		if hold:
			c.set_meta("ui_held", true)
			if c.global_position.x != HELD_X: c.global_position = Vector2(HELD_X, c.global_position.y)
			_wait(e)
			continue
		e.since = 0
		c.set_meta("ui_held", false)
		if not c.global_position.is_equal_approx(r.position): c.global_position = r.position
		taken.append(r)
		placed.append([c, r])
	_remember(live, view)

# How long it has waited; too long, and it is old news.
func _wait(e: Dictionary):
	var now := Time.get_ticks_msec()
	if e.since == 0 or _scene(): e.since = now
	if now - int(e.since) <= e.patience * 1000.0: return
	if e.drop.is_valid():
		e.since = 0
		e.drop.call()

# An owner's fade tween (a toast that is not ours) waits while its panel is held, so it is not lost; after its patience it
# runs out unseen.
func _tween(e: Dictionary, hold: bool):
	var f: Callable = e.get("tween", Callable())
	if not f.is_valid(): return
	var tw = f.call()
	if not (tw is Tween) or not tw.is_valid(): return
	var late: bool = e.since > 0 and Time.get_ticks_msec() - int(e.since) > e.patience * 1000.0
	if hold and not late and tw.is_running(): tw.pause()
	elif (not hold or late) and not tw.is_running(): tw.play()

# Where a panel in this region starts before sliding.
func _anchor(region: String, c: Control, sz: Vector2, v: Rect2) -> Vector2:
	match region:
		"tl": return Vector2(v.position.x + 18.0, v.position.y + EDGE)
		"tr": return Vector2(v.end.x - sz.x - 18.0, v.position.y + EDGE)
		"tc": return Vector2(v.position.x + (v.size.x - sz.x) * 0.5, v.position.y + EDGE)
		"bc": return Vector2(v.position.x + (v.size.x - sz.x) * 0.5, v.end.y - sz.y - (8.0 if _split() else 30.0))
	return c.global_position  # "free": the owner's spot

# Slide the rect along its region until it touches nothing taken. ZERO rect: no room (hold it).
func _fit(r: Rect2, region: String, taken: Array, v: Rect2) -> Rect2:
	var dir := -1.0 if region == "bc" else 1.0
	if region == "free":  # placed where its owner put it; only other panels (not the touch buttons) can block it
		for t in taken:
			if t in obstacles: continue
			if r.grow(-1.0).intersects(t): return Rect2()
		return r
	r.size.x = minf(r.size.x, v.size.x)
	r.position.x = clampf(r.position.x, v.position.x, v.end.x - r.size.x)
	for _i in 32:
		var hit := false
		for t in taken:
			if r.grow(-1.0).intersects(t):
				hit = true
				r.position.y = (t.end.y + GAP) if dir > 0.0 else (t.position.y - GAP - r.size.y)
		if not hit: break
	for t in taken:
		if r.grow(-1.0).intersects(t): return Rect2()
	if r.position.y < v.position.y - 0.5 or r.end.y > v.end.y + 0.5: return Rect2()
	return r

# Panels owned by systems outside game/ui (registered here so those files stay untouched).
# b93: every probed field goes through _ctl(): a panel freed with its owner (the arena banner after cancel / clear)
# stays referenced there, and `freed is Control` is a script error every probe (~1,800 a run).
static func _ctl(o, field: String) -> Control:
	if o == null or not is_instance_valid(o): return null
	var v = o.get(field)
	if not is_instance_valid(v): return null  # first: even `is Object` errors on a freed instance
	return v as Control

func _discover():
	if main == null or not is_instance_valid(main): return
	var ix := get_node_or_null("/root/Interact")
	if ix:
		if _ctl(ix, "hud"): add(ix.hud, "tl", 5, {"voice": "count", "status": true})   # Three Parks Loop line
		var ex = ix.get("explore")
		if _ctl(ex, "toast"):  # journal / sightings toast: its fade tween pauses while it is held
			add(ex.toast, "tr", 14, {"group": "notice", "coop": true, "tween": func(): return ex.get("_toast_tw")})
		var sit = ex.get("sit") if ex and is_instance_valid(ex) else null
		if _ctl(sit, "caption"): add(sit.caption, "free", 40)
	var ev := get_node_or_null("/root/Events")
	if _ctl(ev, "hud"): add(ev.hud, "tl", 6, {"voice": "count", "status": true})   # festival / event line
	var net := get_node_or_null("/root/Net")
	if _ctl(net, "info"): add(net.info, "tr", 3)
	if _ctl(net, "log_label"): add(net.log_label, "free", 30)
	var c = main.get("content")
	if _ctl(c, "log_panel"): add(c.log_panel, "tl", 4)         # quest log (J / D-pad up): first after the card
	var wm = main.get("world_missions")
	var ar = wm.get("arena") if wm and is_instance_valid(wm) else null
	if _ctl(ar, "banner"): add(ar.banner, "tc", 1)
	if _ctl(ar, "popup"): add(ar.popup, "free", 2)

# Checks: every visible, on-screen transient rect this frame.
func visible_rects() -> Array:
	var out := []
	var vr := get_viewport().get_visible_rect()
	for p in placed:
		if is_instance_valid(p[0]) and showing(p[0]) and vr.intersects(p[1]): out.append(p)
	return out

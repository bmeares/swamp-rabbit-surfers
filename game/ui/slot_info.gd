extends RefCounted
# b39 UI (Bennett: "screenshots and more info (mission status, time, etc.) for each slot to tell them apart").
# Per slot, next to user://slot_N.json:
#   user://slot_N_thumb.jpg   a 320x180 view of the game, grabbed when the pause menu opens (the game is already
#                             stopped, so the one GPU read-back never hitches play) and downscaled + encoded on a
#                             WorkerThreadPool task. The HUD is minimal by then (it fades), so no extra pass to hide it.
#   save.slot_meta            {title, step, chapter, state} of the current mission, written at the same moment.
#   save.playtime_s           seconds played, counted by the HUD while the game runs unpaused.
# The slot list (ui/menus.gd show_slots) reads all of it; old saves fall back to their quests and a drawn placeholder.
const MENUS = preload("res://ui/menus.gd")
const DIFF_PATH := "res://content/difficulty.gd"
const W := 320
const H := 180

static func thumb_path(save_path: String) -> String:
	return save_path.get_basename() + "_thumb.jpg"

# Only a real, settled game view: never headless, loading, a cutscene, photo mode, the title or a full-screen panel.
static func can_capture(main: Node) -> bool:
	if main == null or DisplayServer.get_name() == "headless" or not main.has_method("me") or main.me() == null: return false
	if main.get("begin_pending") or (main.menus and main.menus.title_ui != null): return false
	if main.get("cutscenes") and main.cutscenes and main.cutscenes.has_method("active") and main.cutscenes.active(): return false
	if main.get("map") and main.map.visible: return false
	var life = main.get("lifestyle")
	if life and (life.get("inside") or is_instance_valid(life.get("panel"))): return false
	return true

# Hide every visible CanvasLayer for the grab (returned so the caller restores them).
static func hide_2d(tree: SceneTree) -> Array:
	tree.root.set_meta("srs_capture", true)  # the HUD (it re-shows itself every frame) stays hidden while this is set
	var out := []
	for l in tree.root.find_children("*", "CanvasLayer", true, false):
		if (l as CanvasLayer).visible:
			(l as CanvasLayer).visible = false
			out.append(l)
	return out

static func show_2d(tree: SceneTree, hidden: Array) -> void:
	tree.root.remove_meta("srs_capture")
	for l in hidden:
		if is_instance_valid(l): l.visible = true

# The pause menu calls this after one frame drawn without 2D layers.
static func capture(main: Node) -> Image:
	if main == null or not main.has_method("me") or main.me() == null: return null
	write_meta(main)
	if not can_capture(main): return null
	var tex := main.get_viewport().get_texture()
	if tex == null: return null
	var img := tex.get_image()
	if img == null or img.is_empty(): return null
	var path := thumb_path(main.SAVE)
	WorkerThreadPool.add_task(_encode.bind(img, path), false, "slot thumbnail")
	return img

static func _encode(img: Image, path: String) -> void:
	var s := img.get_size()
	var want := float(W) / float(H)
	var crop := Rect2i(0, 0, s.x, s.y)
	if float(s.x) / float(s.y) > want:
		var w := int(s.y * want)
		crop = Rect2i((s.x - w) / 2, 0, w, s.y)
	else:
		var h := int(s.x / want)
		crop = Rect2i(0, (s.y - h) / 2, s.x, h)
	var c := img.get_region(crop)
	if c.is_compressed(): return
	c.convert(Image.FORMAT_RGB8)
	c.resize(W, H, Image.INTERPOLATE_BILINEAR)
	if not varied(c): return  # a flat frame (a wall, grass up close, a fade): keep the old picture or the placeholder
	var tmp := path + ".tmp"
	if c.save_jpg(tmp, 0.82) == OK:
		DirAccess.rename_absolute(tmp, path)

# True when the picture has enough going on: luminance spread over a coarse grid.
static func varied(img: Image) -> bool:
	var n := 0
	var sum := 0.0
	var sq := 0.0
	for y in range(4, img.get_height(), 12):
		for x in range(4, img.get_width(), 12):
			var l := img.get_pixel(x, y).get_luminance()
			sum += l
			sq += l * l
			n += 1
	if n == 0: return false
	var mean := sum / n
	return sqrt(maxf(0.0, sq / n - mean * mean)) > 0.05 and mean > 0.04 and mean < 0.97

static func write_meta(main: Node) -> void:
	var c = main.get("content")
	var meta := {}
	if c and c.has_method("active_mission_summary"):
		var s: Dictionary = c.active_mission_summary()
		if not s.is_empty():
			meta = {"title": str(s.get("title", "")), "step": str(s.get("step_text", "")), "state": str(s.get("state", "")), "chapter": int(s.get("chapter", 0))}
	if meta.is_empty() and c and c.has_method("story_complete") and c.story_complete():
		meta = {"title": "Story complete", "step": "Free to explore", "state": "done"}
	main.save["slot_meta"] = meta

# HUD tick: playtime while the game runs.
static func count_play(main: Node, dt: float) -> void:
	if main == null or main.get_tree().paused or main.me() == null: return
	main.save["playtime_s"] = float(main.save.get("playtime_s", 0.0)) + dt

static func load_thumb(save_path: String) -> Texture2D:
	var p := thumb_path(save_path)
	if not FileAccess.file_exists(p): return null
	var img := Image.load_from_file(p)
	return ImageTexture.create_from_image(img) if img and not img.is_empty() else null

static func delete_thumb(save_path: String) -> void:
	var p := thumb_path(save_path)
	if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

static var _quests := {}
static func _quest(id: String) -> Dictionary:
	if _quests.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json")) if FileAccess.file_exists("res://data/content/quests.json") else null
		if d is Dictionary:
			for q in d.get("quests", []): _quests[str(q.get("id", ""))] = q
	return _quests.get(id, {})

static func difficulty_name(data: Dictionary) -> String:
	if data.get("free_play", false): return ""
	var l := clampi(int(data.get("difficulty", 0)), 0, 2)
	if ResourceLoader.exists(DIFF_PATH):
		var d = load(DIFF_PATH)
		if d: return d.name(l)
	return ["Easy", "Medium", "Hard"][l]

static func time_of_day(hour: float) -> String:
	if hour < 5.0 or hour >= 21.0: return "Night"
	if hour < 11.0: return "Morning"
	if hour < 17.0: return "Afternoon"
	return "Evening"

static func playtime(sec: float) -> String:
	var m := int(sec / 60.0)
	if m < 1: return "Just started"
	if m < 60: return "%d min played" % m
	return "%dh %02dm played" % [m / 60, m % 60]

static var _chapter_rx: RegEx
static func _fix_chapter_step(step: String, title: String, d: Dictionary) -> String:
	if not step.begins_with("Chapter "): return step
	var chain: Array = preload("res://content/content.gd").STORY_CHAIN
	var total := chain.size()
	if total <= 0: return step
	var qid := ""
	for id in d.get("quests", {}):
		if str(id) in chain:
			qid = str(id)
			break
	if qid == "" and title != "":
		for id in chain:
			if str(_quest(id).get("title", "")) == title:
				qid = id
				break
	var ch := chain.find(qid) + 1 if qid != "" else 0
	if _chapter_rx == null: _chapter_rx = RegEx.create_from_string("^Chapter (\\d+)(.*)$")
	var m := _chapter_rx.search(step)
	if m == null: return step
	if ch <= 0: ch = int(m.get_string(1))
	var tail := m.get_string(2)
	if tail.begins_with(" of "):
		return "Final chapter" if ch == total else "Chapter %d of %d" % [ch, total]
	return "Chapter %d%s" % [ch, tail]

# {headline, mission, step, world, stats, saved} display strings for a slot row.
static func describe(slot: Dictionary) -> Dictionary:
	var d: Dictionary = slot.get("data", {})
	var id: int = slot.get("id", 1)
	var free: bool = d.get("free_play", false)
	var out := {}
	var diff := difficulty_name(d)
	out.headline = "Slot %d  ·  %s%s" % [id, "Free Play" if free else "Story", ("  ·  " + diff) if diff != "" else ""]
	var meta: Dictionary = d.get("slot_meta", {}) if d.get("slot_meta") is Dictionary else {}
	var raw_title := str(meta.get("title", ""))
	var title := raw_title
	var step := _fix_chapter_step(str(meta.get("step", "")), raw_title, d)
	if meta.get("state", "") == "next" and title != "": title = "Next: " + title
	if title == "" and not free:  # an old save: its first active story quest, else how far the story has come
		for qid in d.get("quests", {}):
			var q := _quest(str(qid))
			if q.is_empty(): continue
			title = str(q.get("title", qid))
			var n: int = q.get("steps", []).size()
			var at: int = int(d.quests[qid].get("step", 0)) if d.quests[qid] is Dictionary else 0
			step = "Step %d of %d" % [at + 1, maxi(n, 1)]
			if q.get("story", false): break
		if title == "":
			var done: int = d.get("done", []).size()
			title = "Meet Main St Mike downtown" if done == 0 else "Exploring Greenville"
			step = "" if done == 0 else "%d mission%s done" % [done, "" if done == 1 else "s"]
	if free and title == "": title = "Exploring at your own pace"
	out.mission = title
	out.step = step
	var t: Dictionary = d.get("time", {}) if d.get("time") is Dictionary else {}
	var parts := PackedStringArray()
	parts.append("Day %d" % (int(t.get("day", 0)) + 1))
	parts.append(str(t.get("season", "fall")).capitalize())
	parts.append(time_of_day(float(t.get("hour", 18.5))))
	if d.has("playtime_s"): parts.append(playtime(float(d.playtime_s)))
	out.world = "  ·  ".join(parts)
	var ears: int = d.get("rabbit_ears", []).size() if d.get("rabbit_ears") is Array else 0
	out.stats = "%s Rabbit Bucks  ·  %d ear%s" % [_thousands(int(d.get("bucks", 0))), ears, "" if ears == 1 else "s"]
	var path := "user://slot_%d.json" % id
	var mt := FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
	out.saved = ("Saved " + _date(mt)) if mt > 0 else ""
	return out

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var o := ""
	while s.length() > 3:
		o = "," + s.right(3) + o
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + o

static func _date(unix: int) -> String:
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var t := Time.get_datetime_dict_from_unix_time(unix + bias)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var h: int = t.hour
	return "%s %d, %d  ·  %d:%02d %s" % [months[t.month - 1], t.day, t.year, (h + 11) % 12 + 1, t.minute, "AM" if h < 12 else "PM"]

# A tasteful stand-in for slots without a picture: a warm dusk gradient with a gold horizon rule and the coin.
static var _placeholder: Texture2D
static func placeholder() -> Texture2D:
	if _placeholder: return _placeholder
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	var top := Color(0.2, 0.13, 0.09)
	var mid := Color(0.44, 0.27, 0.15)
	var low := Color(0.12, 0.08, 0.05)
	for y in H:
		var f := float(y) / H
		var col := top.lerp(mid, f / 0.62) if f < 0.62 else mid.lerp(low, (f - 0.62) / 0.38)
		for x in W:
			var v := 1.0 - 0.25 * pow(absf(x - W * 0.5) / (W * 0.5), 2.0)
			img.set_pixel(x, y, Color(col.r * v, col.g * v, col.b * v))
	# a low sun on the horizon and ridgeline (Paris Mountain)
	var hz := int(H * 0.62)
	for y in range(hz - 26, hz):
		for x in range(W / 2 - 26, W / 2 + 26):
			if Vector2(x, y).distance_to(Vector2(W / 2, hz)) < 24.0:
				img.set_pixel(x, y, Color(0.96, 0.76, 0.42))
	for x in W:
		var ridge := hz - int(10.0 + 9.0 * sin(x * 0.021) + 5.0 * sin(x * 0.057 + 1.3))
		for y in range(ridge, hz):
			img.set_pixel(x, y, Color(0.16, 0.1, 0.07))
		img.set_pixel(x, hz, MENUS.ACCENT)
	_placeholder = ImageTexture.create_from_image(img)
	return _placeholder

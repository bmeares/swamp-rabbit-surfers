# Lore cards (data/activities/lore.json, docs/CONTENT.md; b32 adds url/source_title to every card): at a hero landmark, historic marker, neighborhood
# entry or park, "F: read" opens the card (one_liner + detail + source note); the first read of each card pays
# 15 Rabbit Bucks (host-paid, "lore:<id>" in the save's found list). A Lore Log with a completion percentage
# sits under the quest log (J), and the loading screen teaches one lore line. Child of the Events autoload.
extends Node

const WAYSIDE = preload("res://interact/wayside.gd")
const BUCKS := 15
const R := {"landmark": 25.0, "neighborhood": 20.0, "park": 40.0}
# Where one stands to read, when the landmark's own point is in the river: the park's sign by the trail, the brick overlook.
const AT := {"falls_park": Vector2(-35.3, 102.8), "reedy_river_falls": Vector2(-22.0, 61.0)}

var ev: Node
var cards: Array = []
var spots := []          # [Vector2 xz, radius, [card, ...]]
var ui := CanvasLayer.new()
var prompt := Label.new()
var card := PanelContainer.new()
var card_text := Label.new()
var log_label: Label
var near = null          # the spot the rider stands at
var _next := {}          # spot index -> card index to show next

func _ready():
	name = "Lore"
	var d = ev.load_data("lore.json", "data/activities/lore.json")
	cards = d.cards if d is Dictionary else []
	ui.layer = 6
	add_child(ui)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.position += Vector2(-250, -120)
	prompt.custom_minimum_size = Vector2(500, 0)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.visible = false  # data only: ui/hud.gd shows it as its prompt pill (with the F / X / fingertip glyph)
	ui.add_child(prompt)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	card.position += Vector2(-460, -140)
	card.custom_minimum_size = Vector2(420, 0)
	card_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	card_text.custom_minimum_size = Vector2(380, 0)
	card.add_child(card_text)
	card.visible = false
	ui.add_child(card)

func read_ids() -> Array:
	var m: Node = ev.main()
	return m.save.get("found", []).filter(func(k): return k.begins_with("lore:")).map(func(k): return k.trim_prefix("lore:")) if m else []

func percent() -> int:
	return 100 * read_ids().size() / maxi(1, cards.size())

func loading_line() -> String:
	return "" if cards.is_empty() else cards.pick_random().one_liner

# Card places resolve once the world (and content's places.json) exist.
func _resolve(m: Node):
	var by := {}
	for c in cards:
		var q = null
		var y := INF
		match c.kind:
			"landmark":
				if m.lm.has(c.key):
					q = AT.get(c.key, Vector2(m.lm[c.key].x, m.lm[c.key].z))
					y = m.ground(q).y if AT.has(c.key) else float(m.lm[c.key].y)
				if c.key=="fluor_field" and m.lmx.has(c.key):
					var post: Vector2 = preload("res://world/world_builder.gd").FIELD_HISTORY
					var at: Vector3 = m.lmx[c.key] * Vector3(post.x,0.,post.y)
					q = Vector2(at.x,at.z)
					y = at.y
			"neighborhood":
				for np in (m.content.places.get("neighborhoods", []) if m.content else []):
					if np.key == c.key: q = Vector2(np.entry[0], np.entry[1]) if np.has("entry") else Vector2(np.c[0], np.c[1])
			"park":
				var p3 = m.content.place("park:" + c.key) if m.content else null
				if p3 != null: q = Vector2(p3.x, p3.z)
		if q != null:
			by.get_or_add(c.kind + ":" + c.key, [q, R.get(c.kind, 25.0), [], y])[2].append(c)
	spots = by.values()

func _process(_dt):
	var m: Node = ev.main()
	if m == null:
		return
	if m.content and log_label == null:  # Lore Log under the quest log
		log_label = Label.new()
		log_label.theme_type_variation = "HudPillCaps"
		log_label.position = Vector2(0, -8)
		m.content.log_panel.add_child(log_label)
	if log_label and m.content.log_panel.visible:
		var r := read_ids()
		log_label.position.y = m.content.log_panel.size.y + 8
		log_label.text = "LORE LOG %d / %d (%d%%)\n%s" % [r.size(), cards.size(), percent(),
			"\n".join(cards.filter(func(c): return c.id in r).slice(-3).map(func(c): return "- " + c.title))]
	var p: Node3D = m.me()
	ui.visible = p != null and (m.content == null or m.content.photo_cam == null) and (m.menus == null or m.menus.title_ui == null)
	if p == null or (m.content and (not m.free_play() or not m.save.get("quests", {}).is_empty()) and not story_quiet(m, p)):
		prompt.text = ""
		card.hide()
		near = null
		return
	if spots.is_empty() and cards.size() and m.has_node("World"):
		_resolve(m)
	var here := Vector2(p.global_position.x, p.global_position.z)
	near = null
	for i in spots.size():
		if here.distance_to(spots[i][0]) < spots[i][1]:
			var sy: float = float(spots[i][3]) if spots[i].size() > 3 else INF
			if is_finite(sy) and p.global_position.y < sy - 4.0: continue
			near = i
			break
	if near == null:
		prompt.text = ""
		card.visible = false
		return
	# A ride has one Use prompt. At a window or seat, history remains
	# available a few paces away, outside the interaction radius.
	var hud: Node = m.get_node_or_null("HUD")
	if p.get("parked") or (m.content and (m.content.menu.visible or m.content.talk.visible)) \
			or preload("res://ui/hud.gd").is_prompt(str(m.get("hud_prompt"))) \
			or (hud and hud.get("toast") and hud.toast.visible and hud.toast.modulate.a > 0.05):
		prompt.text = ""
		return
	if explore_busy():  # b35: EXPLORE's overlook / cart / race prompt (or its view pan) owns F here
		prompt.text = ""
		return
	var cs: Array = spots[near][2]
	var c: Dictionary = cs[_next.get(near, 0) % cs.size()]
	var known: bool = "lore:" + str(c.id) in m.save.get("found", [])
	if WAYSIDE.passing(p) or (m.content and m.content.has_method("in_a_task") and m.content.in_a_task()):
		prompt.text = ""
		return
	prompt.text = "F: read about %s%s" % [c.title, "" if known or c.get("solemn", false) else "  (+%d)" % BUCKS]

# Called only if the usual location-specific interactions didn't claim Use.
func read_nearby() -> bool:
	if near == null or prompt.text.is_empty() or explore_busy(): return false
	var cs: Array = spots[near][2]
	var index: int = _next.get(near,0) % cs.size()
	show_card(cs[index])
	_next[near] = (index+1) % cs.size()
	return true

func explore_busy() -> bool:
	var sec: Node = get_tree().get_first_node_in_group("secrets")
	if sec == null: return false
	var lk = sec.get("look")
	return str(sec.get("prompt")) != "" or (lk is Dictionary and not lk.is_empty())

# b32: during Story, landmark cards are readable again whenever nothing else wants F: no conversation,
# no other prompt, no world game or chapter scene, and the rider is not at the current objective.
# (b21 hid them for the whole Story; that left most of the city's history unreachable.)
func story_quiet(m: Node, p: Node3D) -> bool:
	if m.content.talk_npc != "" or m.content.photo_cam != null: return false
	var hp = m.get("hud_prompt")
	if hp is String and preload("res://ui/hud.gd").is_prompt(hp): return false
	var life = m.get("lifestyle")
	if life == null or (life.director and is_instance_valid(life.director.panel)) or not life.concert_return.is_empty(): return false
	var wm = m.get("world_missions")
	if wm and wm.arena and (wm.arena.active() or wm.at_work()): return false
	var guide = life.guide
	if guide and guide.target.is_finite() and Vector2(p.global_position.x - guide.target.x, p.global_position.z - guide.target.z).length() < 40.0: return false
	return true

func source_line(c: Dictionary) -> String:
	return c.get("source_title", c.source_note) + (" · " + c.url if c.has("url") else "")

func show_card(c: Dictionary):
	card.hide()
	var m:Node=ev.main()
	if m and m.has_node("InfoCards"):
		m.get_node("InfoCards").remember("lore:"+c.id,c.title,c.one_liner+"\n\n"+c.detail,source_line(c),false)
	# Info cards stay quiet during Story; show the card as a Greenville note instead.
	if m and m.content and not m.free_play():
		var life = m.get("lifestyle")
		if life and life.guide and life.guide.get("lore_notes"):
			life.guide.lore_notes.show_note({"title": c.title, "text": c.one_liner + " " + c.detail, "source": c.get("source_title", c.source_note)}, "LORE CARD")
	if c.id not in read_ids():
		if c.get("solemn", false):
			# Hard history (segregation, the sit-ins) is read, never paid for.
			if m: m.save.get_or_add("found", []).append("lore:" + c.id)
		else:
			ev.claim("lore:" + c.id, BUCKS, "Lore: " + c.title, "")

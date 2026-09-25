# Lore cards (data/activities/lore.json, docs/CONTENT.md): at a hero landmark, historic marker, neighborhood
# entry or park, "F: read" opens the card (one_liner + detail + source note); the first read of each card pays
# 15 Rabbit Bucks (host-paid, "lore:<id>" in the save's found list). A Lore Log with a completion percentage
# sits under the quest log (J), and the loading screen teaches one lore line. Child of the Events autoload.
extends Node

const BUCKS := 15
const R := {"landmark": 25.0, "neighborhood": 20.0, "park": 40.0}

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
	prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	prompt.add_theme_constant_override("outline_size", 6)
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
		match c.kind:
			"landmark":
				if m.lm.has(c.key): q = Vector2(m.lm[c.key].x, m.lm[c.key].z)
			"neighborhood":
				for np in (m.content.places.get("neighborhoods", []) if m.content else []):
					if np.key == c.key: q = Vector2(np.entry[0], np.entry[1]) if np.has("entry") else Vector2(np.c[0], np.c[1])
			"park":
				var p3 = m.content.place("park:" + c.key) if m.content else null
				if p3 != null: q = Vector2(p3.x, p3.z)
		if q != null:
			by.get_or_add(c.kind + ":" + c.key, [q, R.get(c.kind, 25.0), []])[2].append(c)
	spots = by.values()

func _process(_dt):
	var m: Node = ev.main()
	if m == null:
		return
	if m.menus:  # loading screen: one lore line under the tip
		var l: Control = m.menus.get_node_or_null("Loading")
		if l and l.has_node("Tip") and not l.has_meta("lore") and cards.size():
			l.set_meta("lore", true)
			l.get_node("Tip").text += "\n\n" + loading_line()
	if m.content and log_label == null:  # Lore Log under the quest log
		log_label = Label.new()
		log_label.position = Vector2(0, -8)
		m.content.log_panel.add_child(log_label)
	if log_label and m.content.log_panel.visible:
		var r := read_ids()
		log_label.position.y = m.content.log_panel.size.y + 6
		log_label.text = "LORE LOG %d / %d (%d%%)\n%s" % [r.size(), cards.size(), percent(),
			"\n".join(cards.filter(func(c): return c.id in r).slice(-3).map(func(c): return "- " + c.title))]
	var p: Node3D = m.me()
	ui.visible = p != null and (m.content == null or m.content.photo_cam == null) and (m.menus == null or m.menus.title_ui == null)
	if p == null:
		return
	if spots.is_empty() and cards.size() and m.has_node("World"):
		_resolve(m)
	var here := Vector2(p.global_position.x, p.global_position.z)
	near = null
	for i in spots.size():
		if here.distance_to(spots[i][0]) < spots[i][1]:
			near = i
			break
	if near == null:
		prompt.text = ""
		card.visible = false
		return
	var cs: Array = spots[near][2]
	var c: Dictionary = cs[_next.get(near, 0) % cs.size()]
	prompt.text = "F: read about %s%s" % [c.title, "" if c.id in read_ids() else "  (+%d)" % BUCKS]
	if Input.is_action_just_pressed("use"):
		show_card(c)
		_next[near] = _next.get(near, 0) + 1

func show_card(c: Dictionary):
	card_text.text = "%s\n\n%s\n\n%s\n\nSource: %s" % [c.title.to_upper(), c.one_liner, c.detail, c.source_note]
	card.visible = true
	if c.id not in read_ids():
		ev.claim("lore:" + c.id, BUCKS, "Lore: " + c.title, "")

extends CanvasLayer
## After a game: who came where, and the carrots for it.
signal done(what: String)
const KIT := preload("res://games/kit.gd")
const BUTTON := preload("res://games/button.gd")
const CATALOG := preload("res://games/catalog.gd")
var show_node: Node
var _t := 0.0
var _ok := {}
var _counts := []          # [label, target]

func _ready():
	layer = 20
	var stage: Node = show_node.stage
	var one: bool = show_node.plan.mode == "one"
	var reward: Dictionary = show_node.reward()
	var points: Dictionary = stage.points()
	var places := CATALOG.places(points)
	for s in show_node.seats: s.carrots += reward[s.id]
	var k := 1.0 if show_node.touch else clampf(show_node.hud.root.get_viewport_rect().size.y / 800.0, .7, 2.0)
	var winners: Array = places[0]
	for s in show_node.seats:
		if not stage.av.has(s.id) or stage.has_meta("own_end"): continue
		stage.av[s.id].cheer(s.id in winners)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if show_node.touch: show_node.touch.frame(self, 1040.0, 176.0).add_child(c)
	else: add_child(c)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(8 * k))
	c.add_child(v)
	var by := {}
	for s in show_node.seats: by[s.id] = s
	var title := ""
	if stage.teams: title = "A tie!" if stage.team_score[0] == stage.team_score[1] else KIT.TEAM_NAME[0 if stage.team_score[0] > stage.team_score[1] else 1] + " wins!"
	else: title = (by[winners[0]].name + " wins!") if winners.size() == 1 else "A tie!"
	var tl := KIT.label(title, int(84 * k), KIT.GOLD, true, int(24 * k))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	var list := GridContainer.new()
	var n: int = show_node.seats.size()
	list.columns = 1 if n <= 6 else 2
	list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	list.add_theme_constant_override("h_separation", int(10 * k)); list.add_theme_constant_override("v_separation", int(6 * k))
	v.add_child(list)
	var place := 1
	var i := 0
	for tie in places:
		for id in tie:
			var s = by[id]
			var p := PanelContainer.new()
			var col: Color = KIT.TEAM[s.team] if stage.teams else s.color()
			var st := KIT.card(KIT.PAPER if s.human() else KIT.OAT, int(22 * k), col, 0, int(7 * k))
			st.border_width_left = int(14 * k)
			st.content_margin_left = 26 * k; st.content_margin_right = 18 * k
			p.add_theme_stylebox_override("panel", st)
			p.custom_minimum_size.x = 440 * k if n <= 6 else 380 * k
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", int(12 * k))
			p.add_child(h)
			if not stage.teams:
				var pl := KIT.label(str(place), int(30 * k), KIT.INK, true)
				pl.custom_minimum_size.x = 30 * k
				h.add_child(pl)
			var nm := KIT.label(s.name, int(25 * k), KIT.INK)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(nm)
			if not stage.teams:
				var txt: String = stage.result_text(s) if stage.has_method("result_text") else str(points[id])
				h.add_child(KIT.label(txt, int(22 * k), KIT.INK.lightened(.3)))
			if not one:
				var ca := KIT.label("+0", int(28 * k), KIT.RUST, true)
				h.add_child(ca)
				_counts.append([ca, reward[id]])
				h.add_child(preload("res://games/carrot.gd").make(30 * k))
			list.add_child(p)
			p.modulate.a = 0
			create_tween().tween_property(p, "modulate:a", 1.0, .25).set_delay(.35 + .09 * i)
			i += 1
		place += tie.size()
	var row := BUTTON.row([["a", "Once more"], ["b", "Lobby"]] if one else [["a", "Go on"]], k)
	v.add_child(row)

func _count_up(): pass      # the show knows this board by it

func _process(dt: float):
	_t += dt
	for c in _counts:
		var n := int(minf(1, maxf(0, _t - .9) / .8) * c[1])
		var t := "+%d" % n
		if c[0].text != t:
			c[0].text = t
			show_node.snd.play("coin", null, -8)

func _physics_process(_dt: float):      # buttons are read once per tick, so they are asked for once per tick
	if show_node.remote: return
	if show_node.phase != "places": done.emit(""); return
	if _t < 1.2: return
	for s in show_node.humans():
		if s.hit("b") and show_node.plan.mode == "one": show_node.phase = "ended"; done.emit("lobby"); return
		if s.hit("a"): _ok[s.id] = true
	if not _ok.is_empty() and _t > 1.6 or not show_node.auto.is_empty() and _t > 4 or _t > 40: done.emit("again" if show_node.plan.mode == "one" and show_node.auto.is_empty() else "")

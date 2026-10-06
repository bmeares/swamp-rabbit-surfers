extends RefCounted
# A small spatial design game: place real pieces, keep a walking route open,
# and satisfy the project's relationships. There is no single target layout.
var wm: Node
var cells: Array[Button] = []
var pieces: Array[Button] = []
var undo: Button

func _init(owner_node: Node): wm = owner_node

static func indices(values: Array) -> Array[int]:
	# JSON numbers arrive as floats. Array.has/in distinguishes their Variant
	# type from integer tile indices, so normalize landscape masks centrally.
	var out: Array[int] = []
	for value in values: out.append(int(value))
	return out

static func neighbors(index: int, width: int, height: int) -> Array:
	var out: Array = []
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var p: Vector2i = Vector2i(index % width, index / width) + offset
		if p.x >= 0 and p.x < width and p.y >= 0 and p.y < height: out.append(p.y * width + p.x)
	return out

static func separation(a: int, b: int, width: int) -> int:
	return absi(a % width - b % width) + absi(a / width - b / width)

static func walking_path(sp: Dictionary, positions: Dictionary) -> Array:
	var blocked: Array[int] = indices(sp.get("blocked", [])) + indices(sp.get("reserved", []))
	for value in positions.values(): blocked.append(int(value))
	var first := int(sp.entry)
	var last := int(sp.exit)
	if first in blocked or last in blocked: return []
	var queue: Array = [first]
	var parent := {first: -1}
	while not queue.is_empty():
		var cell := int(queue.pop_front())
		if cell == last:
			var path: Array = []
			while cell >= 0: path.push_front(cell); cell = int(parent[cell])
			return path
		for next in neighbors(cell, int(sp.width), int(sp.height)):
			if next not in blocked and not parent.has(next): parent[next] = cell; queue.append(next)
	return []

static func goals(sp: Dictionary, positions: Dictionary) -> Array:
	var valid := true
	var taken: Array = []
	var fixed: Array[int] = indices(sp.get("blocked", [])) + indices(sp.get("reserved", []))
	for piece in sp.pieces:
		var cell := int(positions.get(piece.id, -1))
		if cell < 0 or cell >= int(sp.width) * int(sp.height) or cell in taken or cell in fixed or cell in [int(sp.entry), int(sp.exit)]: valid = false
		taken.append(cell)
	var out: Array = [{"met": valid, "text": "Place all %d pieces" % sp.pieces.size()}, {"met": not walking_path(sp, positions).is_empty(), "text": "Keep a clear path from IN to OUT"}]
	for rule in sp.rules:
		var a := int(positions.get(rule.a, -1))
		var b := int(sp.entry) if rule.kind == "entry" else int(sp.exit) if rule.kind == "exit" else int(positions.get(rule.get("b", ""), -1))
		var met := a >= 0 and b >= 0
		if met:
			var distance := separation(a, b, int(sp.width))
			met = distance >= int(rule.get("distance", 2)) if rule.kind == "apart" else distance <= int(rule.get("distance", 1))
		out.append({"met": met, "text": rule.label})
	return out

static func valid(sp: Dictionary, positions: Dictionary) -> bool:
	for goal in goals(sp, positions):
		if not goal.met: return false
	return true

func build():
	var sp: Dictionary = wm.session.spec
	wm.session.layout_positions = {}
	var saved: Dictionary = wm.session.saved.get("layout_positions", {})
	for piece in sp.pieces:
		var cell := int(saved.get(piece.id, -1))
		if cell >= 0 and cell < int(sp.width) * int(sp.height): wm.session.layout_positions[piece.id] = cell
	wm.session.layout_history = wm.session.saved.get("layout_history", []).duplicate(true)
	wm.session.layout_selected = sp.pieces[0].id
	wm._activity_header()
	wm._label("Choose a piece, then a tile. Move pieces as often as you like. The highlighted path shows where people can walk.")
	var inventory := GridContainer.new()
	inventory.columns = 2
	wm.main.lifestyle.column.add_child(inventory)
	for piece in sp.pieces:
		var button := Button.new()
		button.text = piece.name
		button.custom_minimum_size.y = 44 * wm._dp()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(select.bind(piece.id))
		inventory.add_child(button)
		pieces.append(button)
	var grid := GridContainer.new()
	grid.columns = int(sp.width)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	wm.main.lifestyle.column.add_child(grid)
	for i in int(sp.width) * int(sp.height):
		var button := Button.new()
		button.custom_minimum_size = Vector2(48, 50) * wm._dp()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", int(14 * wm._dp()))
		button.pressed.connect(place_piece.bind(i))
		grid.add_child(button)
		cells.append(button)
	wm.need_label = wm._label("")
	undo = wm._button("Undo placement", undo_move)
	wm._button("Clear this layout", reset)
	wm.hint_label = wm._label(sp.get("brief", ""), Color("b7c9bd"))
	wm.submit_button = wm._button(sp.get("submit", "Open this layout"), finish)
	update()

func select(id: String):
	if not wm._session_valid(): return
	wm.session.layout_selected = id
	update()

func place_piece(cell: int):
	if not wm._session_valid(): return
	var sp: Dictionary = wm.session.spec
	var fixed: Array[int] = indices(sp.get("blocked", [])) + indices(sp.get("reserved", []))
	if cell < 0 or cell >= int(sp.width) * int(sp.height) or cell in fixed or cell in [int(sp.entry), int(sp.exit)]:
		wm.hint_label.text = "Keep the marked entrance, exit and fixed landscape clear. Choose an open tile."
		return
	var positions: Dictionary = wm.session.layout_positions
	var selected: String = wm.session.layout_selected
	if int(positions.get(selected, -1)) == cell: return
	wm.session.layout_history.append(positions.duplicate())
	if wm.session.layout_history.size() > 64: wm.session.layout_history.pop_front()
	var previous := int(positions.get(selected, -1))
	for id in positions.keys():
		if int(positions[id]) == cell:
			if previous >= 0: positions[id] = previous
			else: positions.erase(id)
	positions[selected] = cell
	wm.hint_label.text = "Placement saved. You can move this piece again or choose another."
	update()
	wm._store_work()

func undo_move():
	if not wm._session_valid() or wm.session.layout_history.is_empty(): return
	wm.session.layout_positions = wm.session.layout_history.pop_back()
	update()
	wm._store_work()

func reset():
	if not wm._session_valid(): return
	wm.session.layout_history.append(wm.session.layout_positions.duplicate())
	if wm.session.layout_history.size() > 64: wm.session.layout_history.pop_front()
	wm.session.layout_positions = {}
	update()
	wm._store_work()

func update():
	var sp: Dictionary = wm.session.spec
	var positions: Dictionary = wm.session.layout_positions
	var path := walking_path(sp, positions)
	var blocked := indices(sp.get("blocked", []))
	var reserved := indices(sp.get("reserved", []))
	for i in cells.size():
		var button := cells[i]
		button.text = "IN" if i == int(sp.entry) else "OUT" if i == int(sp.exit) else "River" if i in blocked else "Fixed" if i in reserved else "Path" if i in path else "·"
		button.modulate = Color("8dc8de") if i in blocked else Color("b5d8b6") if i in path else Color.WHITE
		for piece in sp.pieces:
			if int(positions.get(piece.id, -1)) == i:
				button.text = piece.get("short", piece.name)
				button.modulate = Color("efc77d") if piece.id == wm.session.layout_selected else Color("d3bd97")
	for i in pieces.size():
		var piece: Dictionary = sp.pieces[i]
		pieces[i].text = ("→ " if piece.id == wm.session.layout_selected else "") + piece.name + (" ✓" if positions.has(piece.id) else "")
	var checks := goals(sp, positions)
	var text: Array[String] = []
	var met := 0
	var next := "Ready · Open your design below."
	for goal in checks:
		if goal.met: met += 1
		elif next.begins_with("Ready"): next = goal.text
		text.append(("✓ " if goal.met else "○ ") + goal.text)
	wm.need_label.text = "\n".join(text)
	wm.status_label.text = "%d/%d goals met\n%s" % [met, checks.size(), next]
	wm.activity_progress.max_value = checks.size()
	wm.activity_progress.value = met
	wm.submit_button.disabled = met != checks.size()
	undo.disabled = wm.session.layout_history.is_empty()

func finish():
	if wm._session_valid() and valid(wm.session.spec, wm.session.layout_positions): wm._finish_activity("Your layout works: the path is clear and every project goal is met.")

extends PanelContainer
# One live model, a compact category picker and paged products; no long catalogue scroll.
# b32: Ride kit (bike/skate/scooter add-ons) and worn accessories, permanent upgrades beside the classic
# perks under Gear, earned-only items shown with what unlocks them, and a Collection shortcut.
const GEAR = preload("res://player/gear_visuals.gd")
const ICONS = preload("res://ui/icons.gd")
const TAG_GOLD := Color("e9bf72")
const TAG_INK := Color("1d1209")
# b37: the price tag under the item: a luggage-tag shape with the Rabbit Bucks coin. States: price (gold, or brown with
# "need N more" when short), owned (green check), locked (padlock, the reason is spelled out below in the detail).
class Tag extends Control:
	var kind := "price"
	var text := ""
	var ok := true
	var dp := 1.0
	func _init():
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	func set_tag(k: String, t: String, can: bool, scale := 1.0):
		kind = k; text = t; ok = can; dp = scale
		var font := get_theme_font("font", "Label")
		var h := 46.0 * dp
		custom_minimum_size = Vector2(h * .5 + 14 * dp + h * .6 + 10 * dp + font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * dp)).x + 22 * dp, h)
		queue_redraw()
	func _draw():
		var w := size.x
		var h := size.y
		var point := h * .5
		var fill := TAG_GOLD
		var line := Color("fff0c4")
		var ink := TAG_INK
		var icon := "bucks"
		if kind == "owned": fill = Color("3f7a5a"); line = Color("a8e0b8"); ink = Color("f4ecd6"); icon = "check"
		elif kind == "locked": fill = Color("4a3d33"); line = Color("c9ab78"); ink = Color("f4e3c2"); icon = "lock"
		elif not ok: fill = Color("5b3a2b"); line = Color("e08f6f"); ink = Color("ffd9b8")
		var pts := PackedVector2Array([Vector2(0, h * .5), Vector2(point, 1), Vector2(w - 6 * dp, 1), Vector2(w - 1, 6 * dp), Vector2(w - 1, h - 6 * dp), Vector2(w - 6 * dp, h - 1), Vector2(point, h - 1)])
		draw_colored_polygon(pts + PackedVector2Array([]), fill)
		draw_polyline(pts + PackedVector2Array([pts[0]]), line, 2.0 * dp, true)
		draw_circle(Vector2(point * .95, h * .5), 4.5 * dp, Color("14251f"))
		var isz := int(h * .6)
		var ix := point + 10 * dp
		var tex: Texture2D = ICONS.texture("bucks", isz, Color("f6c24f"), Color("fff0c4")) if icon == "bucks" else ICONS.texture(icon, isz, ink, ink)
		draw_texture(tex, Vector2(ix, (h - isz) * .5))
		var font := get_theme_font("font", "Label")
		var fs := int(22 * dp)
		draw_string(font, Vector2(ix + isz + 8 * dp, h * .5 + fs * .34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
const CATEGORIES := ["Gear", "Vehicles", "Clothing", "Accessories", "Ride kit"]
var life: Node
var index := 0
var category := "Gear"
var items: Array = []
var title: Label
var detail: Label
var purchase: Button
var preview_camera: Camera3D
var viewport: SubViewport
var model: Node3D
var elapsed := 0.0
var brand: Label
var balance: Label
var tag: Tag
var content: VBoxContainer
var tab_buttons := {}
var base_yaw := PI
var preview_box: SubViewportContainer
var lock_overlay: Control
func _ready():
	name = "ReedyRides"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
	theme = life.main.menus.touch_theme(dp)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("14251f")
	style.border_color = Color("e4bc75")
	style.set_border_width_all(1)
	style.set_content_margin_all(16 * dp)
	add_theme_stylebox_override("panel", style)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10 * dp)
	add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	# top left: the Rabbit Bucks balance chip (coin + amount), always visible
	var chip := PanelContainer.new()
	var chip_style := StyleBoxFlat.new()
	chip_style.bg_color = Color("0d1a15")
	chip_style.border_color = Color("e4bc75")
	chip_style.set_border_width_all(1)
	chip_style.set_corner_radius_all(20)
	chip_style.content_margin_left = 8
	chip_style.content_margin_right = 14
	chip_style.content_margin_top = 4
	chip_style.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", chip_style)
	chip.name = "BalanceChip"
	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", int(8 * dp))
	chip.add_child(chip_row)
	var coin := TextureRect.new()
	coin.texture = ICONS.texture("bucks", int(30 * dp), Color("f6c24f"), Color("fff0c4"))
	coin.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	chip_row.add_child(coin)
	balance = Label.new()
	balance.name = "Balance"
	balance.add_theme_font_size_override("font_size", int(22 * dp))
	balance.add_theme_color_override("font_color", Color("ffe3a0"))
	chip_row.add_child(balance)
	chip.tooltip_text = "Rabbit Bucks"
	header.add_child(chip)
	var gap := Control.new()
	gap.custom_minimum_size.x = 16
	header.add_child(gap)
	brand = Label.new()
	brand.text = "Reedy Rides"
	brand.theme_type_variation = "Heading"
	brand.add_theme_font_size_override("font_size", int(26 * dp))
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(brand)
	var coll := add_button(header,"Collection",func(): life.open_collection())
	coll.size_flags_horizontal = Control.SIZE_FILL
	coll.custom_minimum_size.x = 150
	var close := add_button(header,"Close",life.close_panel)
	close.size_flags_horizontal = Control.SIZE_FILL
	close.custom_minimum_size.x = 150
	var tabs := HBoxContainer.new()
	content.add_child(tabs)
	var group := ButtonGroup.new()
	for key in CATEGORIES + (["Interior Design"] if _home() else []):
		var t := add_button(tabs,key,func(): category = key; index = 0; refresh())
		t.toggle_mode = true
		t.button_group = group
		t.theme_type_variation = "ChipButton"
		t.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab_buttons[key] = t
	var travel_tip := Label.new()
	travel_tip.name = "TravelUpgradeTip"
	travel_tip.text = "Ears: extra hops. Tails: longer sprints. Legs: faster sprints. Gear applies automatically."
	travel_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	travel_tip.add_theme_color_override("font_color", Color("ffe3a0"))
	content.add_child(travel_tip)
	# b40 MOVE: the preview sits in a box with a padlock overlay for items that aren't unlocked yet (dimmed model)
	var box := Control.new()
	box.name = "PreviewBox"
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 120
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(box)
	var preview := SubViewportContainer.new()
	preview.stretch = true
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(preview)
	preview_box = preview
	lock_overlay = Control.new()
	lock_overlay.name = "LockOverlay"
	lock_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lock_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_overlay.visible = false
	lock_overlay.draw.connect(_draw_lock)
	box.add_child(lock_overlay)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview.add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("203d34")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .8
	viewport.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40,-30,0)
	viewport.add_child(light)
	var camera := Camera3D.new()
	preview_camera = camera
	viewport.add_child(camera)
	camera.position = Vector3(2.8,2,3.5)
	camera.look_at(Vector3(0,1,0))
	camera.fov = 42
	tag = Tag.new()
	tag.name = "PriceTag"
	content.add_child(tag)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",int(22 * dp))
	content.add_child(title)
	detail = Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(detail)
	var controls := HBoxContainer.new()
	content.add_child(controls)
	add_button(controls,"‹ Previous",func(): index = wrapi(index-1,0,items.size()); refresh())
	purchase = add_button(controls,"Buy",_primary)
	var next_b := add_button(controls,"Next ›",func(): index = wrapi(index+1,0,items.size()); refresh())
	refresh()
	get_viewport().size_changed.connect(layout)
	layout()
	# b93: a pad lands on the item's own action (Buy / Wear, else Next), not the header's Collection link
	if is_inside_tree(): (purchase if not purchase.disabled else next_b).grab_focus()
	ControllerUI.focus_screen(self)
func add_button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 48
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	parent.add_child(b)
	return b
func in_category(it: Dictionary) -> bool:
	match category:
		"Vehicles": return it.kind == "vehicle"
		"Clothing": return it.kind == "outfit"
		"Gear": return it.kind in ["perk","upgrade"]
		"Ride kit": return it.kind == "accessory" and str(it.slot) in GEAR.RIDE_SLOTS
	return it.kind not in ["vehicle","outfit","perk","upgrade"] and not (it.kind == "accessory" and str(it.slot) in GEAR.RIDE_SLOTS)
# b93: opened after a story chapter (lifestyle.shop), the store starts on that chapter's new ride. Call before _ready.
func focus_vehicle(id: String):
	category = "Vehicles"
	index = maxi(0, life.catalog.store.filter(in_category).find_custom(func(it): return it.id == id))
func worn(it: Dictionary) -> bool:
	return it.kind == "accessory" and GEAR.equipped(life.main.PLAYER.saved_look(life.main.save), str(it.slot)) == it.id
# b35 integration: EXPLORE's Swamp Rabbit ears are sold here too, beside the Ear Keeper's Cart on the sidewalk (same
# three ears, same rising prices, one owner: the "rabbit_ears" node). A no-op when that node is absent.
func _ears() -> Node:
	return get_tree().get_first_node_in_group("rabbit_ears") if is_inside_tree() else null
func _ear_item() -> Dictionary:
	var e := _ears()
	if e == null or not e.has_method("next_price"): return {}
	var price: int = e.next_price()
	return {"id": "rabbit_ear", "kind": "ear", "name": "Swamp Rabbit ear", "price": maxi(price, 0), "sold_out": price < 0,
		"owned_n": int(e.count()) if e.has_method("count") else 0,
		"description": "Each ear adds one midair hop on foot (press Jump again in the air). The Ear Keeper's three ears, also sold at the cart outside."}
func _tail_item() -> Dictionary:
	var t := get_tree().get_first_node_in_group("rabbit_tails") if is_inside_tree() else null
	if t == null: return {}
	var price: int = t.next_price()
	return {"id": "rabbit_tail", "kind": "tail", "name": "Swamp Rabbit tail", "price": maxi(price, 0), "sold_out": price < 0,
		"owned_n": t.count(), "description": "Each tail adds a full sprint ring. Rings drain one at a time; sprint and recovery perks affect every ring. Find tails around Greenville and earn them from friends' missions too."}

func _leg_item() -> Dictionary:
	var legs := get_tree().get_first_node_in_group("rabbit_legs") if is_inside_tree() else null
	if legs == null: return {}
	var price: int = legs.next_price()
	return {"id":"rabbit_legs", "kind":"legs", "name":"Swamp Rabbit Legs", "price":maxi(price,0), "sold_out":price<0,
		"owned_n":legs.count(), "description":"+5% sprint speed per pair, on foot or on wheels. Earn pairs from missions or find them around Greenville."}

# Cottage decor is sold in the Interior Design department, linked from the Cottage Catalog. One
# owner: the "home" node (home/home.gd buy / store_items / preview / lock_reason). Bought pieces go to its storage.
func _home() -> Node:
	return get_tree().get_first_node_in_group("home") if is_inside_tree() else null
func _decor_items() -> Array:
	var h := _home()
	if h == null or not h.has_method("store_items"): return []
	return h.store_items().map(func(it): return {"id": it.id, "kind": "decor", "name": it.name, "price": int(it.price), "description": it.desc, "cat": it.cat})
func _refresh_decor(it: Dictionary):
	var h := _home()
	var bucks: int = int(life.main.save.get("bucks",0))
	var n: int = h.owned_n(str(it.id))
	var lock: String = h.lock_reason()
	title.text = "%s · %d / %d" % [it.name,index+1,items.size()]
	_set_tag("locked" if lock != "" else "price", int(it.price), bucks, lock != "", "Locked", n)
	detail.text = (lock + "\n" if lock != "" else "") + "%s · %s Delivered to your cottage's storage; place it from Decorate at home." % [it.cat, it.description]
	purchase.text = "Buy for your cottage" if lock == "" else "Locked"
	_show_lock(lock != "")
	purchase.disabled = lock != "" or (bucks < int(it.price) and not life.main.free_play())
	if is_instance_valid(model): model.free()
	var pv: Dictionary = h.preview(str(it.id))
	model = pv.model
	viewport.add_child(model)
	preview_camera.position = pv.camera
	preview_camera.look_at(pv.target)
	preview_camera.fov = pv.fov
	base_yaw = PI * 0.15
func _primary():
	if items.is_empty(): return
	var it: Dictionary = items[index]
	if it.kind == "decor":
		var why: String = _home().buy(str(it.id))
		if why != "": life.main.msg = why
		refresh()
		return
	if it.kind in ["ear", "tail", "legs"]:
		get_tree().call_group({"tail":"rabbit_tails", "ear":"rabbit_ears", "legs":"rabbit_legs"}[it.kind], "buy")
		refresh()
		return
	if it.kind == "accessory" and (it.id in life.main.save.get("owned",[]) or life.main.save.get("free_play",false)):
		life.equip_item(it, not worn(it))
	else:
		life.buy_item(it)
# One place for the price tag, the balance chip and the detail colour. why = the label shown when locked.
func _set_tag(state: String, price: int, bucks: int, is_locked: bool, why: String, owned_n := 0):
	var dp := _dp()
	if state == "owned": tag.set_tag("owned", why, true, dp)
	elif state == "locked": tag.set_tag("locked", why, false, dp)
	else:
		var can: bool = bucks >= price
		tag.set_tag("price", str(price) + ("" if can else "  ·  need %d more" % (price - bucks)), can, dp)
	detail.add_theme_color_override("font_color", Color("ffcf8a") if is_locked else Color("f2e8d2"))
func _dp() -> float:
	return preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
func refresh():
	if is_instance_valid(balance): balance.text = str(int(life.main.save.get("bucks", 0)))
	for k in tab_buttons: tab_buttons[k].set_pressed_no_signal(k == category)
	items = life.catalog.store.filter(in_category) if category != "Interior Design" else _decor_items()
	if category == "Gear":
		var ear := _ear_item()
		if not ear.is_empty(): items.push_front(ear)
		var tail := _tail_item()
		if not tail.is_empty(): items.push_front(tail)
		var legs := _leg_item()
		if not legs.is_empty(): items.push_front(legs)
	if items.is_empty(): return
	index = clampi(index,0,items.size()-1)
	var it: Dictionary = items[index]
	if it.kind in ["ear", "tail", "legs"]:
		_refresh_ear(it)
		return
	if it.kind == "decor":
		_refresh_decor(it)
		return
	var owned: bool = it.id in life.main.save.get("owned",[])
	var bucks: int = int(life.main.save.get("bucks",0))
	var locked: String = life.progression.lock_reason(it)
	title.text = "%s · %d / %d" % [it.name,index+1,items.size()]
	if owned: _set_tag("owned", 0, bucks, false, "In your collection")
	else: _set_tag("locked" if locked != "" else "price", int(it.price), bucks, locked != "", "Earned in play" if it.has("unlock") else "Locked")
	detail.text = locked if (locked != "" and not owned) else ""
	if it.get("description", "") != "": detail.text += ("\n" if detail.text != "" else "") + str(it.get("description", ""))
	if it.kind == "accessory" and not it.get("modes", []).is_empty(): detail.text += " Works with: " + ", ".join(it.modes.map(func(m): return str(m).replace("_"," "))) + "."
	var fx: Array = life.progression.effect_lines(it) if life.progression.has_method("effect_lines") else []
	if not fx.is_empty(): detail.text += "\n" + "\n".join(fx)  # b40 MOVE: before -> after numbers
	if it.kind == "accessory" and (owned or life.main.save.get("free_play",false)):
		purchase.text = "Take off" if worn(it) else ("Wear" if owned else "Try on (Free Play)")
		purchase.disabled = false
	else:
		purchase.text = "Owned" if owned and it.kind in ["vehicle","perk","upgrade"] else "Equip" if owned else ("Earned in play" if it.has("unlock") else "Locked") if locked != "" else "Buy"
		purchase.disabled = (owned and it.kind in ["vehicle","perk","upgrade"]) or (not owned and (locked != "" or bucks < int(it.price)))
		if not owned and locked != "" and locked == life.progression.vehicle_lock(it): purchase.text = locked.trim_suffix(".")  # b40: "Unlock the jetpack first"
	if is_instance_valid(model): model.free()
	var view: Dictionary = preload("res://ui/gear_preview.gd").build(life, it)
	model = view.model
	viewport.add_child(model)
	preview_camera.position = view.camera
	preview_camera.look_at(view.target)
	preview_camera.fov = view.fov
	base_yaw = view.yaw
	preload("res://ui/gear_preview.gd").play(view)
	_show_lock(locked != "" and not owned)
func _show_lock(on: bool):
	if lock_overlay == null: return
	lock_overlay.visible = on
	preview_box.modulate = Color(0.42, 0.42, 0.42) if on else Color.WHITE
	lock_overlay.queue_redraw()
# A padlock over the dimmed model: a cream body with a keyhole and a gold shackle, on a soft dark disc.
func _draw_lock():
	var c := lock_overlay.size * 0.5
	var r := clampf(minf(lock_overlay.size.x, lock_overlay.size.y) * 0.16, 22.0, 64.0)
	lock_overlay.draw_circle(c, r * 1.25, Color(0.05, 0.09, 0.07, 0.55))
	lock_overlay.draw_arc(c + Vector2(0, -r * 0.18), r * 0.42, PI, TAU, 24, Color("e4bc75"), maxf(3.0, r * 0.16), true)
	for x in [-r * 0.42, r * 0.42]:
		lock_overlay.draw_line(c + Vector2(x, -r * 0.2), c + Vector2(x, r * 0.05), Color("e4bc75"), maxf(3.0, r * 0.16), true)
	var body := StyleBoxFlat.new()
	body.bg_color = Color("f4e3c2")
	body.set_corner_radius_all(int(r * 0.18))
	body.border_color = Color("c9ab78")
	body.set_border_width_all(2)
	body.anti_aliasing = true
	lock_overlay.draw_style_box(body, Rect2(c + Vector2(-r * 0.62, -r * 0.02), Vector2(r * 1.24, r * 0.86)))
	lock_overlay.draw_circle(c + Vector2(0, r * 0.32), r * 0.12, Color("4a3d33"))
	lock_overlay.draw_line(c + Vector2(0, r * 0.36), c + Vector2(0, r * 0.6), Color("4a3d33"), maxf(2.0, r * 0.09), true)
func _refresh_ear(it: Dictionary):
	var bucks: int = int(life.main.save.get("bucks",0))
	title.text = "%s · %d / %d" % [it.name,index+1,items.size()]
	if it.sold_out: _set_tag("owned", 0, bucks, false, "Cart sold out")
	else: _set_tag("price", int(it.price), bucks, false, "")
	detail.text = "%d %s found\n%s" % [it.owned_n, {"tail":"tails", "ear":"ears", "legs":"pairs"}[it.kind], str(it.description)]
	purchase.text = "Sold out" if it.sold_out else "Buy"
	_show_lock(false)
	purchase.disabled = it.sold_out or bucks < int(it.price)
	if is_instance_valid(model): model.free()
	model = Node3D.new()
	if it.kind == "tail": preload("res://explore/rabbit_tails.gd").rabbit_mesh(model, Vector3(0, 0.6, 0), 1.6)
	elif it.kind == "legs": preload("res://explore/rabbit_legs.gd").legs_mesh(model, Vector3(0, 0.6, 0), 1.6)
	else: preload("res://explore/glint.gd").ear_mesh(model, Vector3(0, 0.6, 0), 2.2, 0.9)
	viewport.add_child(model)
	preview_camera.fov = 36
	_frame_model(model, Vector3(0, 1.3, 2.6), Vector3(0, 1.0, 0))
	base_yaw = 0.0 if it.kind == "tail" else PI  # the warm inner face toward the camera

# b93: fit the turning model inside the preview (the legs ran off the bottom of the frame at the old fixed pose): the
# camera keeps the old direction and backs off until the model's bounding sphere fits the vertical field of view.
func _frame_model(m: Node3D, eye: Vector3, at: Vector3):
	var box := AABB()
	var first := true
	var inv := m.global_transform.affine_inverse()
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (inv * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		preview_camera.position = eye
		preview_camera.look_at(at)
		return
	var c: Vector3 = m.transform * box.get_center()
	var r: float = maxf(0.05, box.size.length() * 0.5)
	var dist: float = maxf((eye - at).length(), r / sin(deg_to_rad(preview_camera.fov * 0.5)) * 1.08)
	preview_camera.position = c + (eye - at).normalized() * dist
	preview_camera.look_at(c)
func _process(dt):
	elapsed += dt
	if is_instance_valid(model): model.rotation.y = base_yaw - .6 + sin(elapsed*.4)*.5

func layout():
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
	theme = life.main.menus.touch_theme(dp)
	brand.add_theme_font_size_override("font_size",int(24*dp))
	title.add_theme_font_size_override("font_size",int(21*dp))
	for button in find_children("*","Button",true,false): button.custom_minimum_size.y = 44*dp
	# b93: a phone in landscape (~420 design px tall at its touch scale) pushed Previous / Buy / Next off the bottom edge.
	# Short screens drop the gear tip line and tighten the rows so the item's own actions always stay on screen.
	var compact: bool = get_viewport().get_visible_rect().size.y / dp < 560.0
	var tip: Control = content.get_node_or_null("TravelUpgradeTip")
	if tip: tip.visible = not compact
	content.add_theme_constant_override("separation", int((5 if compact else 10) * dp))
	var box: Control = content.get_node_or_null("PreviewBox")
	if box: box.custom_minimum_size.y = 72 if compact else 120

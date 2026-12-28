extends PanelContainer
const WALLET := preload("res://ride_wallet.gd")
const PAPER = preload("res://ui/palette.gd")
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
		if kind == "owned": fill = PAPER.MOSS; line = PAPER.OAT; ink = PAPER.PAPER; icon = "check"
		elif kind == "locked": fill = Color("4a3d33"); line = Color("c9ab78"); ink = Color("f4e3c2"); icon = "lock"
		elif not ok: fill = Color("5b3a2b"); line = Color("e08f6f"); ink = Color("ffd9b8")
		var pts := PackedVector2Array([Vector2(0, h * .5), Vector2(point, 1), Vector2(w - 6 * dp, 1), Vector2(w - 1, 6 * dp), Vector2(w - 1, h - 6 * dp), Vector2(w - 6 * dp, h - 1), Vector2(point, h - 1)])
		draw_colored_polygon(pts + PackedVector2Array([]), fill)
		draw_polyline(pts + PackedVector2Array([pts[0]]), line, 2.0 * dp, true)
		draw_circle(Vector2(point * .95, h * .5), 4.5 * dp, PAPER.INK)
		var isz := int(h * .6)
		var ix := point + 10 * dp
		var tex: Texture2D = ICONS.texture("bucks", isz, Color("f6c24f"), Color("fff0c4")) if icon == "bucks" else ICONS.texture(icon, isz, ink, ink)
		draw_texture(tex, Vector2(ix, (h - isz) * .5))
		var font := get_theme_font("font", "Label")
		var fs := int(22 * dp)
		draw_string(font, Vector2(ix + isz + 8 * dp, h * .5 + fs * .34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
const CATEGORIES := ["Gear", "Vehicles", "Clothing", "Accessories", "Ride kit"]
const BUY := "Buy"
const BUY_DECOR := "Buy for your cottage"
const RIDE := "Ride it now"
var life: Node
var first_ride := ""   # a chapter's prize: the shop opens on it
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
var _show_feet := false
var _rest_yaw := 0.
var _min_aspect := .82
var _shadow_width := .38
var _floor_line := .855
var preview_box: SubViewportContainer
var lock_overlay: Control
var cover := PanelContainer.new()
var tabs := GridContainer.new()
var holder := Control.new()
var shelf := preload("res://ui/touch_scroll.gd").new()
var notes := VBoxContainer.new()
var pager := Label.new()
var tray := HBoxContainer.new()
var bottom := HBoxContainer.new()
var prev_b: Button
var next_b: Button
var studio := Control.new()
var shadow := Control.new()
var stage_hint := Label.new()
var _touch_id := -1
var _grabbing := false
var _idle := 5.
var _lens := 42.
var _last := ""
var _sure := ""        # what the button said before it asked "Yes, buy for 250"; "" while it is not asking
var _category_index := {}
var _wallet_dirty := false
var _shown_bucks := -1
var _shown_owned := -1
var _shown_pending := false
var _shown_ride := false
const ART = preload("res://ui/hud_art.gd")

func _ready():
	name = "ReedyRides"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	var dp := _dp()
	theme = life.main.menus.touch_theme(dp)
	add_child(holder)
	var room := TextureRect.new()
	room.name = "FittingRoom"
	room.texture = preload("res://ui/bike_shop.png")
	room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(room)
	_build_preview()
	holder.add_child(cover)
	cover.name = "Shop"
	content = VBoxContainer.new()
	cover.add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	brand = Label.new()
	brand.text = "Reedy Rides"
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ART.type(brand,ART.heading(),31,PAPER.PAPER)
	header.add_child(brand)
	var chip := PanelContainer.new()
	chip.name = "BalanceChip"
	chip.tooltip_text = "Rabbit Bucks"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel",ART.MENUS._box(PAPER.INK,PAPER.EDGE,1,20,12,4))
	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation",6)
	chip.add_child(chip_row)
	var coin := TextureRect.new()
	coin.texture = ICONS.texture("bucks",24,PAPER.HONEY,PAPER.GOLD)
	coin.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	chip_row.add_child(coin)
	balance = Label.new()
	balance.name = "Balance"
	ART.type(balance,ART.bold(),20,PAPER.GOLD)
	chip_row.add_child(balance)
	header.add_child(chip)
	tabs.name = "Departments"
	tabs.columns = 3
	tabs.set_meta("pad_tabs",true)
	tabs.add_theme_constant_override("h_separation",5)
	tabs.add_theme_constant_override("v_separation",5)
	content.add_child(tabs)
	var group := ButtonGroup.new()
	for key in CATEGORIES + (["Interior Design"] if _home() else []):
		var t := add_button(tabs, "Home" if key == "Interior Design" else key, _open_department.bind(key))
		t.name = str(key).replace(" ", "")+"Tab"
		t.toggle_mode = true
		t.button_group = group
		t.theme_type_variation = "ChipButton"
		t.alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.accessibility_name = key
		for state in ["pressed","hover_pressed"]:
			t.add_theme_stylebox_override(state,ART.MENUS._box(PAPER.HONEY,PAPER.GOLD,2,14,5,4))
			t.add_theme_color_override("font_"+state+"_color",PAPER.INK)
		tab_buttons[key] = t
	shelf.name = "Product"
	shelf.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shelf.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shelf.follow_focus = true
	content.add_child(shelf)
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notes.alignment = BoxContainer.ALIGNMENT_CENTER
	shelf.add_child(notes)
	ART.type(pager,ART.bold(),15,PAPER.HONEY)
	pager.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notes.add_child(pager)
	title = Label.new()
	ART.type(title,ART.heading(),27,PAPER.PAPER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notes.add_child(title)
	detail = Label.new()
	ART.type(detail,ART.body(),18,PAPER.PAPER)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notes.add_child(detail)
	tag = Tag.new()
	tag.name = "PriceTag"
	notes.add_child(tag)
	tray.name = "ItemActions"
	tray.add_theme_constant_override("separation",6)
	content.add_child(tray)
	prev_b = add_button(tray,"",_browse.bind(-1))
	purchase = add_button(tray,BUY,_press)
	purchase.focus_exited.connect(_calm)
	purchase.name = "Purchase"
	purchase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next_b = add_button(tray,"",_browse.bind(1))
	for arrow in [prev_b,next_b]:
		arrow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.name = "BackAndCollection"
	content.add_child(bottom)
	var close := add_button(bottom,"Close",life.close_panel)
	close.icon = ICONS.texture("back",20,PAPER.HONEY)
	var coll := add_button(bottom,"Collection",func(): life.open_collection())
	coll.icon = ICONS.texture("collection",20,PAPER.HONEY)
	# Free Play already owns every travel upgrade. Open on something the
	# rider can actually wear. The chapter reward flow always starts on Gear.
	if life.main.free_play() and category == "Gear": category = "Clothing"
	if first_ride != "":
		var rides: Array = life.catalog.store.filter(func(it): return it.kind == "vehicle")
		var at: int = rides.find_custom(func(it): return str(it.get("value",it.id)) == first_ride)
		if at >= 0: category = "Vehicles"; index = at
	layout()
	refresh()
	var gp = life.main.get("_guest_progress")
	if gp and gp.has_signal("updated") and not gp.updated.is_connected(_on_wallet_updated):
		gp.updated.connect(_on_wallet_updated)
	get_viewport().size_changed.connect(layout)
	(purchase if purchase.text == RIDE else next_b).grab_focus()  # never on Buy: the A that closed the last card must not spend anything
	ControllerUI.focus_screen(self)

func _exit_tree():
	if life != null and is_instance_valid(life.main):
		var gp = life.main.get("_guest_progress")
		if gp and gp.has_signal("updated") and gp.updated.is_connected(_on_wallet_updated):
			gp.updated.disconnect(_on_wallet_updated)

func _item_pending(it: Dictionary) -> bool:
	if WALLET.pending(life.main, "store/" + str(it.id)): return true
	return it.kind == "vehicle" and WALLET.pending(life.main, "ride/" + str(it.get("value", it.id)))

func _record_wallet():
	if life == null or not is_instance_valid(life.main): return
	_shown_bucks = WALLET.available(life.main, life.main.save)
	_shown_owned = life.main.save.get("owned", []).size()
	if items.is_empty() or index < 0 or index >= items.size():
		_shown_pending = false
		_shown_ride = false
		return
	var it: Dictionary = items[index]
	_shown_pending = _item_pending(it)
	_shown_ride = it.kind == "vehicle" and _can_ride(str(it.get("value", it.id)))

func _wallet_changed() -> bool:
	if life == null or not is_instance_valid(life.main): return false
	if WALLET.available(life.main, life.main.save) != _shown_bucks: return true
	if life.main.save.get("owned", []).size() != _shown_owned: return true
	if items.is_empty() or index < 0 or index >= items.size(): return false
	var it: Dictionary = items[index]
	if _item_pending(it) != _shown_pending: return true
	return it.kind == "vehicle" and _can_ride(str(it.get("value", it.id))) != _shown_ride

func _on_wallet_updated():
	if _wallet_dirty or not is_inside_tree() or is_queued_for_deletion(): return
	_wallet_dirty = true
	_apply_wallet_update.call_deferred()

func _apply_wallet_update():
	if not _wallet_dirty: return
	_wallet_dirty = false
	if not is_inside_tree() or is_queued_for_deletion(): return
	refresh()

func _build_preview():
	studio.name = "PreviewBox"
	studio.mouse_filter = Control.MOUSE_FILTER_STOP
	studio.mouse_default_cursor_shape = Control.CURSOR_DRAG
	studio.gui_input.connect(_turn)
	holder.add_child(studio)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.set_anchors_preset(Control.PRESET_FULL_RECT)
	shadow.draw.connect(_draw_pedestal)
	shadow.resized.connect(shadow.queue_redraw)
	studio.add_child(shadow)
	preview_box = SubViewportContainer.new()
	preview_box.stretch = true
	preview_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	studio.add_child(preview_box)
	lock_overlay = Control.new()
	lock_overlay.name = "LockOverlay"
	lock_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	lock_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_overlay.visible = false
	lock_overlay.draw.connect(_draw_lock)
	studio.add_child(lock_overlay)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	preview_box.add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("ffe9d9")
	env.environment.ambient_light_energy = .78
	viewport.add_child(env)
	for angle in [Vector3(-35,118,0),Vector3(-32,-22,0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = angle
		light.light_color = Color("fff0de")
		light.light_energy = .76 if angle.y>0 else .90
		viewport.add_child(light)
	preview_camera = Camera3D.new()
	viewport.add_child(preview_camera)
	preview_camera.position = Vector3(2.8,2,3.5)
	preview_camera.look_at(Vector3(0,1,0))
	preview_box.resized.connect(_set_lens)
	stage_hint.text = {"pad":"Right stick to turn","touch":"Drag to turn"}.get(preload("res://ui/input_prompts.gd").device(),"Drag or Q / E to turn")
	ART.type(stage_hint,ART.bold(),16,PAPER.PAPER)
	stage_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_hint.add_theme_stylebox_override("normal",ART.sign(Color(PAPER.INK,.84),16,14,5))
	holder.add_child(stage_hint)

func _draw_pedestal():
	var w := minf(shadow.size.x,shadow.size.y)*_shadow_width
	shadow.draw_set_transform(Vector2(shadow.size.x*.5,shadow.size.y*_floor_line),0.,Vector2(1,.175))
	for i in 14:
		shadow.draw_circle(Vector2.ZERO,w*(.62+.032*i),Color(PAPER.INK,.028),true,-1,true)
	shadow.draw_set_transform(Vector2.ZERO)

func _open_department(key: String):
	if category == key: return
	_category_index[category] = index
	category = key
	index = int(_category_index.get(key,0))
	refresh()

func _browse(step: int):
	if items.is_empty(): return
	index = wrapi(index+step,0,items.size())
	refresh()

func _turn(e: InputEvent):
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_grabbing = e.pressed
	elif e is InputEventScreenTouch:
		if e.pressed and _touch_id < 0: _touch_id = e.index
		elif _touch_id == e.index: _touch_id = -1
	elif (e is InputEventMouseMotion and _grabbing and _touch_id<0) or (e is InputEventScreenDrag and _touch_id==e.index):
		turn_preview(e.relative.x * TAU / maxf(1.,studio.size.x))

func turn_preview(angle: float):
	if not is_instance_valid(model): return
	_idle = 0.
	model.rotation.y = wrapf(model.rotation.y+angle,-PI,PI)

func add_button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
# Hers already, and she stands outside on something else: the shop hands it over.
func _can_ride(id: String) -> bool:
	var p: Node3D = life.main.me()
	return p != null and p.mode not in [id, "plane"] and id in p.allowed and not p.indoors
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
		"description": "Each ear adds one midair hop on foot. The cart outside shares these three ears."}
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
	return {"id":"rabbit_legs", "kind":"legs", "name":"Swamp Rabbit legs", "price":maxi(price,0), "sold_out":price<0,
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
	var bucks := WALLET.available(life.main, life.main.save)
	var n: int = h.owned_n(str(it.id))
	var lock: String = h.lock_reason()
	_set_tag("locked" if lock != "" else "price", int(it.price), bucks, lock != "", "Locked", n)
	detail.text = (lock + "\n" if lock != "" else "") + "%s · %s Delivered to your cottage's storage; place it from Decorate at home." % [it.cat, it.description]
	purchase.text = BUY_DECOR if lock == "" else "Locked"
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
# Rabbit Bucks change hands on the second press: the first one only asks. Wear, Equip and Take off stay one press.
func _press():
	if items.is_empty(): return
	if _sure == "" and (purchase.text == BUY or (purchase.text == BUY_DECOR and not life.main.free_play())):
		_sure = purchase.text
		purchase.text = "Yes, buy for %d" % int(items[index].price)
		return
	_calm()
	_primary()

func _calm():
	if _sure != "": purchase.text = _sure
	_sure = ""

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
	if purchase.text == RIDE:
		life.close_panel()
		life.main.me().select_vehicle(str(it.value))
	elif it.kind == "accessory" and (it.id in life.main.save.get("owned",[]) or life.main.save.get("free_play",false)):
		life.equip_item(it, not worn(it))
	else:
		life.buy_item(it)
		if _item_pending(it):
			purchase.text = "Ordering…"
			purchase.disabled = true
			balance.text = str(WALLET.available(life.main, life.main.save))
			_record_wallet()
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
	_wallet_dirty = false
	_sure = ""
	preview_camera.v_offset = 0.
	_refresh_item()
	_record_wallet()
	if items.is_empty(): return
	var it: Dictionary = items[index]
	title.text = it.name
	pager.text = "%s   ·   %d / %d" % [category.to_upper(), index+1, items.size()]
	if _last != it.id:
		_last = it.id
		shelf.scroll_vertical = 0
		_idle = 4.
		elapsed = .0
	_lens = preview_camera.fov
	_rest_yaw = base_yaw - .45
	_min_aspect = .82
	_shadow_width = .34
	_floor_line = .855
	_show_feet = false
	shadow.visible = true
	# The camera looks across the shop from the right. Turn clothing toward it,
	# and show a ride from the chain side so you can see the frame and wheels.
	if it.kind in ["accessory","helmet_colour","outfit","vehicle"]:
		var riding := category in ["Vehicles","Ride kit"]
		var long_ride := str(it.get("value","")) in ["trishaw","cargo_bike"]
		var close_up := _lens < 32.
		_rest_yaw = base_yaw + (-.46 if riding else .39)
		_min_aspect = (1.13 if long_ride else .97) if riding else .82
		_shadow_width = .43 if riding else .235
		# A trishaw's axle is well ahead of the rider. Leave headroom
		# below its front wheels as the cart turns toward the camera.
		if str(it.get("value","")) == "trishaw": _floor_line = .766
		elif riding: _floor_line = .825
		_show_feet = not close_up
		shadow.visible = _show_feet
		if _show_feet: _lens = 37. if long_ride else 34.
	shadow.queue_redraw()
	if model:
		model.rotation.y = _rest_yaw
	_set_lens()
	if purchase.disabled and purchase.has_focus(): next_b.grab_focus.call_deferred()

func _refresh_item():
	if is_instance_valid(balance): balance.text = str(WALLET.available(life.main, life.main.save))
	for k in tab_buttons: tab_buttons[k].set_pressed_no_signal(k == category)
	items = life.catalog.store.filter(in_category) if category != "Interior Design" else _decor_items()
	if category == "Gear":
		var travel: Array = []
		# Steve sends Story riders here for their first pair of legs.
		for add_on in [_leg_item(),_tail_item(),_ear_item()]:
			if not add_on.is_empty(): travel.append(add_on)
		items = travel + items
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
	var bucks := WALLET.available(life.main, life.main.save)
	var locked: String = life.progression.lock_reason(it)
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
		purchase.text = "Owned" if owned and it.kind in ["vehicle","perk","upgrade"] else "Equip" if owned else ("Earned in play" if it.has("unlock") else "Locked") if locked != "" else BUY
		purchase.disabled = (owned and it.kind in ["vehicle","perk","upgrade"]) or (not owned and (locked != "" or bucks < int(it.price)))
		if not owned and locked != "" and locked == life.progression.vehicle_lock(it): purchase.text = locked.trim_suffix(".")  # b40: "Unlock the jetpack first"
		if owned and it.kind == "vehicle" and _can_ride(str(it.value)):
			purchase.text = RIDE
			purchase.disabled = false
	if _item_pending(it):
		purchase.text = "Ordering…"
		purchase.disabled = true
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
	lock_overlay.draw_arc(c + Vector2(0, -r * 0.18), r * 0.42, PI, TAU, 24, PAPER.HONEY, maxf(3.0, r * 0.16), true)
	for x in [-r * 0.42, r * 0.42]:
		lock_overlay.draw_line(c + Vector2(x, -r * 0.2), c + Vector2(x, r * 0.05), PAPER.HONEY, maxf(3.0, r * 0.16), true)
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
	var bucks := WALLET.available(life.main, life.main.save)
	if it.sold_out: _set_tag("owned", 0, bucks, false, "Cart sold out")
	else: _set_tag("price", int(it.price), bucks, false, "")
	detail.text = "%d %s found\n%s" % [it.owned_n, {"tail":"tail", "ear":"ear", "legs":"pair"}[it.kind] + ("" if it.owned_n == 1 else "s"), str(it.description)]
	purchase.text = "Sold out" if it.sold_out else BUY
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
	if is_visible_in_tree() and _wallet_changed():
		refresh()
	if not is_instance_valid(model) or not is_visible_in_tree(): return
	elapsed += dt
	var key := float(Input.is_physical_key_pressed(KEY_E))-float(Input.is_physical_key_pressed(KEY_Q))
	if key: turn_preview(key*dt*3.5)
	if _grabbing or _touch_id >= 0: return
	_idle += dt
	if _idle > 2.4:
		model.rotation.y = lerp_angle(model.rotation.y, _rest_yaw + sin(elapsed*.64)*.33,1.0-exp(-4.5*dt))

func _set_lens():
	if not is_instance_valid(preview_camera) or preview_box.size.y < 2.: return
	var aspect := preview_box.size.aspect()
	var half_height := tan(deg_to_rad(_lens)*.5)*maxf(1.,_min_aspect/maxf(.1,aspect))
	preview_camera.fov = clampf(rad_to_deg(2*atan(half_height)),18.,100.)
	# Match the projected ground plane to the contact shadow, including when
	# the window changes shape and a wider cargo bike needs extra room.
	if _show_feet:
		var foot := preview_camera.transform.affine_inverse() * Vector3.ZERO
		preview_camera.v_offset = foot.y - (2.*_floor_line-1.)*foot.z*half_height

func layout():
	var dp := _dp()
	theme = life.main.menus.touch_theme(dp)
	var view := get_viewport().get_visible_rect().size
	var ins: Array = preload("res://ui/hud.gd").safe_insets(get_viewport())
	var pad := Vector2(ins[0],ins[1])
	var span := view-pad-Vector2(ins[2],ins[3])
	var portrait := span.x < span.y*.95
	var tight := span.y/dp < 546 or span.x/dp < 828
	var margin := (9. if tight else 19.)*dp
	var panel_width := minf(span.x-margin*2, minf(478*dp,maxf(381*dp,span.x*.46))) if not portrait else span.x-margin*2
	var panel_h := minf(594*dp,span.y-margin*2) if not portrait else minf(476*dp,span.y*.63)
	var style := PAPER.cover(dp,12 if tight else 20)
	cover.add_theme_stylebox_override("panel",style)
	var h := (37 if tight else 46)*dp
	var compact := tight or portrait
	brand.add_theme_font_size_override("font_size",roundi((23 if compact else 32)*dp))
	title.add_theme_font_size_override("font_size",roundi((22 if compact else 27)*dp))
	detail.add_theme_font_size_override("font_size",roundi((16 if compact else 18)*dp))
	content.add_theme_constant_override("separation",roundi((5 if compact else 11)*dp))
	notes.add_theme_constant_override("separation",roundi((4 if compact else 10)*dp))
	for b in tabs.get_children()+bottom.get_children():
		b.custom_minimum_size.y = h
		b.add_theme_font_size_override("font_size",roundi((15 if compact else 17)*dp))
		for state in ["normal","pressed","focus","hover","hover_pressed"]:
			var sb: StyleBox = b.get_theme_stylebox(state).duplicate()
			sb.content_margin_left = 4*dp
			sb.content_margin_right = 4*dp
			sb.content_margin_top = 2*dp
			sb.content_margin_bottom = 2*dp
			b.add_theme_stylebox_override(state,sb)
	tabs.columns = 2 if panel_width / dp < 339 else 3
	preload("res://ui/arrow_button.gd").fit(prev_b,Vector2i.LEFT,"Previous item",dp,tight)
	preload("res://ui/arrow_button.gd").fit(next_b,Vector2i.RIGHT,"Next item",dp,tight)
	life.main.menus._trail_button(purchase,dp,true)
	purchase.custom_minimum_size.y = h
	purchase.add_theme_font_size_override("font_size",roundi((16. if compact else 20.)*dp))
	cover.size = Vector2(panel_width,panel_h)
	cover.position = pad+Vector2(margin,span.y-panel_h-margin if portrait else (span.y-panel_h)*.5)
	var width := span.x if portrait else maxf(1,span.x-cover.size.x-2*margin)
	var height := span.y-cover.size.y-2*margin if portrait else span.y
	studio.size = Vector2(width,height*.91)
	studio.position = pad+Vector2(0 if portrait else cover.size.x+margin,height*.04)
	stage_hint.reset_size()
	stage_hint.visible = height > 420*dp and width > stage_hint.size.x
	stage_hint.position = studio.position+Vector2((width-stage_hint.size.x)*.5,studio.size.y-stage_hint.size.y)
	_set_lens()

extends SceneTree
## Real Greenville menus, food trucks and market stalls. Run under an
## isolated XDG_DATA_HOME (tools/run_check.sh). Optional --render --out=…
const ART = preload("res://ui/lunch_art.gd")
const PREFS = preload("res://ui/a11y_prefs.gd")
class MenuBook extends Node:
	var data := {"restaurants":{}}
var passed := 0
var failed := 0
var view
var sales := []
var dest := ""
var paid := true

func _initialize(): run.call_deferred()

func check(ok: bool, why: String):
	if ok:
		passed+=1
		return
	failed+=1
	if failed<20: print("LUNCH FAIL ",why)

func shot(id: String):
	if dest.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dest.path_join(id+".png"))

func fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	return font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x<=label.size.x+1.

func order(i: int, gift: String) -> bool:
	sales.append([i,gift])
	return paid

func key(event: InputEvent):
	for down in [true,false]:
		var e: InputEvent=event.duplicate()
		e.pressed=down
		if event is InputEventMouseButton: root.push_input(e,true)
		else: Input.parse_input_event(e)
		await process_frame
	await process_frame

func run():
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--out=") and "--render" in OS.get_cmdline_user_args(): dest=opt.trim_prefix("--out=")
	var prompts=load("res://ui/input_prompts.gd")
	var content=load("res://content/content.gd")
	var book:=MenuBook.new()
	var friends=load("res://content/friends.gd").new()
	root.add_child(book)
	book.add_child(friends)
	friends.set_process(false)
	friends.content=book
	var dishes: Dictionary={}
	for family in ART.PLATES:
		for dish in ART.PLATES[family]:
			check(not dishes.has(dish),"one recipe for "+dish)
			dishes[dish]=family
	var used: Dictionary={}
	var restaurants: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/restaurants.json")).restaurants
	var menus: Array=restaurants.map(func(r): return r.menu)
	menus.append_array(content.TRUCK_MENU)
	check(content.MARKET_RECIPES.size()==content.MARKET_STALLS.size(),"one menu per stand")
	var specials := {}
	for i in content.MARKET_STALLS.size():
		var stall: Array = content.market_menu(i)
		check(stall.size()==3 and not specials.has(stall[0].item),"signature plate "+content.MARKET_STALLS[i])
		specials[stall[0].item] = true
		menus.append(stall)
	for menu in menus:
		for recipe in menu:
			var title: String=recipe.item
			check(dishes.has(title),"listed dish "+title)
			if used.has(title): continue
			used[title]=ART.image(title)
			check(is_instance_valid(used[title]) and used[title].get_width()>=192,"loaded plate "+title)
	for id in friends.gifts:
		if friends.gifts[id].price==0: continue  # Souvenirs found on the trail.
		check(ART.GIFTS.has(id) and ART.image("",id)!=null,"to-go art "+id)
	var most: Dictionary={}
	var maximum:=0
	var longest: Dictionary={}
	var longest_dish: Dictionary={}
	var letters:=0
	for r in restaurants:
		book.data.restaurants[r.id]=r
		var count: int=r.menu.size()+friends.shop_gifts(r.id).size()
		if count>maximum:
			most=r
			maximum=count
		if r.name.length()>longest.get("name","").length(): longest=r
		for recipe in r.menu:
			if recipe.item.length()>letters:
				longest_dish=r
				letters=recipe.item.length()
	view=load("res://ui/food_counter.gd").new()
	view.hide()
	root.add_child(view)
	var original=PREFS.read().get("caption_size")
	prompts.last_device="pad"
	for scale in PREFS.CAPTION_ORDER:
		PREFS.set_caption_size(scale)
		for r in [longest,longest_dish,most,book.data.restaurants.crust_craft]:
			var gifts: Array=friends.shop_gifts(r.id)
			view.open(r,gifts,{"wrapped_gift":2},128,order)
			for i in 3: await process_frame
			check(view.rows.size()==r.menu.size()+gifts.size(),"count "+r.name)
			check(fits(view.board.get_node("Restaurant")),"fits venue "+r.name)
			check(view.selected==0 and view.rows.front().has_focus(),"initial focus")
			check(view.wallet.text=="128","balance")
			var bounds: Rect2=view.board.get_global_rect()
			check(view.get_global_rect().grow(1.).encloses(bounds),"board inside "+str(view.size))
			for i in view.rows.size():
				var b: Button=view.rows[i]
				b.grab_focus()
				await process_frame
				await process_frame
				check(view.selected==i and view.plate.texture==view.items[i].art,"selected dish")
				var name_label: Label=b.get_node("Name")
				check(fits(name_label) and name_label.position.x+name_label.size.x<=b.size.x-91.,"label and price "+name_label.text)
				check(fits(view.dish) and fits(view.effect),"title "+view.dish.text)
				check(view.browse.get_global_rect().grow(2.).encloses(b.get_global_rect()),"scroll to "+str(i))
			if scale=="Largest": await shot("large-"+r.id)
	# Tight height and a high-volume shop, including a scroll beyond six rows.
	var dims: Vector2=view.size
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size=Vector2(1024.,576.)
	var shop: Dictionary=book.data.restaurants.crust_craft
	view.open(shop,friends.gifts.values().filter(func(g): return g.price>0),{},0,order)
	for i in 4: await process_frame
	view.rows.back().grab_focus()
	for i in 4: await process_frame
	check(view.browse.scroll_vertical>0 and view.browse.get_global_rect().grow(2.).encloses(view.rows.back().get_global_rect()),"scroll to end")
	check(view.get_global_rect().grow(1.).encloses(view.board.get_global_rect()),"short view")
	check(view.purchase.disabled and "Need" in view.caption.text,"insufficient funds")
	view._place_order()
	check(view.visible and sales.is_empty(),"cannot overdraw")
	await shot("short")
	view.hide()
	view.size=dims
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	PREFS.write("caption_size",original)
	var gifts: Array=friends.shop_gifts(shop.id)
	view.open(shop,gifts,{},100,order)
	for i in 3: await process_frame
	prompts.last_device="kb"
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.position=view.rows[1].get_global_rect().get_center()
	await key(click)
	check(view.selected==1 and sales.is_empty(),"a single pointer press previews")
	var enter:=InputEventKey.new()
	enter.keycode=KEY_ENTER
	await key(enter)
	check(sales==[[1,""]] and not view.visible,"Enter places order once")
	view._place_order()
	check(sales.size()==1,"stale actions cannot spend")
	sales.clear()
	view.open(shop,gifts,{"wrapped_gift":3},100,order)
	for i in 3: await process_frame
	view.rows.back().grab_focus()
	check(view.detail.text=="3 in your bag","gift count")
	var pad:=InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_A
	await key(pad)
	check(sales==[[-1,"wrapped_gift"]] and not view.visible,"A wraps once")
	paid=false
	view.open(shop,gifts,{},100,order)
	view._place_order()
	check(view.visible and not view.charged and not view.caption.text.is_empty(),"failed purchase permits retry")
	view.leave.pressed.emit()
	check(not view.visible,"leave")
	print("LUNCH restaurants=",restaurants.size()," dishes=",used.size()," max_rows=",maximum," checked=",passed+failed," failures=",failed)
	view.free()
	book.free()
	quit(1 if failed else 0)

extends "res://ui/service_counter.gd"
## One counter for restaurants, mobile vendors and Saturday Market. The same
## menu items and quest hooks are used when buying something here or to go.
const FOOD = preload("res://ui/lunch_art.gd")
const WALLET := preload("res://ride_wallet.gd")

var plate: TextureRect
var dish: Label
var effect: Label
var detail: Label
var _order: Callable
var _ride_order: Callable
var _route: Callable
var _shop := ""

func _ready():
	name="FoodCounter"
	super._ready()

func _main() -> Node:
	var p := get_parent()
	while p:
		if p.name == "Main" and "save" in p: return p
		p = p.get_parent()
	return null

func _account(m: Node) -> Dictionary:
	var econ = m.get("econ")
	if econ is Dictionary and m.is_inside_tree():
		var uid := m.multiplayer.get_unique_id()
		if econ.has(uid): return econ[uid]
	return m.save

func _ride_pending(item: Dictionary) -> bool:
	if item.buff.get("pending", false): return true
	if not item.buff.has("ride"): return false
	var m := _main()
	return m != null and (WALLET.pending(m, "ride/" + str(item.buff.ride)) or WALLET.pending(m, "store/" + str(item.buff.ride)))

func _process(dt: float):
	super._process(dt)
	if is_visible_in_tree(): _sync_wallet()

func _sync_wallet():
	var m := _main()
	if m == null or not is_instance_valid(wallet): return
	if m.get("menus") and is_instance_valid(m.menus.get("title_ui")):
		hide()
		return
	var account := _account(m)
	var available := WALLET.available(m, account)
	var owned: Array = account.get("owned", [])
	var changed := available != cash
	if changed:
		cash = available
		wallet.text = str(cash)
	for item in items:
		if not item.buff.has("ride"): continue
		var id := str(item.buff.ride)
		var is_owned := id in owned
		var is_pending := not is_owned and (WALLET.pending(m, "ride/" + id) or WALLET.pending(m, "store/" + id))
		var is_locked := id == "ebike" and "bike" not in owned
		if bool(item.buff.get("owned", false)) != is_owned or bool(item.buff.get("pending", false)) != is_pending or bool(item.buff.get("locked", false)) != is_locked:
			item.buff.owned = is_owned
			item.buff.pending = is_pending
			item.buff.locked = is_locked
			changed = true
	if changed: _hints()

func _visibility():
	set_process(visible)
	if not visible:
		_order = Callable()
		_ride_order = Callable()
		_route = Callable()
		return
	_layout()

func open(shop: Dictionary, gifts: Array, bag: Dictionary, balance: int, order: Callable,
		rides: Array = [], ride_order := Callable(), job := {}, route := Callable()):
	_order=order
	_ride_order=ride_order
	_route=route
	_shop=shop.name
	var scale_text:=PREFS.caption_scale()
	var header:=str(shop.cuisine).replace("_"," ").split(",")[0].strip_edges()
	var paper:=_mount(header,_shop,balance,"Restaurant")
	browse.name="FoodAndGifts"
	paper.draw.connect(_linen.bind(paper))
	plate=_picture(paper,null,Rect2(21,17,299,218))
	plate.name="Special"
	dish=_type(paper,"",Rect2(9,227,323,49),TYPE.heading(),29,INK.WALNUT,true)
	effect=_type(paper,"",Rect2(13,281,315,35),TYPE.bold(),23,GREEN,true)
	detail=_type(paper,"",Rect2(16,310,309,62),TYPE.body(),19,INK.LEATHER,true,true)
	var count:int=shop.menu.size()+gifts.size()+rides.size()+int(not job.is_empty())
	var row_height:=62 if count<=5 else 53
	for i in shop.menu.size():
		var recipe: Dictionary=shop.menu[i]
		_choice(recipe.item,recipe.price,recipe.buff,i,"",0,row_height,scale_text)
	if not job.is_empty():
		_section("AT THE BAKERY")
		_choice("Return the bag" if job.cancel else "Bread deliveries",0,job,-1,"",0,row_height,scale_text)
	if not gifts.is_empty():
		_section("GIFTS TO GO")
		for gift in gifts:
			_choice(gift.name,gift.price,{},-1,gift.id,int(bag.get(gift.id,0)),row_height,scale_text)
	if not rides.is_empty():
		_section("RIDES")
		for ride: Dictionary in rides:
			_choice(ride.title,ride.price,ride,-1,"",0,row_height,scale_text)
	_footer(hide)

func _section(text: String):
	var divider := Control.new()
	divider.mouse_filter = MOUSE_FILTER_IGNORE
	divider.custom_minimum_size.y = 27.
	choices.add_child(divider)
	var label := _type(divider,text,Rect2(3,1,150,26),TYPE.bold(),16,INK.GOLD)
	label.name = "ToGo" if text=="GIFTS TO GO" else "Rides"
	var x := label.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+14.
	divider.draw.connect(func(): divider.draw_line(Vector2(x,15),Vector2(divider.size.x-6,15),LINE,1.,true))

func _linen(paper: Control):
	# A little checked cloth under the plate, in the awning colours.
	for i in 20:
		var x:=10.+i*16.
		paper.draw_rect(Rect2(x,3,8,12),Color("d9744566"))
	for i in 2: paper.draw_rect(Rect2(10,4+i*6,320,3),Color("d974454f"))
	paper.draw_circle(Vector2(170,126),98.,Color("f9db9d"),true,-1.,true)
	paper.draw_arc(Vector2(170,126),104.,0,TAU,96,Color("dc915d77"),1.5,true)
	paper.draw_line(Vector2(53,277),Vector2(288,277),Color("ddbc85"),1.5,true)
	for i in [0,1]:
		var p:=Vector2(36. if i==0 else 305.,124.)
		for j in 5:
			paper.draw_circle(p+Vector2.from_angle(j*TAU/5.)*5.,4.2,Color("e78e5a"),true,-1.,true)
		paper.draw_circle(p,3.9,INK.HONEY,true,-1.,true)

func _choice(title: String, price: int, buff: Dictionary, index: int, gift: String, count: int, h: int, scale_text: float):
	var i:=rows.size()
	var art: Texture2D = load("res://ui/lunch/ride_%s.webp"%buff.ride) if buff.has("ride") else FOOD.image(title,gift)
	if buff.has("job"): art=preload("res://ui/lunch/bread_bag.webp")
	items.append({"title":title,"price":price,"buff":buff,"index":index,"gift":gift,"count":count,"art":art})
	var b:=Button.new()
	b.name="Ride_"+buff.ride if buff.has("ride") else ("Gift_"+gift if not gift.is_empty() else "Meal_%d"%index)
	b.accessibility_name=("%s, %d Rabbit Bucks"%[title,price]) if gift.is_empty() else ("Gift to go, %s, %d Rabbit Bucks"%[title,price])
	if buff.has("job"):
		b.name="BreadRoute"
		b.accessibility_name=title+", "+buff.hint
	_option(b,h,i)
	_picture(b,art,Rect2(7,1,h-2,h-2))
	var label:=_type(b,title,Rect2(h+10,0,279,h),TYPE.bold(),roundi(21.+(scale_text-1.)*8.),INK.WALNUT)
	label.name="Name"
	_price(b,int(buff.get("pay",price)),buff.has("job"),buff.get("cancel",false))

func _select(i: int):
	if not visible or i==selected: return
	_highlight(selected,false)
	selected=i
	_highlight(i,true)
	var item:=items[i]
	plate.texture=item.art
	dish.text=item.title
	_font(dish,29,317.)
	if item.buff.has("job"):
		effect.text="Finish early" if item.buff.cancel else ("3 stops  ·  90 s each" if item.buff.timed else "3 stops  ·  No timer")
		detail.text=item.buff.hint
	elif item.buff.has("ride"):
		effect.text="A ride to keep"
		detail.text=item.buff.description
	elif not item.gift.is_empty():
		effect.text="A gift for a friend"
		detail.text="%d in your bag"%item.count if item.count else "Wrap it to take with you."
	elif item.buff.stat=="speed":
		effect.text="+%d%% top speed"%item.buff.amount
		detail.text="Lasts 3 minutes."
	else:
		effect.text="+%d stamina"%item.buff.amount
		detail.text="Recover twice as fast for 3 minutes."
	_font(effect,24,313.)
	_hints()

# Keep the selected row and scroll position when an earlier purchase arrives.
func update_balance(available: int, rides: Array):
	cash = available
	wallet.text = str(cash)
	for item in items:
		if not item.buff.has("ride"): continue
		var id: String = item.buff.ride
		var found := false
		for ride in rides:
			if ride.ride == id:
				item.buff = ride
				found = true
				break
		if not found:
			item.buff.pending = false
			item.buff.owned = true
	_hints()

func _hints():
	if selected<0 or selected>=items.size() or not is_instance_valid(purchase): return
	var item:=items[selected]
	var shortfall:int=item.price-cash
	var action:="Buy" if item.buff.has("ride") else ("Wrap gift" if not item.gift.is_empty() else "Order")
	var cost:="  ·  %d"%item.price
	if item.buff.has("job"):
		action="Return bag" if item.buff.cancel else "Take route"
		cost=""
	purchase.disabled=shortfall>0 or item.buff.get("locked",false)
	purchase.text=("A   " if _device=="pad" else "")+action+cost
	leave.text="B   Leave" if _device=="pad" else "Leave"
	caption.text="Need %d more Rabbit Buck%s"%[shortfall,"" if shortfall==1 else "s"] if shortfall>0 else ""
	if item.buff.get("locked",false): caption.text = "Get the city bike first."
	var ride_owned: bool = item.buff.get("owned", false)
	var ride_pending: bool = not ride_owned and _ride_pending(item)
	if ride_owned or ride_pending:
		caption.text = "This ride is yours." if ride_owned else "Waiting for the shop."
		purchase.disabled = true
	caption.add_theme_color_override("font_color",INK.GOLD)

func _place_order():
	if selected<0 or charged or not is_visible_in_tree() or not _order.is_valid(): return
	var item:=items[selected]
	if cash<item.price or item.buff.get("locked",false) or _ride_pending(item) or item.buff.get("owned",false):
		_hints()
		return
	charged=true
	var ok: bool
	if item.buff.has("job"):
		ok=_route.is_valid() and _route.call(item.buff.cancel)
	else:
		ok=_ride_order.call(item.buff.ride) if item.buff.has("ride") else _order.call(item.index,item.gift)
	if ok:
		hide()
	else:
		charged=false
		caption.text="Couldn’t finish your order."

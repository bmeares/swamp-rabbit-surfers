extends "res://ui/service_counter.gd"
## The detachable part of the ticket previews a trip. Focus browses destinations.
## A click previews, A or Enter accepts. The wallet is charged upon arrival.
const UNITS=preload("res://ui/units.gd")
const ILLUSTRATION=preload("res://ui/lunch/greenville_taxi.webp")
var address: Label
var distance: Label
var _call: Callable
var _cancel: Callable

func open(routes: Array, balance: int, dispatch: Callable, dismiss: Callable):
	name="TicketWindow"
	_call=dispatch
	_cancel=dismiss
	var ticket:=_mount("Greenville Bike Taxi","Where to?",balance,"Heading")
	ticket.name="Ticket"
	ticket.draw.connect(_print_ticket.bind(ticket))
	_picture(ticket,ILLUSTRATION,Rect2(2,0,337,220))
	address=_type(ticket,"",Rect2(14,233,313,81),TYPE.heading(),26,INK.WALNUT,true,true)
	address.name="Destination"
	distance=_type(ticket,"",Rect2(7,318,327,36),TYPE.bold(),21,GREEN,true)
	browse.name="Stops"
	browse.size.y=372.
	browse.position.y=96.
	for route:Dictionary in routes:
		var i:=rows.size()
		var button:=Button.new()
		button.name="Stop_"+str(i)
		button.accessibility_name="%s, about %d Rabbit Bucks"%[route.title,route.price]
		items.append(route)
		_option(button,57,i)
		# Fit the name in one or two lines, including the full museum names.
		var full:=str(route.title)
		var font:=TYPE.bold()
		var px:=roundi(22.+(PREFS.caption_scale()-1.)*6.)
		if font.get_string_size(full,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>322.:
			px=19
			while px>15 and font.get_multiline_string_size(full,HORIZONTAL_ALIGNMENT_LEFT,322.,px).y>54.: px-=1
		_type(button,full,Rect2(16,0,322,57),font,px,INK.WALNUT,false,true).name="Name"
		_price(button,route.price)
	_footer(_cancel)
	purchase.name="Call"
	if cash<0: wallet.get_parent().hide()
	if rows.is_empty():
		address.text="No stops nearby"
		caption.text="Try calling from town."
		_hints()

func _print_ticket(paper:Control):
	# Sun, tyre shadows, punched notches and the perforations on a paper ticket.
	paper.draw_circle(Vector2(166.,114.),97.,Color("ffdb98"),true,-1.,true)
	paper.draw_arc(Vector2(166.,114.),102.,0.,TAU,96,Color("dba257"),1.3,true)
	paper.draw_set_transform(Vector2(167,194),0.,Vector2(1.,.078))
	paper.draw_circle(Vector2.ZERO,119.,Color("7a4b263b"),true,-1.,true)
	paper.draw_set_transform(Vector2.ZERO)
	for end in [0.,341.]:
		paper.draw_circle(Vector2(end,226.),10.,INK.WALNUT,true,-1.,true)
	paper.draw_dashed_line(Vector2(15,226),Vector2(326,226),Color("c49462"),2.,6.)
	for side in [-1.,1.]:
		var step:=Vector2(side,0.)
		paper.draw_line(Vector2(170.,336.)+step*108.,Vector2(170.,336.)+step*140.,Color("d8a867"),1.7)
		paper.draw_circle(Vector2(170.,336.)+step*140.,3.,Color("c48b48"))

func _select(i: int):
	if selected==i or not visible: return
	_highlight(selected,false)
	selected=i
	_highlight(i,true)
	var trip:=items[i]
	address.text=trip.title
	var font:=TYPE.heading()
	var px:=roundi(28.+(PREFS.caption_scale()-1.)*6.)
	while px>15 and font.get_multiline_string_size(address.text,HORIZONTAL_ALIGNMENT_CENTER,311.,px).y>79.: px-=1
	address.add_theme_font_size_override("font_size",px)
	distance.text="About "+UNITS.distance(trip.meters)
	_hints()

func _hints():
	if not is_instance_valid(purchase): return
	purchase.disabled=selected<0 or charged or (cash>=0 and cash<items[selected].minimum)
	var pad:=_device=="pad"
	leave.text="B   Back" if pad else "Back"
	purchase.text=("A   " if pad else "")+"Call a Bike Taxi"
	if selected>=0:
		caption.text=("You need %d Rabbit Bucks to ride."%items[selected].minimum if purchase.disabled else "Estimated fare. Pay when you arrive.")

func _place_order():
	if charged or selected<0 or purchase.disabled or not _call.is_valid(): return
	charged=true
	var why:String=_call.call(items[selected].id)
	if why.is_empty():
		_cancel.call()
	else:
		charged=false
		caption.text=why

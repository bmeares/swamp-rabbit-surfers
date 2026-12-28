extends "res://content/lifestyle.gd"
# The real server purchase path with a minimal receiver. Avoid booting the city
# or writing a save; the receiver still runs main's real owned→allowed mapping.
class ShopMain:
	extends "res://main.gd"
	var notifications := []
	func _ready():
		add_child(players)
		add_child(spawner)
	func _process(_dt): pass
	func _physics_process(_dt): pass
	func set_save(account: Dictionary, _text: String, _receipt := ""):
		save = account
		econ[1] = account
		_apply_play(me())
	@rpc("authority", "call_local", "reliable")
	func note(text: String): notifications.append(text)
func _ready():
	add_child(layer)
	add_child(singer)
	add_child(backing)
func _process(_dt): pass
func _physics_process(_dt): pass
@rpc("authority", "call_local", "reliable")
func purchase_received(account: Dictionary, _item_id: String):
	main.set_save(account, "")

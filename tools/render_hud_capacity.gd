extends SceneTree
# Focused native review: production drawing methods, without a world or HUD _ready.
var HUD: GDScript
var models: Array = []
class Rider extends Node3D:
	var mode := "walk"
	var stamina := 1.0
	var stamina_rings := 1
class Host extends Node:
	var rider: Node3D
	func me(): return rider
func _initialize():
	call_deferred("run")
func label_at(at: Vector2, value: String):
	var label := Label.new()
	label.position = at
	label.text = value
	root.add_child(label)
func run():
	HUD = load("res://ui/hud.gd")
	for node in root.get_children():
		node.process_mode = Node.PROCESS_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_factor = 1.0
	var bg := ColorRect.new()
	bg.color = Color("51616b")
	bg.size = Vector2(1280, 800)
	root.add_child(bg)
	label_at(Vector2(20, 5), "Native HUD review — actual _draw_hops / _draw_gauges; full / partial / spent")
	for row in 4:
		var n: int = [1, 3, 8, 15][row]
		for col in 3:
			var hud = HUD.new()
			models.append(hud)
			hud._hop_n = n
			hud._hop_used = [0, maxi(1, n / 2), n][col]
			hud._hop_pop = 1.0
			var canvas := Control.new()
			canvas.position = Vector2(28 + col * 418, 65 + row * 83)
			canvas.size = Vector2(n * HUD.HOP_W + maxi(0, n - 1) * HUD.HOP_GAP + 24, HUD.HOP_H + HUD.HOP_ARC + 10)
			root.add_child(canvas)
			hud.hops = canvas
			canvas.draw.connect(hud._draw_hops)
			canvas.queue_redraw()
			label_at(canvas.position - Vector2(0, 24), "hops %d, used %d" % [n, hud._hop_used])
	label_at(Vector2(20, 390), "Tail reserves — capacities 1 / 3 / 4 / 11; full / top layer partly spent / near empty")
	for row in 4:
		var rings: int = [1, 3, 4, 11][row]
		for col in 3:
			var hud = HUD.new()
			models.append(hud)
			var rider := Rider.new()
			rider.stamina_rings = rings
			rider.stamina = [1.0, (rings - 0.6) / rings, 0.15 / rings][col]
			models.append(rider)
			var host := Host.new()
			host.rider = rider
			models.append(host)
			hud.main = host
			hud._caps_font = ThemeDB.fallback_font
			hud._gain_t = 99.0
			hud._stam_show = 0.0
			var canvas := Control.new()
			canvas.position = Vector2(60 + col * 418, 420 + row * 88)
			canvas.size = Vector2(80, 80)
			root.add_child(canvas)
			hud.gauges = canvas
			canvas.draw.connect(hud._draw_gauges)
			canvas.queue_redraw()
			label_at(canvas.position + Vector2(185, 30), "%d rings\n%.2f stored" % [rings, rider.stamina * rings])
	for frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://../build/downtown-polish-20261008/hud-capacity.png"
	var error := root.get_texture().get_image().save_png(path)
	print("HUD_CAPACITY_CAPTURE ", path, " error=", error)
	for model in models: model.free()
	quit(error)

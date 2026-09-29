# Live boundary turnback and themed HUD guard.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_focus_boundary.gd
extends SceneTree

const MAIN = preload("res://main.gd")
const PLAYER = preload("res://player/player.gd")
const FOCUS = preload("res://world/focus.gd")

var bad := 0

func check(label: String, pass_: bool, detail: String):
	print("BOUNDARY %-14s %s %s" % [label, "ok" if pass_ else "FAIL", detail])
	bad += int(not pass_)

func _initialize():
	call_deferred("run")

func run():
	var main: Node3D = MAIN.new()
	main.name = "Main"
	root.add_child(main)
	while not main.has_node("World") or main.get_node("World").get("terrain") == null:
		await process_frame
	var p: CharacterBody3D = PLAYER.new()
	p.name = "1"
	p.position = main.ground(Vector2(main.lm.hyatt_regency.x,main.lm.hyatt_regency.z)) + Vector3.UP
	main.players.add_child(p)
	main.menus.hide_title()
	await process_frame
	var ui: CanvasLayer = main.get_node_or_null("HUD")
	ui.show_card("Now entering Travelers Rest", "Trail town")
	ui._process(1.0/60.0)
	p.set_physics_process(false)
	main.set_physics_process(false)
	var furman: Vector3 = main.lm.furman_lake
	var far := Vector2(furman.x-2000.0,furman.z-2000.0)
	var edge: Vector2 = FOCUS.nearest(far,12.0)
	var outside := Vector2.INF
	for radius in [16.0,24.0,32.0,48.0]:
		for k in 16:
			var trial: Vector2 = edge + Vector2.from_angle(TAU*float(k)/16.0)*radius
			if not FOCUS.contains(trial):
				outside = trial
				break
		if outside.is_finite(): break
	var outward: Vector2 = (outside-edge).normalized()
	check("edge",FOCUS.contains(edge) and not FOCUS.contains(outside),"inside=%s outside=%s" % [edge,outside])
	p.mode = "bike"
	p.speed = 9.0
	p.global_position = main.ground(edge)+Vector3.UP*0.6
	p.global_position.x = outside.x
	p.global_position.z = outside.y
	p.rotation.y = atan2(-outward.x,-outward.y)
	for i in 120:
		main._keep_in_focus(1.0/60.0)
	check("bike return",FOCUS.contains(Vector2(p.global_position.x,p.global_position.z)),"at=%s heading=%.2f" % [p.global_position,p.rotation.y])
	var boundary_card: PanelContainer = ui.get_node_or_null("Root/GreenvilleBoundary") if ui else null
	check("notice",boundary_card != null and main.boundary_notice_alpha > 0.5 and main.boundary_notice_text.contains("TRAIL"),
		"alpha=%.2f text=%s" % [main.boundary_notice_alpha,main.boundary_notice_text])
	ui._process(1.0/60.0)
	check("card priority",not ui.tcard.visible and ui.banner.modulate.a < 0.01,
		"title_visible=%s banner_alpha=%.2f" % [ui.tcard.visible,ui.banner.modulate.a])
	p.rotation.y = atan2(outward.x,outward.y)
	p.velocity = Vector3.ZERO
	for i in 300:
		main._keep_in_focus(1.0/60.0)
	check("fade",main.boundary_notice_alpha < 0.02,"alpha=%.2f" % main.boundary_notice_alpha)
	p.mode = "plane"
	p.speed = 60.0
	var plane_start := edge
	for distance in [120.0,90.0,60.0,30.0,0.0]:
		var trial: Vector2 = edge-outward*distance
		if FOCUS.contains(trial):
			plane_start = trial
			break
	p.global_position = main.ground(plane_start)+Vector3.UP*60.0
	p.rotation.y = atan2(-outward.x,-outward.y)
	p.velocity = Vector3(outward.x*60.0,0,outward.y*60.0)
	var initial_heading: float = p.rotation.y
	for i in 60:
		main._keep_in_focus(1.0/60.0)
	check("plane margin",FOCUS.contains(Vector2(p.global_position.x,p.global_position.z)) and main.boundary_notice_alpha > 0.5 and absf(wrapf(p.rotation.y-initial_heading,-PI,PI)) > 0.2,
		"at=%s yaw_delta=%.2f alpha=%.2f" % [p.global_position,wrapf(p.rotation.y-initial_heading,-PI,PI),main.boundary_notice_alpha])
	print("BOUNDARY %s" % ("PASS" if bad == 0 else "FAIL"))
	quit(int(bad > 0))

# b35 UI: the minimal, contextual HUD. Headless:
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_b35_ui.gd
# With a GPU: add `-- --render` for stills in build/b35-ui/ (free roam, mission peek, map card, sprint arc, store).
# Checks: the mission card has no buttons, peeks on a new mission then fades; the map shows the mission card (title,
# giver, objective, step) and EXPLORE-style secrets markers / progress; info cards never show in a mission and are
# dropped (not queued); the stamina arc shows only while sprinting / recovering; "Reedy Rides · Shop" opens the store
# where you stand; the HUD's top-left card fades when nothing changes.
extends SceneTree

const OUT := "res://../build/b35-ui/"
var failures := 0
var host: Node
var render := false

class Secrets extends Node:
	var origin := Vector3.ZERO
	var extra := {}
	func map_markers() -> Array:
		return [{"pos": origin + Vector3(400, 0, 250), "kind": "hint", "label": "Something glints under the bridge"}]
	func neighborhood_progress() -> Dictionary:
		var d := {"West End": [2, 5], "North Main": [5, 5]}
		d.merge(extra)
		return d

func check(ok: bool, text: String):
	print("B35_UI ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 3):
	for i in n: await process_frame

func settle(sec := 0.4):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0): await process_frame

func shot(name: String):
	if not render: return
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + ("touch_" if "--touch" in OS.get_cmdline_user_args() else "") + name + ".png")
	print("B35_UI STILL ", name)

func run():
	render = "--render" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	load("res://world/env.gd").save_quality("Basic" if not render else "Medium")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	host._offline()
	await frames(2)
	host.menus.hide_title()
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.disable_3d = false
	host.save.free_play = false
	host.save["mission_guidance_hidden"] = false
	var c = host.content
	c.st().quests = {}
	await settle(1.0 if not render else 25.0)
	var guide = host.lifestyle.guide
	var hud = host.get_node("HUD")
	var info = host.get_node("InfoCards")
	var p = host.me()
	# --- mission card: no buttons; peeks then fades
	check(guide.panel.find_children("*", "Button", true, false).is_empty(), "mission card has no buttons")
	check(guide.get("dot") == null, "no minimize dot")
	guide.peek_t = 99.0
	await settle(1.2)
	check(not guide.panel.visible, "free roam: mission card hidden")
	# --- HUD card fades when idle
	hud._untell()
	await settle(1.3)
	check(hud.card.modulate.a < 0.05 or hud.info_l.visible, "HUD top-left card fades when nothing changes (a=%.2f)" % hud.card.modulate.a)
	var asked := Time.get_ticks_msec()
	while not load("res://ui/ui_layout.gd").silent() and Time.get_ticks_msec() - asked < 20000: await process_frame   # one voice at a time
	hud.wake_card()
	asked = Time.get_ticks_msec()
	while hud.card.modulate.a <= 0.9 and Time.get_ticks_msec() - asked < 9000: await process_frame
	check(hud.card.modulate.a > 0.9, "HUD card returns on a change")
	# --- info cards in free roam
	info.dismiss()
	var ok_free: bool = load("res://ui/info_cards.gd").free_exploration(host)
	check(ok_free, "free roam counts as free exploration")
	info.remember("b35:test1", "Falls Park on the Reedy", "Falls Park opened in 2004 after the Camperdown Bridge came down.", "", true)
	asked = Time.get_ticks_msec()
	while (not info.panel.visible or info.panel.modulate.a < 0.9 or load("res://ui/ui_layout.gd").held(info.panel)) and Time.get_ticks_msec() - asked < 6000: await process_frame
	check(info.panel.visible, "info card shows in free roam")
	await shot("01_free_roam_info_card")
	info.dismiss()
	await settle(0.3)
	hud._untell()
	await settle(1.3)
	await shot("02_free_roam_clean_hud")
	# --- sprint arc
	p.stamina = 0.55
	hud._stam_show = 9.0
	await frames(3)
	check(hud._stam_show < 0.5, "stamina arc shows while recovering")
	await shot("03_sprint_arc_showing")
	p.stamina = 1.0
	p.sprinting = false
	await settle(2.0)
	p.stamina = 1.0
	await frames(2)
	check(hud._stam_show >= 1.4, "stamina arc gone once full (t=%.2f)" % hud._stam_show)
	# --- start a mission
	var qid := "q_mike_pizza"  # story chapter 1 (STORY counts side gigs as free exploration)
	c.st().quests[qid] = {"step": 0, "n": 0.0}
	guide.peek_t = 99.0
	guide.objective_key = "b35-old"
	guide.timer = 0.0
	asked = Time.get_ticks_msec()
	while guide.obj_panel.modulate.a < 0.9 and Time.get_ticks_msec() - asked < 9000: await process_frame
	check(guide.obj_panel.visible and guide.obj_panel.modulate.a > 0.5 and not guide.panel.visible, "mission start: one line says the goal, without the card")
	guide.peek()
	await settle(1.0)
	check(guide.panel.visible and guide.panel.modulate.a > 0.5, "D-pad up: the card comes in")
	check(not load("res://ui/info_cards.gd").free_exploration(host), "mission active: not free exploration")
	await shot("04_mission_peek")
	info.remember("b35:test2", "Unity Park", "Unity Park opened in 2022.", "", true)
	await frames(3)
	check(info.current.is_empty() and not info.panel.visible, "info card suppressed (dropped) during a mission")
	guide.peek_t = guide.PEEK_S + 0.1
	await settle(1.3)
	check(not guide.panel.visible, "mission card fades after its peek")
	await shot("05_mission_play_clean")
	# --- map: mission card + secrets
	var sec := Secrets.new()
	sec.origin = p.global_position
	for real in get_nodes_in_group("secrets"): real.remove_from_group("secrets")  # b35 integration: EXPLORE's node is live now; the stub stands in for it here
	sec.add_to_group("secrets")
	root.add_child(sec)
	host.map.visible = true
	await settle(0.8)
	var ov = host.map.overlay
	check(ov != null and ov.card.visible, "map open: mission card visible")
	if ov:
		var qd: Dictionary = c.data.quests[qid]
		check(ov.title.text == qd.title, "map card title (%s)" % ov.title.text)
		check(ov.giver.text.contains(str(c.npc(qd.giver).name).to_upper()), "map card giver (%s)" % ov.giver.text)
		check(ov.objective.text != "", "map card objective (%s)" % ov.objective.text.left(60))
		check(ov.step_l.text.contains("STEP 1 OF"), "map card step (%s)" % ov.step_l.text)
		check(ov.size == host.map.size and ov.card.size.x >= 280.0 and ov.card.size.x <= 330.0, "overlay fills the map, card is readable width (%s)" % ov.card.size)
		check(ov._markers.filter(func(item):return item.get("kind") == "hint").size() == 1 and ov._markers.has(sec.map_markers()[0]) and ov._progress.get("west end") == [2, 5], "secrets markers / progress read from the group")
	await shot("06_map_mission_card")
	if ov:
		var hood := {}
		for e in host.map.placed:
			if e.members.size() == 1 and e.item.kind == "hood" and Rect2(Vector2(380, 280), Vector2(420, 360)).has_point(e.r.get_center()):
				hood = e; break
		if not hood.is_empty():
			sec.extra = {str(hood.item.name): [1, 3]}
			ov._poll = 0.0
			await frames(2)
			ov._point = hood.r.get_center() + host.map.labels.position
			await frames(3)
			check(ov._hover_name == str(hood.item.name), "hovering a neighbourhood name shows its secrets (%s)" % hood.item.name)
			await shot("06b_map_secrets_hover")
		var marker: int = ov._markers.find(sec.map_markers()[0])
		ov._point = ov._marker_px(ov._markers[marker])
		await frames(3)
		check(ov._hover_marker == marker, "hovering a hint marker shows its label")
		await shot("06c_map_hint_marker")
	host.map.visible = false
	await frames(2)
	# --- store from the pause menu: no teleport
	c.st().quests = {}
	var before: Vector3 = p.global_position
	host.menus.open_pause()
	await frames(3)
	var btn: Button = null
	for b in host.menus.pause_ui.find_children("*", "Button", true, false):
		if b.text == "Reedy Rides · Shop": btn = b
	check(btn != null, "pause has Reedy Rides · Shop")
	if btn: btn.pressed.emit()
	await settle(0.8)
	var life = host.lifestyle
	check(is_instance_valid(life.panel) and life.panel.name == "ReedyRides", "Reedy Rides · Shop opens the store")
	check(p.global_position.distance_to(before) < 1.0, "no teleport (moved %.1f m)" % p.global_position.distance_to(before))
	await shot("07_store_from_menu")
	life.close_panel()
	await frames(2)
	print("B35_UI DONE failures=%d" % failures)
	quit(1 if failures > 0 else 0)

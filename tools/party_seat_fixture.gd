extends RefCounted
# Loaded after autoload registration by check_party_seat_lifecycle.gd.
class Rider extends CharacterBody3D:
	var cam = null
	var speed := 0.0
	var outfit := "casual"
	var appearance := {}
	var _cam_fresh := false
	var _last_ride := "bike"      # main.gd save_time keeps it

class Crew extends "res://coop/coop.gd":
	var connected := [4, 7, 9]
	func _pending_device_connected(device: int) -> bool: return device in connected
	func _spawn(member: Dictionary):
		var rider := Rider.new()
		rider.name = "Local%d" % member.index
		rider.appearance = member.appearance.duplicate(true)
		add_child(rider)
		member.rider = rider

class Clock extends Node3D:
	var frozen := false
	var day := 3
	var hour := 10.0
	var season := "spring"
	func state() -> Dictionary: return {"frozen":frozen,"day":day,"hour":hour,"season":season}
	func load_state(value: Dictionary):
		frozen=value.get("frozen",false); day=value.get("day",3); hour=value.get("hour",10.0); season=value.get("season","spring")
	func refresh_session_profile(): pass
	func set_hour(value: float): hour=value
	func set_season(value: String): season=value

class Menus extends CanvasLayer:
	var title_ui: Control
	var pause_ui = null
	var _travel_cover = null
	var progress_src: Callable
	func show_title():
		if not is_instance_valid(title_ui): title_ui=Control.new(); add_child(title_ui)
	func hide_title():
		if is_instance_valid(title_ui): title_ui.queue_free()
		title_ui=null
	func show_loading() -> Control:
		var cover:=Control.new(); add_child(cover); return cover
	func present_loading(): pass

class Atmosphere extends RefCounted:
	var original := {}

class Party extends Node:
	var state := {}
	var panel = null
	var _atmosphere := Atmosphere.new()
	func engaged() -> bool: return not state.is_empty()
	func preparing_round() -> bool: return false
	func cancel_prepared_round(): pass
	func stop_round(): state.clear()
	func _close_menu(): pass
	func open_menu(): pass

class World extends Node3D:
	const STREAM_BUDGET_MS := 2.0
	var pump_budget_ms := 2.0
	func ring_progress(_at: Vector2, _radius: float, _scenery: bool) -> float: return 1.0

class Host extends "res://main.gd":
	var applied := 0
	func _ready():
		players.name="Players"; add_child(players); add_child(spawner)
		env=Clock.new(); add_child(env)
		menus=Menus.new(); add_child(menus); menus.show_title()
		var world:=World.new(); world.name="World"; add_child(world)
		var tunnel:=Node3D.new(); tunnel.name="springer_street_tunnel"; world.add_child(tunnel)
		var coin:=Node3D.new(); coin.name="pickup"; tunnel.add_child(coin)
		world_ready=true; _exploration_ready=true
		set_process(false); set_physics_process(false)
	func local_coop() -> Node:
		if coop==null:
			coop=Crew.new(); coop.main=self; add_child(coop)
			coop.set_process(false); coop.set_physics_process(false)
		return coop
	func competitive_party() -> Node:
		if not is_instance_valid(party): party=Party.new(); party.name="Party"; add_child(party)
		return party
	func _offline():
		var rider:=Rider.new(); rider.name="1"; players.add_child(rider)
		econ[1]=save.duplicate(true)
	func _apply_play(_rider: Node): applied+=1
	func _keep_in_focus(_dt: float): pass
	func _preseed_party_lobby(): pass

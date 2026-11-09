extends SceneTree
# Actual pickup/reward entrypoints, isolated from the city and real save files.
const PICKUPS = preload("res://explore/party_pickup.gd")
class Rider extends CharacterBody3D:
	var parked := false
	var mode := "walk"
	var coop_index := 0
	var appearance := {"outfit":"Party custom","shirt":"violet"}
class Menus extends Node:
	var title_ui: Node
class Party extends Node:
	var state := {}
	func engaged() -> bool: return not state.is_empty()
class Host extends Node3D:
	var party_session := false
	var travel_pending := false
	var begin_pending := false
	var menus := Menus.new()
	var players := Node3D.new()
	var lifestyle: Node
	var save := {"bucks":321,"appearance":{"outfit":"Story custom","shirt":"green"},"owned":["upg_token_magnet"]}
	var econ := {}
	var writes := 0
	var msg := ""
	func me() -> Node: return players.get_node_or_null("1")
	func local_riders() -> Array: return [me()]
	func ground(at: Vector2) -> Vector3: return Vector3(at.x,0,at.y)
	@rpc("authority", "call_local", "reliable")
	func set_save(value: Dictionary, text: String):
		writes += 1
		save = value.duplicate(true)
		msg = text
		me().appearance = save.appearance.duplicate(true)
class Life extends Node:
	var main: Node
	var inside := false
	var concert_return := {}
	var rabbit_tokens: Node
	var catalog := {"progression":{},"store":[]}
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(value: bool, label: String):
	checks += 1
	print("PARTY_CURRENCY ","PASS " if value else "FAIL ",label)
	if not value: failures += 1
func run():
	for n in root.get_children(): n.process_mode = Node.PROCESS_MODE_DISABLED
	var host := Host.new(); root.add_child(host)
	host.add_child(host.players); host.add_child(host.menus)
	var rider := Rider.new(); rider.name = "1"; host.players.add_child(rider)
	var remote := Rider.new(); remote.name = "2"; host.players.add_child(remote)
	host.econ = {1:host.save.duplicate(true),2:host.save.duplicate(true)}
	var party := Party.new(); party.name = "Party"; host.add_child(party)
	var life := Life.new(); life.main = host; host.lifestyle = life; host.add_child(life)
	var tokens: Node = load("res://content/rabbit_tokens.gd").new(); tokens.life = life; life.rabbit_tokens = tokens; life.add_child(tokens); tokens.set_process(false)
	tokens.tokens = [{"id":"near","pos":[0,0,0]},{"id":"magnet","pos":[4,0,0]}]
	tokens.caches = [{"id":"cache","name":"Fixture cache","pos":[0,0,0],"cache":true,"value":333}]
	tokens.positions = {"near":Vector3.ZERO,"magnet":Vector3(4,0,0),"cache":Vector3.ZERO}
	tokens._make_coin("near",Vector3.ZERO)
	var progression: Node = load("res://content/progression.gd").new(); progression.life = life; life.add_child(progression); progression.set_process(false)
	var daily: Node = load("res://explore/secrets.gd").new(); daily.main = host; host.add_child(daily); daily.process_mode = Node.PROCESS_MODE_DISABLED; daily.daily_override = "2026-11-09"
	daily._daily_node = Node3D.new(); daily.add_child(daily._daily_node)
	var interact: Node = root.get_node("Interact"); interact.main = host
	PICKUPS.sync_currency(host)
	check(tokens.visible and daily._daily_node.visible,"Story currency is initially visible")
	var saved := host.econ.duplicate(true)
	var look := rider.appearance.duplicate(true)
	for phase in ["lobby","countdown","warmup","playing","results"]:
		host.party_session = true
		party.state = {} if phase == "lobby" else {"phase":phase}
		PICKUPS.sync_currency(host)
		check(not tokens.visible and not daily._daily_node.visible,phase+" immediately hides existing currency visuals")
		check(not tokens._can_collect() and not tokens._claim_for(1,"near",rider) and not tokens._claim_for(2,"cache",remote),phase+" rejects local and authoritative remote claims")
		tokens.claim("near"); progression.magnet_claim("magnet",5.0)
		daily.collect_daily(); daily.pay(75,"stale daily reward"); interact.award(5,"stale tree reward")
		check(host.econ == saved and host.writes == 0 and rider.appearance == look,phase+" changes no wallet, collection, save or custom costume")
		check(tokens.nearest_hint(Vector3.ZERO) == "",phase+" suppresses Rabbit radar")
	host.party_session = false; party.state = {"phase":"playing"}
	PICKUPS.sync_currency(host)
	check(not tokens.visible and not tokens._claim_for(2,"near",remote),"a competition launched from Story has the same isolation")
	party.state = {}
	tokens.call_deferred("claim","near")
	progression.call_deferred("magnet_claim","magnet",5.0)
	daily.call_deferred("collect_daily")
	host.party_session = true
	await process_frame
	check(host.econ == saved and host.writes == 0 and rider.appearance == look,"queued pre-Party callbacks are rejected at mutation time")
	host.party_session = false
	rider.appearance = host.save.appearance.duplicate(true)
	PICKUPS.sync_currency(host)
	check(tokens.visible and daily._daily_node.visible and tokens.visuals.has("near"),"Story return restores retained visuals without marking discoveries found")
	check(tokens._claim_for(1,"near",rider) and int(host.econ[1].bucks) == 521,"ordinary Story token still pays its exact reward")
	check(not tokens._claim_for(1,"near",rider) and host.writes == 1,"Story token remains collectible only once")
	progression.magnet_claim("magnet",5.0)
	check(int(host.econ[1].bucks) == 721 and "magnet" in host.econ[1].rabbit_tokens and host.writes == 2,"Story magnet collection resumes")
	check(rider.appearance == saved[1].appearance,"legitimate Story rewards preserve the saved Story costume")
	interact.main = null
	host.free()
	print("PARTY_CURRENCY RESULT ",checks," checks ",failures," failures")
	quit(1 if failures else 0)

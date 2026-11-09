extends Node3D
# b35 EXPLORE: secrets for a Greenville "Short Hike" (docs/CHECKPOINT-b35-explore.md). One node under Main (main.gd adds
# it before the HUD so its prompt line lands in main.hud_prompt the same frame). It owns:
#   explore/rabbit_ears.gd  the 14 Swamp Rabbit ears (group "rabbit_ears"): more midair hops, worn on the head
#   explore/race.gd         Race the Swamp Rabbit on the trail by Hampton Station
#   golden caches           secrets.json "caches", drawn and paid by content/rabbit_tokens.gd (save.rabbit_caches)
#   gossip                  b39: removed at Bennett's request (no NPC rumor lines / "Overheard" toasts); unused
#   scenic overlooks        F at Liberty Bridge, the Honor Tower, Paris Mountain, the Falls Tower roof: a slow pan that
#                           reveals the secrets in view
#   golden rabbit of the day one real-day spot from secrets.json "daily", a small bonus and a streak
#   Mice on Main            finishing the hunt (interact/minigames.gd) pays a Goodnight Moon prize
#   the Ear Keeper's Cart   three ears for sale outside Reedy Rides
# Group "secrets": neighborhood_progress() -> {name: [found, total]}, map_markers() -> [{pos, kind, label}],
# collection() -> rows for the collection screen. State: save.secrets {revealed, overlooks, daily, streak, race, mice}.
const DATA := "res://explore/secrets.json"
const GLINT = preload("res://explore/glint.gd")
const PARTY = preload("res://explore/party_pickup.gd")  # b52 COLLECT
const CONTENT = preload("res://content/content.gd")
const FALLS_TOWER := "res://assets/v3/heroes/falls_tower.glb"
const FALLS_TOWER_AT := Vector3(51.057, 2.922, -87.309)
const DAILY_BUCKS := 75

var main: Node
var data: Dictionary = {}
var ears: Node
var tails: Node
var legs: Node
var race: Node
var shortcuts: Node  # b36 SEASONS
var seasonal: Node   # b36 SEASONS
var prompt := ""              # this frame's prompt line (appended to main.hud_prompt)
var _prompt_action := Callable()
var _gossip_t := 40.0         # the first rumour comes after a little while
var _tick := 0.0
var _t := 0.0
var _hoods := {}              # secret id -> neighbourhood / park display name
var _tower_body: StaticBody3D
var _daily_node: Node3D
var _daily_key := ""
var daily_override := ""      # checks: a fixed date key
var look := {}                # the overlook pan in progress
var _cart: Node3D

func _ready():
	name = "ExploreSecrets"
	add_to_group("secrets")
	process_priority = 0
	if main == null: main = get_parent()
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	ears = load("res://explore/rabbit_ears.gd").new()
	ears.sec = self
	ears.main = main
	ears.hidden = data.ears
	ears.shop = data.shop
	add_child(ears)
	tails = load("res://explore/rabbit_tails.gd").new()
	tails.sec = self
	tails.main = main
	tails.hidden = data.get("tails", [])
	add_child(tails)
	legs = load("res://explore/rabbit_legs.gd").new()
	legs.sec = self
	legs.main = main
	legs.hidden = data.get("legs", [])
	add_child(legs)
	race = load("res://explore/race.gd").new()
	race.sec = self
	race.main = main
	add_child(race)
	# b36 SEASONS: shortcut gates (explore/shortcuts.gd) and seasonal events (events/seasonal.gd) live under this node so
	# their prompts join main.hud_prompt in the same frame (the Events autoload processes before Main)
	shortcuts = load("res://explore/shortcuts.gd").new()
	shortcuts.sec = self
	shortcuts.main = main
	add_child(shortcuts)
	if ResourceLoader.exists("res://events/seasonal.gd"):
		seasonal = load("res://events/seasonal.gd").new()
		seasonal.sec = self
		seasonal.main = main
		add_child(seasonal)

# --- save helpers --------------------------------------------------------------------------------------

func st() -> Dictionary:
	return main.econ.get(multiplayer.get_unique_id(), main.save)

func state() -> Dictionary:
	var s := st()
	if not s.get("secrets") is Dictionary: s.secrets = {}
	var g: Dictionary = s.secrets
	for k in ["revealed", "overlooks"]:
		if not g.get(k) is Array: g[k] = []
	if not g.get("daily") is Dictionary: g.daily = {}
	if not g.get("race") is Dictionary: g.race = {}
	return g

# Host / offline: main.set_save (writes the slot, sets the HUD line). A co-op client: its own save file.
func commit(s: Dictionary, text := ""):
	var uid := multiplayer.get_unique_id()
	if main.econ.has(uid):
		main.set_save.rpc_id(uid, s, text if text != "" else main.msg)
	else:
		main.save = s
		if text != "": main.msg = text
		if not bool(main.get("party_session")):
			FileAccess.open(main.SAVE, FileAccess.WRITE).store_string(JSON.stringify(main.save))

func pay(bucks: int, text: String):
	if PARTY.suspended(main): return
	var s := st()
	s.bucks = int(s.get("bucks", 0)) + bucks
	commit(s, text)

func explore() -> Node:
	var ix := get_node_or_null("/root/Interact")
	return ix.get("explore") if ix else null

func toast(kicker: String, title: String, line := "", secs := 3.6):
	var ex := explore()
	if ex and ex.has_method("show_toast") and ex.toast: ex.show_toast(kicker, title, line, secs)

func can_collect(p: Node3D) -> bool:
	if PARTY.suspended(main): return false
	if p == null or main.travel_pending or main.begin_pending or get_tree().paused: return false
	if main.menus == null or main.menus.title_ui != null or ControllerUI.blocks_gameplay(): return false
	if p.get("mode") == "plane" or (main.lifestyle and main.lifestyle.inside): return false
	if main.cutscenes and main.cutscenes.active(): return false
	var ex := explore()
	if ex and ex.photo and ex.photo.active: return false
	return true

# --- the secret list ---------------------------------------------------------------------------------------

var _tops := {}
func _v3(a: Array) -> Vector3:
	if a[1] is String and a[1] == "top":  # the first collider from above (a bridge deck), once its tile has streamed
		var key := "%s,%s" % [a[0], a[2]]
		if _tops.has(key): return _tops[key]
		var q := Vector2(float(a[0]), float(a[2]))
		var g: Vector3 = main.ground(q)
		var rq := PhysicsRayQueryParameters3D.create(g + Vector3.UP * 60.0, g + Vector3.DOWN * 2.0)
		var hit := get_world_3d().direct_space_state.intersect_ray(rq)
		if hit.is_empty() or hit.position.y < g.y + 1.0: return g
		_tops[key] = hit.position
		return hit.position
	if a[1] == null:
		return main.ground(Vector2(float(a[0]), float(a[2])))
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func secret_pos(e: Dictionary) -> Vector3:
	if e.has("pos"): return _v3(e.pos)
	if e.has("landmark") and main.lm.has(e.landmark): return main.lm[e.landmark]
	return Vector3.INF

func secret_xz(e: Dictionary) -> Vector2:
	if e.has("pos"): return Vector2(float(e.pos[0]), float(e.pos[2]))
	if e.has("landmark") and main.lm.has(e.landmark): return Vector2(main.lm[e.landmark].x, main.lm[e.landmark].z)
	return Vector2.INF

# Every placed secret: {id, kind ear|cache|legacy, ...the json row}
func all_secrets() -> Array:
	var out := []
	for e in data.ears: out.append(e.merged({"kind": "ear"}))
	for e in data.get("tails", []): out.append(e.merged({"kind": "tail"}))
	for e in data.get("legs", []): out.append(e.merged({"kind": "legs"}))
	for e in data.caches: out.append(e.merged({"kind": "cache"}))
	for e in data.legacy: out.append(e.merged({"kind": "legacy"}))
	return out.filter(func(e): return preload("res://content/difficulty.gd").pickup_available(main, e))

func is_found(e: Dictionary) -> bool:
	var s := st()
	match e.kind:
		"ear": return e.id in ears.owned()
		"tail": return e.id in tails.owned()
		"legs": return e.id in legs.owned()
		"cache":
			var c = s.get("rabbit_caches", [])
			return c is Array and e.id in c
		"legacy": return e.get("found_key", e.id) in s.get("found", [])
	return false

func revealed(id: String) -> bool:
	return id in state().revealed

func reveal(id: String) -> bool:
	var g := state()
	if id in g.revealed: return false
	g.revealed.append(id)
	return true

# hops a secret needs (0 for walk / swim / elevator), 99 for the jetpack
static func hops_needed(needs: String) -> int:
	if needs.begins_with("hops:"): return int(needs.trim_prefix("hops:"))
	return 99 if needs == "jetpack" else 0

func within_reach(e: Dictionary) -> bool:
	var h := hops_needed(str(e.get("needs", "walk")))
	if h == 99:
		var p = main.me()
		return p != null and "jetpack" in p.allowed
	return h <= ears.count()

func hood(e: Dictionary) -> String:
	if _hoods.has(e.id): return _hoods[e.id]
	if e.has("hood"): return str(e.hood)
	var q := secret_xz(e)
	var label := str(e.get("place", "Greenville"))
	var ex := explore()
	if ex and q.is_finite():
		var found := false
		for np in ex.places.get("neighborhoods", []):
			if CONTENT.in_rings(np.rings, q):
				label = ex.profiles.get(np.key, {}).get("display_name", str(np.name).capitalize())
				found = true
				break
		if not found:
			for pk in ex.places.get("parks", []):
				if CONTENT.in_rings(pk.rings, q):
					label = pk.display
					break
	_hoods[e.id] = label
	return label

func neighborhood_progress() -> Dictionary:
	var out := {}
	for e in all_secrets():
		var k := hood(e)
		if not out.has(k): out[k] = [0, 0]
		out[k][1] += 1
		if is_found(e): out[k][0] += 1
	return out

# Revealed, unfound secrets ("?"), today's golden rabbit once heard of, the race start and the Ear Keeper's Cart.
func map_markers() -> Array:
	var out := []
	for e in all_secrets():
		if revealed(e.id) and not is_found(e):
			var at := secret_pos(e)
			if not at.is_finite(): continue
			out.append({"pos": at, "kind": "secret_" + e.kind, "label": "? " + (str(e.place) if e.kind != "ear" else "Swamp Rabbit ear"), "id": e.id})
	var d := daily_spot()
	if not d.is_empty() and revealed("daily:" + daily_key()) and not daily_found():
		out.append({"pos": daily_pos(), "kind": "secret_daily", "label": "? Golden rabbit", "id": "daily"})
	if race and race.start.is_finite():
		out.append({"pos": race.start, "kind": "race", "label": "Race the Swamp Rabbit", "id": "race"})
	if ears.next_price() > 0:
		out.append({"pos": _v3(data.shop.pos), "kind": "shop", "label": data.shop.name, "id": "ear_shop"})
	# b36: shortcut markers are not merged here: ui/map_overlay.gd polls group "shortcuts" itself and draws them as diamonds
	return out

# Rows for ui/collection_screen.gd: {id, kind, name, place, neighborhood, needs, hint, found, revealed}
func collection() -> Array:
	var out := []
	for e in all_secrets():
		var f := is_found(e)
		var r := f or revealed(e.id)
		out.append({"id": e.id, "kind": e.kind, "name": e.name if r else "???", "place": e.place if r else hood(e),
			"neighborhood": hood(e), "needs": e.get("needs", "walk"), "hint": e.hint if r else "", "found": f, "revealed": r,
			"value": int(e.get("value", 0))})
	return out

func extras() -> Dictionary:  # the small counters for the collection screen
	var g := state()
	return {"ears": ears.count(), "ears_total": ears.TOTAL, "max_hops": ears.max_hops(), "overlooks": g.overlooks.size(),
		"overlooks_total": data.overlooks.size(), "daily_streak": int(g.get("streak", 0)), "daily_total": int(g.get("daily_total", 0)),
		"race_wins": int(g.race.get("wins", 0)), "race_best_s": float(g.race.get("best", 0.0)), "mice_prize": bool(g.get("mice", false))}

# --- per frame ---------------------------------------------------------------------------------------------

func sync_party_visibility():
	if is_instance_valid(_daily_node): _daily_node.visible = not PARTY.suspended(main)

func _process(dt: float):
	_t += dt
	sync_party_visibility()
	var p: Node3D = main.me()
	prompt = ""
	_prompt_action = Callable()
	if p == null or main.get_node_or_null("World") == null: return
	if _unpark and not main.travel_pending:
		_unpark = false
		p.parked = false
	if PARTY.suspended(main):
		return
	if not look.is_empty():
		_pan(p, dt)
		return
	var ok := can_collect(p)
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.25
		_tower(p)
		_daily(p, ok)
	if ok and not p.parked:
		_overlook_prompt(p)
		_cart_prompt(p)
		race.prompt_for(p)
		# b39 UI (Bennett): the NPC rumor ("Overheard") text is removed; _gossip() is no longer called
	if prompt != "" and not (main.cutscenes and main.cutscenes.active()):
		var hp: String = main.hud_prompt
		if not preload("res://ui/hud.gd").is_prompt(hp):
			main.hud_prompt = hp + "\n" + prompt
			if Input.is_action_just_pressed("use") and _prompt_action.is_valid():
				_prompt_action.call()

func offer(line: String, action: Callable):
	if prompt != "": return
	prompt = line
	_prompt_action = action

# --- the Falls Tower roof: the hero glb has no collider here (it is drawn in the falls district), so its own
# triangles become one while the rider is within 300 m. --------------------------------------------------------
func _tower(p: Node3D):
	var near := Vector2(p.global_position.x - FALLS_TOWER_AT.x, p.global_position.z - FALLS_TOWER_AT.z).length() < 300.0
	# b35 integration: the world builder now keeps the tower's own trimesh collider (group "falls_tower_collision") on
	# every renderer; this runtime copy is only a fallback when that one is absent (no double collision)
	if get_tree().get_first_node_in_group("falls_tower_collision") != null:
		near = false
	if near and _tower_body == null and ResourceLoader.exists(FALLS_TOWER):
		_tower_body = tower_body()
		if _tower_body: main.get_node("World").add_child(_tower_body)
	elif not near and is_instance_valid(_tower_body):
		_tower_body.queue_free()
		_tower_body = null

static func tower_body() -> StaticBody3D:
	var root: Node3D = load(FALLS_TOWER).instantiate()
	var faces := PackedVector3Array()
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null: continue
		var xf := Transform3D()
		var n: Node = m
		while n != root and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for v in m.mesh.get_faces(): faces.append(xf * v)
	root.free()
	if faces.is_empty(): return null
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "b35_falls_tower_collision"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.position = FALLS_TOWER_AT
	return body

# --- gossip ------------------------------------------------------------------------------------------------
func _gossip(p: Node3D, dt: float):
	_gossip_t -= dt
	if _gossip_t > 0.0: return
	_gossip_t = 4.0  # look again soon when nobody is near
	var story := get_tree().get_first_node_in_group("story_state")
	if story and story.has_method("is_free_exploration") and not story.is_free_exploration(): return
	var cr := get_node_or_null("/root/Crowd")
	if cr == null or cr.get("agents") == null: return
	var here := Vector2(p.global_position.x, p.global_position.z)
	var who = null
	for a in cr.agents:
		if a.get("hidden", false) or a.get("node") == null: continue
		if a.type in cr.NPC_TYPES and a.xz.distance_to(here) < 9.0:
			who = a
			break
	if who == null: return
	var pick := gossip_pick(here)
	if pick.is_empty(): return
	_gossip_t = float(data.get("gossip_cooldown_s", 75.0))
	reveal(pick.id)
	commit(st())
	if cr.has_method("say"): cr.say(who, pick.line, Vector3.INF, 6.0)
	toast("Overheard", "\"%s\"" % pick.line, "A ? is on your map.", 5.0)

# The rumour to tell: today's golden rabbit first, then the nearest unrevealed secret the player can reach now,
# then the nearest one at all (something to look forward to).
func gossip_pick(here: Vector2) -> Dictionary:
	var dk := "daily:" + daily_key()
	if not daily_spot().is_empty() and not revealed(dk) and not daily_found():
		return {"id": dk, "line": "Have you seen the golden rabbit today? Someone saw it near %s." % daily_spot().name}
	var best := {}
	var best_d := INF
	for pass_ in 2:
		for e in all_secrets():
			if revealed(e.id) or is_found(e): continue
			if pass_ == 0 and not within_reach(e): continue
			var d := secret_xz(e).distance_to(here)
			if d < best_d:
				best_d = d
				best = {"id": e.id, "line": e.gossip}
		if not best.is_empty(): return best
	return best

# --- scenic overlooks --------------------------------------------------------------------------------------
func _overlook_prompt(p: Node3D):
	var here := Vector2(p.global_position.x, p.global_position.z)
	for o in data.overlooks:
		if here.distance_to(Vector2(float(o.pos[0]), float(o.pos[2]))) > float(o.radius): continue
		var at := _v3(o.pos)
		if not at.is_finite(): continue
		if Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < float(o.radius) and absf(p.global_position.y - at.y) < 3.0:
			offer("F: take in the view from %s" % o.name, start_overlook.bind(o.id))
			return

func start_overlook(id: String) -> bool:
	var p: Node3D = main.me()
	var o: Dictionary = {}
	for x in data.overlooks:
		if x.id == id: o = x
	if p == null or o.is_empty(): return false
	p.parked = true
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	var yaw0: float = p.rotation.y + PI
	if p.get("cam") and p.cam:
		var f: Vector3 = -p.cam.global_transform.basis.z
		yaw0 = atan2(-f.x, -f.z)
	look = {"o": o, "t": 0.0, "dur": 16.0, "yaw0": yaw0, "found": 0}
	var g := state()
	if not id in g.overlooks:
		g.overlooks.append(id)
		commit(st())
	toast("Scenic overlook", o.name, o.line, 5.0)
	return true

var _unpark := false  # b36: an overlook pan ended by map travel; teleport() restores "parked", so release it after
func end_overlook():
	var p: Node3D = main.me()
	if p:
		p.parked = false
		if main.travel_pending: _unpark = true
		p._cam_fresh = true
	var n: int = look.get("found", 0)
	look = {}
	if n > 0: toast("From up here", "%d secret%s spotted" % [n, "" if n == 1 else "s"], "Check your map for the ? marks.")

func _pan(p: Node3D, dt: float):
	look.t += dt
	var u: float = look.t / look.dur
	var yaw: float = look.yaw0 + TAU * smoothstep(0.0, 1.0, u)
	var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var o: Dictionary = look.o
	# secrets in the sweep: reveal what the view passes over (within reveal_m)
	var here := Vector2(p.global_position.x, p.global_position.z)
	for e in all_secrets():
		if revealed(e.id) or is_found(e): continue
		var q := secret_xz(e)
		if not q.is_finite() or q.distance_to(here) > float(o.reveal_m): continue
		var ang := atan2(-(q.x - here.x), -(q.y - here.y))
		if absf(wrapf(ang - yaw, -PI, PI)) < 0.2:
			reveal(e.id)
			look.found = int(look.found) + 1
			toast("Something glints", str(e.place), "%s away." % preload("res://ui/units.gd").distance(q.distance_to(here)), 2.4)
	if p.get("cam") and p.cam:
		var eye: Vector3 = p.global_position + Vector3.UP * 2.4 - dir * 3.2
		var target: Vector3 = p.global_position + dir * 80.0 + Vector3.DOWN * 14.0
		var want := Transform3D(Basis(), eye).looking_at(target, Vector3.UP)
		p.cam.global_transform = p.cam.global_transform.interpolate_with(want, 1.0 - exp(-3.0 * dt))
	var skip: bool = look.t > 0.6 and (Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("use") or Input.is_action_just_pressed("ui_cancel"))
	if u >= 1.0 or skip or not can_collect(p):
		if not look.is_empty() and int(look.found) > 0: commit(st())
		end_overlook()

# --- the golden rabbit of the day ----------------------------------------------------------------------------
func daily_key() -> String:
	return daily_override if daily_override != "" else Time.get_date_string_from_system()

func daily_spot() -> Dictionary:
	var spots: Array = data.get("daily", [])
	if spots.is_empty(): return {}
	return spots[posmod(hash(daily_key() + "srs"), spots.size())]

func daily_pos() -> Vector3:
	var d := daily_spot()
	return main.ground(Vector2(float(d.xz[0]), float(d.xz[1])))

func daily_found() -> bool:
	return str(state().daily.get("date", "")) == daily_key() and bool(state().daily.get("found", false))

func _daily(p: Node3D, ok: bool):
	if PARTY.suspended(main):
		sync_party_visibility()
		return
	var key := daily_key()
	if key != _daily_key:
		_daily_key = key
		if is_instance_valid(_daily_node): _daily_node.queue_free()
		_daily_node = null
	var d := daily_spot()
	if d.is_empty() or daily_found():
		if is_instance_valid(_daily_node): _daily_node.queue_free()
		_daily_node = null
		return
	var q := Vector2(float(d.xz[0]), float(d.xz[1]))
	var dist := PARTY.nearest_xz(main, q)  # b52 COLLECT: any local co-op rider draws (and picks up) it
	if dist > 500.0:
		if is_instance_valid(_daily_node): _daily_node.queue_free()
		_daily_node = null
		return
	var at := daily_pos()
	if _daily_node == null:
		_daily_node = _golden_rabbit()
		add_child(_daily_node)
	_daily_node.position = at
	_daily_node.get_node("Body").rotation.y = _t * 0.8
	for r in PARTY.riders(main):  # b52 COLLECT: player 1 or any local co-op rider
		if (ok if r == p else can_collect(r)) and ears.reach(r.global_position, at):
			collect_daily()
			PARTY.announce(main, r, "the golden rabbit")
			break

func collect_daily():
	if PARTY.suspended(main) or daily_found(): return
	var g := state()
	var key := daily_key()
	var prev := str(g.daily.get("date", ""))
	var yesterday := Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string(key + "T12:00:00") - 86400)
	g.streak = int(g.get("streak", 0)) + 1 if prev == yesterday else 1
	g.daily = {"date": key, "found": true}
	g.daily_total = int(g.get("daily_total", 0)) + 1
	var bonus: int = DAILY_BUCKS + 15 * mini(int(g.streak) - 1, 5)
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"): au.play_event("coin_pickup", null, -2.0, 0.9)
	pay(bonus, "Golden rabbit of the day! +%d Rabbit Bucks" % bonus)
	toast("Golden rabbit of the day", daily_spot().name, "Streak: %d day%s. A new one hides tomorrow." % [g.streak, "" if g.streak == 1 else "s"])

func _golden_rabbit() -> Node3D:
	var n := Node3D.new()
	n.name = "GoldenRabbit"
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = 0.05
	n.add_child(body)
	race.rabbit_parts(body, GLINT.gold_mat(1.2), GLINT.flat_mat(Color("fff2bb"), 0.4), 1.2)
	GLINT.star(n, Vector3.UP * 1.3, Color(1.0, 0.86, 0.45), 600.0, 0.7)
	GLINT.beam(n, Vector3.ZERO, Color(1.0, 0.85, 0.4), 20.0, 600.0)
	return n

# --- the Ear Keeper's Cart (a fictional cart outside Reedy Rides) ------------------------------------------------
func _cart_prompt(p: Node3D):
	var d := Vector2(p.global_position.x - float(data.shop.pos[0]), p.global_position.z - float(data.shop.pos[2])).length()
	if d > 160.0 and _cart == null: return
	var at := _v3(data.shop.pos)
	if not at.is_finite(): return
	if d < 120.0 and _cart == null:
		_cart = _make_cart()
		add_child(_cart)
		_cart.position = at
		_cart.rotation.y = PI * 0.5
	elif d > 160.0 and _cart:
		_cart.queue_free()
		_cart = null
	if d > 3.2: return
	var price: int = ears.next_price()
	if price < 0:
		offer("F: chat with the Ear Keeper (all ears sold)", func(): main.msg = "The Ear Keeper: \"All sold out, sugar. The rest are out there in Greenville.\"")
	else:
		offer("F: buy a Swamp Rabbit ear for %d Rabbit Bucks" % price, func(): ears.buy())

func _make_cart() -> Node3D:
	var n := Node3D.new()
	n.name = "EarKeeperCart"
	var wood := GLINT.flat_mat(Color("7a5236"))
	var green := GLINT.flat_mat(Color("4e7a3a"))
	var cream := GLINT.flat_mat(Color("f1e3c2"))
	var b := BoxMesh.new()
	b.size = Vector3(1.8, 0.9, 0.9)
	GLINT._part(n, b, Vector3(0, 0.75, 0), wood)
	var top := BoxMesh.new()
	top.size = Vector3(1.9, 0.06, 1.0)
	GLINT._part(n, top, Vector3(0, 1.22, 0), cream)
	for i in 4:  # striped awning
		var s := BoxMesh.new()
		s.size = Vector3(0.48, 0.04, 1.2)
		GLINT._part(n, s, Vector3(-0.72 + i * 0.48, 2.25, 0.1), green if i % 2 == 0 else cream, Vector3(-12, 0, 0))
	var post := CylinderMesh.new()
	post.top_radius = 0.03
	post.bottom_radius = 0.03
	post.height = 1.1
	for x in [-0.88, 0.88]:
		GLINT._part(n, post, Vector3(x, 1.75, -0.4), wood)
		GLINT._part(n, post, Vector3(x, 1.75, 0.45), wood)
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.32
	wheel.bottom_radius = 0.32
	wheel.height = 0.06
	for x in [-0.6, 0.6]:
		GLINT._part(n, wheel, Vector3(x, 0.32, 0.48), GLINT.flat_mat(Color("3a2a1c")), Vector3(90, 0, 0))
	for x in [-0.45, 0.0, 0.45]:  # ears on display
		GLINT.ear_mesh(n, Vector3(x, 1.25, 0), 0.6, 0.8)
	var board := Label3D.new()
	board.text = "THE EAR KEEPER\nSwamp Rabbit ears"
	board.font_size = 42
	board.pixel_size = 0.006
	board.outline_size = 8
	board.modulate = Color("ffe7a8")
	board.position = Vector3(0, 2.62, 0.2)
	board.visibility_range_end = 60.0
	n.add_child(board)
	return n

# --- Mice on Main (interact/minigames.gd calls this when an activity completes) ----------------------------------
func activity_complete(id: String):
	if id != "mice_on_main": return
	var g := state()
	if g.get("mice", false): return
	g.mice = true
	var prize := int(data.get("mice_prize", 300))
	pay(prize, "All nine Mice on Main! +%d Rabbit Bucks" % prize)
	toast("Mice on Main", "Goodnight, mice", "All nine found, from the Hyatt to the Westin Poinsett. +%d Rabbit Bucks" % prize, 5.0)

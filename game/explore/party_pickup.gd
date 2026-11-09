extends RefCounted
# b52 COLLECT (Bennett, local co-op on the Deck: "only player one can collect golden rabbits"): any rider this
# instance drives (player 1, then local co-op riders 2-4) picks up collectibles. Rewards still land in player 1's
# save once; coop.gd _share() passes the gain on to the joined slots (a guest's earnings stay session-only).
# Online each peer still only drives its own rider, so main.local_riders() is just main.me() there.

# A Party session includes its lobby and results. A match launched from Story
# also suspends exploration rewards until that match has fully relinquished it.
static func suspended(main: Node) -> bool:
	return is_instance_valid(main) and (main.get("party_session") == true or preload("res://party/input_guard.gd").competition_active(main))

# Called by Main's world transition sync as well as each pickup's own tick.
# Visibility changes immediately; the Story collection and wallet stay intact.
static func sync_currency(main: Node):
	if not is_instance_valid(main): return
	var life: Node = main.get("lifestyle")
	if is_instance_valid(life):
		var tokens: Node = life.get("rabbit_tokens")
		if is_instance_valid(tokens) and tokens.has_method("sync_party_visibility"): tokens.sync_party_visibility()
	var secrets := main.get_node_or_null("ExploreSecrets")
	if secrets and secrets.has_method("sync_party_visibility"): secrets.sync_party_visibility()

# Player 1 first, then the local co-op riders.
static func riders(main: Node) -> Array:
	if main == null: return []
	if main.has_method("local_riders"): return main.local_riders()
	var p = main.me()
	return [p] if p else []

# The rider nearest to a world XZ (drawing / streaming a pickup follows whoever is closest).
static func nearest_xz(main: Node, q: Vector2) -> float:
	var best := INF
	for r in riders(main):
		best = minf(best, Vector2(r.global_position.x, r.global_position.z).distance_to(q))
	return best

# 0 for player 1 (or an online peer's own rider), 2-4 for a local co-op rider.
static func index_of(r: Node) -> int:
	return int(r.get("coop_index")) if r and r.get("coop_index") != null else 0

# A local co-op rider found something: name them on the shared line and in their own view's note.
static func announce(main: Node, r: Node, what: String):
	var i := index_of(r)
	if i <= 0 or main == null: return
	var line := "P%d found %s!" % [i, what]
	main.msg = line
	var coop = main.get("coop")
	if coop == null: return
	for m in coop.members:
		if int(m.index) == i:
			m.note = line
			m.note_t = 4.0

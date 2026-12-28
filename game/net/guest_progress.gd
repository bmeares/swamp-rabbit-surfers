extends RefCounted
## Each guest owns a local save. Only the host settles shared rewards and shop
## requests. Reliable messages in opposite directions can pass one another.
signal updated

const ADJUSTMENT := "_ride_adjustment"
const LOOK_VERSION := "_ride_look"
const RECEIPTS := ["bakery_loops", "unity_trial_best",
	"coop_story_pending", "coop_story_completed", "coop_story_log", "community"]
const COLLECTED := ["owned", "found", "rabbit_tokens", "rabbit_caches",
	"rabbit_ears", "rabbit_legs", "rabbit_tails", "rabbit_powerup_purchases"]
# New personal unlocks affect the host's shop and district access checks.
const ACCESS := ["owned", "done", "story_completed", "quests", "bcycle_rented"]

var _peer_id := 0
var _slot := ""
var _host_bucks := 0
var _sent := {}
var _holds := {}
var _look_version := 0

func begin(peer: MultiplayerPeer, slot: String, local: Dictionary):
	_peer_id = peer.get_instance_id()
	_slot = slot
	_host_bucks = int(local.get("bucks", 0))
	_sent = _personal(local)
	_holds.clear()
	_look_version = 0

func reserved(peer: MultiplayerPeer, slot: String) -> int:
	if peer == null or peer.get_instance_id() != _peer_id or slot != _slot: return 0
	var total := 0
	for cost in _holds.values(): total += int(cost)
	return total

func reserve(peer: MultiplayerPeer, slot: String, local: Dictionary, order: String, price: int) -> bool:
	if peer == null or peer.get_instance_id() != _peer_id or slot != _slot: return false
	if _holds.has(order) or price < 0 or price + reserved(peer, slot) > int(local.get("bucks", 0)): return false
	_holds[order] = price
	return true

func settle(order: String):
	_holds.erase(order)

func pending(peer: MultiplayerPeer, slot: String, order: String) -> bool:
	return peer != null and peer.get_instance_id() == _peer_id and slot == _slot and _holds.has(order)

func changed_look() -> int:
	_look_version += 1
	return _look_version

func _personal(local: Dictionary) -> Dictionary:
	var changes := {ADJUSTMENT: int(local.get("bucks", 0)) - _host_bucks}
	for key in ACCESS:
		if local.has(key): changes[key] = local[key]
	# A Trail Cookie works as a coin magnet, which the host checks.
	var progress = local.get("progression")
	if progress is Dictionary and progress.get("snacks") is Array: changes.snacks = progress.snacks
	return changes.duplicate(true)

func outgoing(peer: MultiplayerPeer, slot: String, local: Dictionary) -> Dictionary:
	if _peer_id != peer.get_instance_id() or _slot != slot: return {}
	var changes := _personal(local)
	if changes == _sent: return {}
	_sent = changes
	return changes

static func _collect(account: Dictionary, key: String, ids: Array):
	var have: Array = account.get_or_add(key, [])
	for id in ids:
		if id not in have: have.append(id)

# A running total makes the last applied personal adjustment both the receipt
# for the guest and the starting point for the host's next transaction.
static func apply_personal(account: Dictionary, changes: Dictionary):
	var amount := int(changes.get(ADJUSTMENT, 0))
	var delta := amount - int(account.get(ADJUSTMENT, 0))
	account.bucks = maxi(0, int(account.get("bucks", 0)) + delta)
	account[ADJUSTMENT] = amount
	if changes.get("owned") is Array: _collect(account, "owned", changes.owned)
	for key in ["done", "story_completed"]:
		if changes.get(key) is Array: account[key] = changes[key]
	if changes.get("quests") is Dictionary: account.quests = changes.quests
	if changes.get("bcycle_rented") is bool: account.bcycle_rented = changes.bcycle_rented
	if changes.get("snacks") is Array:
		if not account.get("progression") is Dictionary: account.progression = {}
		account.progression.snacks = changes.snacks

func receive(peer: MultiplayerPeer, slot: String, local: Dictionary, snapshot: Dictionary) -> Dictionary:
	if snapshot.is_empty(): return local
	if _peer_id != peer.get_instance_id() or slot != _slot:
		begin(peer, slot, local)
	# Subtract the part of this reply that's already in the guest's wallet.
	# A purchase can arrive before or after a local pickup or decorating order.
	var balance := int(snapshot.get("bucks", 0)) - int(snapshot.get(ADJUSTMENT, 0))
	local.bucks = maxi(0, int(local.get("bucks", 0)) + balance - _host_bucks)
	_host_bucks = balance
	# A reward sent before the guest left the wardrobe can carry their old
	# clothes. Only accept a look that includes their latest local change.
	if int(snapshot.get(LOOK_VERSION, 0)) == _look_version:
		for key in ["appearance", "outfit"]:
			if snapshot.has(key): local[key] = snapshot[key]
	for key in RECEIPTS:
		if snapshot.has(key): local[key] = snapshot[key]
	for key in COLLECTED:
		if snapshot.get(key) is Array: _collect(local, key, snapshot[key])
	preload("res://content/free_play_unlocks.gd").grant(local)
	updated.emit()
	return local

extends RefCounted
## One balance for every counter. While an online order is on its way,
## the unconfirmed price remains on disk but can't pay for a second item.

static func available(main: Node, account: Dictionary) -> int:
	var balance := int(account.get("bucks", 0))
	var guest = main.get("_guest_progress")
	if guest and main.is_inside_tree() and is_same(account, main.save):
		balance -= guest.reserved(main.multiplayer.multiplayer_peer, main.SAVE)
	return maxi(balance, 0)

static func pending(main: Node, order: String) -> bool:
	var guest = main.get("_guest_progress")
	return guest != null and main.is_inside_tree() and guest.pending(main.multiplayer.multiplayer_peer, main.SAVE, order)

# Move the couch co-op baseline by the price at the instant of checkout.
# A refund isn't income and a payment can't swallow a just-earned reward.
static func adjust(main: Node, account: Dictionary, change: int):
	if change == 0: return
	var coop = main.get("coop")
	if coop and (is_same(account, main.save) or is_same(account, main.econ.get(1))):
		coop.exclude_order(change)
	account.bucks = int(account.get("bucks", 0)) + change

extends RefCounted
## Only the changed piece or finish belongs to a decorating action. A letter,
## trophy or other reward arriving meanwhile must survive both Undo and Redo.
## History is local to this visit and never serialized with the rider's save.
const LIMIT := 64
var past: Array[Dictionary] = []
var future: Array[Dictionary] = []

func clear():
	past.clear()
	future.clear()

func record(before: Dictionary, after: Dictionary, price := -1, index := -1):
	if before == after: return
	past.append({"before": before.duplicate(), "after": after.duplicate(), "price": price, "index": index})
	if past.size() > LIMIT: past.pop_front()
	future.clear()

func step(home: Node, forward: bool) -> String:
	var source := future if forward else past
	var destination := past if forward else future
	if source.is_empty() or not home.held.is_empty(): return ""
	var edit: Dictionary = source.back()
	var from: Dictionary = edit.before if forward else edit.after
	var to: Dictionary = edit.after if forward else edit.before
	var room: Dictionary = home.state()
	var message := ""
	if to.has("floor"):
		room.wall = to.wall
		room.floor = to.floor
		home._apply_colors()
		message = "Redid room colors" if forward else "Undid room colors"
	else:
		var piece := from if to.is_empty() else to
		var id := str(piece.id)
		var uid := int(piece.uid)
		# The game can add keepsakes while the drawer is open. Never overwrite
		# another change, take a trophy off a table, or duplicate an item.
		if home.rec_by_uid(uid) != from: return "That piece has changed."
		if not from.is_empty() and home.has_things_on_top(from): return "Clear the tabletop first."
		if not to.is_empty():
			var reason: String = home.can_place(to, uid)
			if reason != "": return reason
			if from.is_empty() and edit.price < 0 and home.stored_n(id) < 1:
				return "That piece is already in the room."
		var price := int(edit.price)
		if price >= 0:
			# A purchase made as part of Place is one reversible action. A
			# separate order from the catalog remains in the rider's storage.
			if forward and price > home.available_bucks(): return "You need more Rabbit Bucks."
			if not forward and home.owned_n(id) < 1: return "That piece has changed."
			home.adjust_order(id, price, forward)
		if not from.is_empty(): room.placed.erase(from)
		if not to.is_empty():
			room.placed.insert(clampi(int(edit.index), 0, room.placed.size()), to.duplicate())
			home.point_at(to)
		home.rebuild_decor()
		message = ("Redid " if forward else "Undid ") + str(home.items[id].name)
		if price > 0: message += ("  ·  −%d bucks" if forward else "  ·  +%d bucks") % price
	destination.append(source.pop_back())
	home.commit()
	return message

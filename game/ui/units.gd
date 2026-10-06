extends RefCounted
static func distance(metres: float) -> String:
	if metres >= 160.9344: return "%.1f mi" % (metres / 1609.344)
	return "%d ft" % roundi(metres * 3.280839895)
static func feet(metres: float) -> String:
	return "%d ft" % roundi(metres * 3.280839895)

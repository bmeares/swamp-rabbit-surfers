extends RefCounted
# US display units for everything the player reads. The world, physics and save data stay in meters (and m/s);
# convert only here, at display time. Distances: feet under 0.1 mi ("40 ft", "315 ft"), then miles ("0.4 mi", "2.3 mi").
const FT_PER_M := 3.280839895
const M_PER_MI := 1609.344
const MPH_PER_MPS := 2.236936

# A distance in meters as "315 ft" / "0.4 mi" / "12.6 mi".
static func distance(meters: float) -> String:
	if absf(meters) >= M_PER_MI * 0.1: return miles(meters)
	return feet(meters)

# Feet, rounded the way people say them: to the foot under 50 ft, to 5 ft under 200 ft, then to 10 ft ("1,240 ft").
static func feet(meters: float) -> String:
	var ft := meters * FT_PER_M
	var a := absf(ft)
	var step := 1 if a < 50.0 else (5 if a < 200.0 else 10)
	return "%s ft" % comma(roundi(ft / step) * step)

# Feet with one decimal, for small exact stats ("6.2 ft").
static func feet_1(meters: float) -> String:
	return "%.1f ft" % (meters * FT_PER_M)

static func miles(meters: float) -> String:
	return "%s mi" % miles_num(meters)

# The bare mile figure with one decimal ("6.2"), for "3.1 / 6.2 mi" progress text.
static func miles_num(meters: float) -> String:
	var mi := meters / M_PER_MI
	if absf(mi) >= 1000.0: return comma(roundi(mi))
	return "%.1f" % mi

# A speed in m/s as "12 mph" (one decimal under 10 mph when `fine`).
static func mph(mps: float, fine := false) -> String:
	var v := mps * MPH_PER_MPS
	return ("%.1f mph" % v) if fine else ("%d mph" % roundi(v))

# 1234567 -> "1,234,567".
static func comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

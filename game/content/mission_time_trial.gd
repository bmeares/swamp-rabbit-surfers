extends RefCounted
# Optional medals never gate story rewards. Failed attempts never touch money.
static func result(spec: Dictionary, elapsed: float, previous: Dictionary = {}) -> Dictionary:
	var passed := elapsed <= float(spec.get("time_limit", 240.0))
	var medal := "Finished" if passed else "Try again"
	if passed:
		medal = "Gold" if elapsed <= float(spec.get("gold_seconds", 75.0)) else "Silver" if elapsed <= float(spec.get("silver_seconds", 120.0)) else "Bronze"
	var best := float(previous.get("best_seconds", INF))
	var best_medal: String = previous.get("best_medal", previous.get("medal", "Bronze"))
	if passed and elapsed <= best: best_medal = medal
	if passed: best = minf(best, elapsed)
	return {"best_medal": best_medal, "passed": passed, "seconds": snappedf(elapsed, 0.1), "medal": medal, "best_seconds": best if is_finite(best) else 0.0, "attempts": int(previous.get("attempts", 0)) + 1}

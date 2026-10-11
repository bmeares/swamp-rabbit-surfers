extends RefCounted
# No autoload/global class: shared by exploration systems and safe in isolated checks.
static func competition_active(host: Node) -> bool:
	if host == null or not is_instance_valid(host): return false
	var party := host.get_node_or_null("Party")
	return party != null and party.has_method("engaged") and party.engaged()

extends RefCounted
# No autoload/global class: shared by exploration systems and safe in isolated checks.
# Autoload input can still run on the frame the city is freed. Accept the
# expired reference here so the VM can enter the validity check.
static func competition_active(host: Variant) -> bool:
	if not is_instance_valid(host) or not host is Node: return false
	var party: Node = host.get_node_or_null("Party")
	return party != null and party.has_method("engaged") and party.engaged()

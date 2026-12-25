extends RefCounted
# No autoload/global class: shared by exploration systems and safe in isolated checks.
# True once the title has begun to leave for Party Mode (main.gd begin_party): the city still stands for the length of
# the fade, but nothing in it may take a button any more.
# Autoload input can still run on the frame the city is freed. Accept the
# expired reference here so the VM can enter the validity check.
static func competition_active(host: Variant) -> bool:
	return is_instance_valid(host) and host is Node and host.get("leaving") == true

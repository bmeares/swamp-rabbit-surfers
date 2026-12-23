extends RefCounted
# Whoever holds her still (a dog, a door, a fishing rod, the print table) may let go of her behind a photo or on a trip. Both
# put back what they found, but a hold that is gone by then stays gone: otherwise she can never walk again. And a hold
# that is still there stays, so that a photo does not slide her off her bench.

func run(s) -> void:
	var host: Node = s.host
	var p: Node3D = host.me()
	var photo: Node = s.root.get_node("Interact").explore.photo
	var word := {false: "she can walk again when nobody holds her any more", true: "she still sits where she sat"}
	for held: bool in [false, true]:
		p.parked = true
		var open: bool = photo.enter()
		p.parked = held
		photo.exit(true)
		s.check(open and p.parked == held, "after a photo " + word[held])
	for held: bool in [false, true]:
		p.parked = true
		host.teleport(p.global_position, true)
		await s.frames(4)
		var away: bool = host.travel_pending
		p.parked = held
		var there: bool = await s.until(func(): return not host.travel_pending, 15.0)
		s.check(away and there and p.parked == held, "after a trip " + word[held])
	p.parked = false

extends RefCounted
# She gets off for a moment, for a dog (crowd/dogs.gd) or at a front door (content/doorstep.gd). Her wheels stay where she has
# stopped, standing by themselves, and she takes them again as they were. Both bodies come from the swimmer's wardrobe
# (interact/spare_body.gd), so nothing is built while she plays.
const SPARE := preload("res://interact/spare_body.gd")
const BESIDE := 1.8          # m
var _who: Node3D
var _ride := ""
var _spares := {}
var _borrowed := false
var _stand: Node3D

func off(p: Node3D):
	_who = p
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	if p.mode == "walk": return
	_ride = p.mode
	var ix := p.get_node_or_null("/root/Interact")
	var swimmer: RefCounted = null if ix == null else ix.swim.mine if ix.swim.mine.p == p else ix.swim._friends.get(p)
	_borrowed = swimmer != null
	if _borrowed: _spares = swimmer._spares
	SPARE.change(p, "walk", _spares)
	if not _spares.has(_ride): return
	_stand = Node3D.new()
	p.get_tree().current_scene.get_node("World").add_child(_stand)
	_stand.global_transform = p.global_transform
	SPARE.alone(_spares[_ride], true)
	_stand.add_child(_spares[_ride].visual)
	_stand.reset_physics_interpolation()

# Where her wheels stand; null: she came on foot.
func wheels():
	return _stand.global_position if is_instance_valid(_stand) else null

func on():
	if is_instance_valid(_stand):
		if is_instance_valid(_who) and _who.global_position.distance_to(_stand.global_position) < BESIDE:      # she steps over to her wheels, not they to her
			_who.global_position = _stand.global_position
			_who._face(_stand.global_rotation.y)
		if _spares.has(_ride) and is_instance_valid(_spares[_ride].visual) and _spares[_ride].visual.get_parent() == _stand: _stand.remove_child(_spares[_ride].visual)
		_stand.queue_free()
	if _ride != "" and is_instance_valid(_who) and _who.mode == "walk": SPARE.change(_who, _ride, _spares)
	if not _borrowed:
		for mode: String in _spares.keys(): SPARE.drop(_spares, mode)
	_ride = ""

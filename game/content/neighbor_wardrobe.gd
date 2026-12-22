extends Resource
## One rig per set of bind positions. Both distances share clips, skin and
## part order. Parts are stored on the CPU for a single upload per new look.
@export var bare: PackedScene
@export var binding: Skin
@export var mount: NodePath
@export var primary: Dictionary
@export var distant: Dictionary
@export var bike_mount: NodePath
@export var bikes: Array[ArrayMesh]

func template(far: bool) -> Dictionary:
	var parts := distant if far else primary
	var rig := {"mesh":null, "skin":binding, "skeleton":NodePath(".."), "transform":Transform3D.IDENTITY}
	var t := {"bare":bare, "mi":{}, "parent":{}, "arr":parts, "order":parts.keys()}
	for key in parts:
		t.mi[key] = rig
		t.parent[key] = mount
	if not bikes.is_empty():
		t.order.append("prop_bike")
		t.mi.prop_bike = {"mesh":bikes[int(far)], "skin":null, "skeleton":NodePath(),
			"transform":Transform3D.IDENTITY, "cast_shadow":GeometryInstance3D.SHADOW_CASTING_SETTING_ON}
		t.parent.prop_bike = bike_mount
	return t

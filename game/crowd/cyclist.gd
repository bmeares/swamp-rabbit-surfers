extends SkeletonModifier3D
## Near riders use the player's touring frame, palette and control geometry.
## The trail simulation remains responsible for travel, pacing and passing.
## The modifier only runs on the close skeleton while it can be seen.
const KIT := preload("res://content/char_kit.gd")
const FIT := preload("res://player/ride_contact.gd")
const TOUR := preload("res://player/touring.gd")
const BIKE := preload("res://player/art/touring.res")
const BATTERY := preload("res://player/art/battery.res")
const FLOWERS := preload("res://player/art/daisies.res")
const PRODUCE := preload("res://player/art/peaches.res")
const REACH := 26.
# Jacket, enamel, helmet. The pale piping belongs to the mesh itself.
const CLUB := [
	["b74a35","186958","f5bd54"], ["337b69","f4b04b","2b5561"],
	["dc8633","814437","f4ddbb"], ["4c5b95","c54932","e69448"],
	["b9556f","397b79","e8ae50"], ["568644","bf5c42","2b5147"],
	["226982","eca479","873133"], ["764874","96beae","edca8d"],
	["d2693f","365972","235358"], ["48634d","a84a3d","de784b"],
]
var _cycle: Skeleton3D
var _grip := -1
var _crank := -1
var _hands: Array[Vector3]
var _feet: Array[Vector3]
var _indices := {}
var _rests := {}

func fit(rider: Node3D, bike: Node3D, rig: Skeleton3D, ebike: bool, style: int) -> bool:
	var frame := bike.find_child("ebike" if ebike else "bike",true,false) as MeshInstance3D
	if not frame or not frame.skin: return false
	var colors: Array = CLUB[style%CLUB.size()]
	if not fit_controls(rider,rig,colors): return false
	frame.mesh = BIKE
	frame.material_override = KIT.material()
	frame.set_instance_shader_parameter("accent_replace",1.)
	frame.set_instance_shader_parameter("accent_tint",Color(colors[1]))
	if ebike: TOUR.attach(frame,BATTERY,"Battery")
	# Leave the signature satchel and scarf to the player.
	if style%3!=0:
		TOUR.attach(frame,PRODUCE if style%3==1 else FLOWERS,"Shopping")
		var basket := frame.get_parent().get_node("Shopping") as MeshInstance3D
		basket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true

# From 40 m on the _lod1 bike wears the same enamel, with a basket where fit() hangs one.
static func distant(bike: Node3D, style: int):
	TOUR.distant(bike,Color(CLUB[style%CLUB.size()][1]),style%3!=0)

# Trishaws and taxis share the same crank and grip geometry. Keep their
# own frame and colors, with the same reach correction on the near LOD.
func fit_controls(rider: Node3D, rig: Skeleton3D, colors: Array=[]) -> bool:
	var close: Skeleton3D
	for body: MeshInstance3D in rider.find_children("kit_body","MeshInstance3D",true,false):
		if body.visibility_range_begin==0.: close = body.get_node_or_null(body.skeleton) as Skeleton3D
		if colors:
			body.set_instance_shader_parameter("outfit_replace",1.)
			body.set_instance_shader_parameter("outfit_tint",Color(colors[0]))
			body.set_instance_shader_parameter("accent_replace",1.)
			body.set_instance_shader_parameter("accent_tint",Color(colors[2]))
	if not close: return false
	_grip = rig.find_bone("handlebar")
	_crank = rig.find_bone("crank")
	if _grip<0 or _crank<0: return false
	_cycle = rig
	for i in close.get_bone_count():
		var key := close.get_bone_name(i)
		_indices[key] = i
		_rests[key] = close.get_bone_global_rest(i)
	for sign in [1.,-1.]:
		var bar := rig.get_bone_global_rest(_grip)
		var crank := rig.get_bone_global_rest(_crank)
		_hands.append(bar.basis.inverse()*Vector3(sign*.265,.14,-.04))
		_feet.append(crank.basis.inverse()*Vector3(.06+sign*.145,sign*.165,0.))
	name = "TouringFit"
	active = false
	close.add_child(self)
	rider.set_meta("touring_fit",self)
	return true

func _process_modification_with_delta(_dt: float):
	var bones := get_skeleton()
	if not bones or not is_instance_valid(_cycle): return
	var local := bones.global_transform.affine_inverse()*_cycle.global_transform
	var bars := local*_cycle.get_bone_global_pose(_grip)
	var crank := local*_cycle.get_bone_global_pose(_crank)
	var grip := local.basis*FIT.PALM_DIRECTION.normalized()
	for i in 2:
		var side := ".L" if i==0 else ".R"
		var hand := bars*_hands[i]-grip*FIT.PALM_LENGTH
		var pole := local.basis*Vector3(.30 if i==0 else -.30,0.,1.)
		FIT.chain(bones,_indices,_rests,["upper_arm"+side,"forearm"+side,"hand"+side],hand,pole,grip)
		var ankle := crank*_feet[i]-local.basis*(FIT.SOLE-Vector3.UP*.01)
		FIT.chain(bones,_indices,_rests,["thigh"+side,"shin"+side,"foot"+side],ankle,
			local.basis*Vector3.FORWARD,Vector3.ZERO,local.basis)

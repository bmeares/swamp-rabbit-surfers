extends Node3D
# The actual jetpack's shared fire mesh and animated shader. One draw per
# boosting rider, no duplicate materials, lights, particles or Story mode swap.
const JET=preload("res://player/jet_flame.gd")
const FEEL=preload("res://player/feel_prefs.gd")
var flame: MeshInstance3D
var _age:=0.0
var _was_visible:=false

func _ready():
 JET._shared()
 flame=MeshInstance3D.new();flame.name="JetpackFire";flame.mesh=JET._mesh
 flame.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 flame.custom_aabb=AABB(Vector3(-.35,-1.6,-.15),Vector3(.7,1.7,.5))
 flame.visibility_range_end=180.0;add_child(flame)

func _process(dt: float):
 var on:=is_visible_in_tree()
 if on and not _was_visible:_age=0.0
 _was_visible=on
 if not on:return
 _age+=maxf(0,dt)
 var pulse:=0.0 if FEEL.reduce_motion() else maxf(0,1-_age/.3)*.25
 flame.scale=Vector3(1.0,1.0+pulse,1.0)

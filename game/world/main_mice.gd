extends RefCounted
## One family shared between the permanent street scene, the journal and
## the guided ride. There is no second set of non-interactive decoys.
# VisitGreenvilleSC's Mice on Main hunt names the nine and bounds them from
# Hyatt Regency to Westin Poinsett: https://www.visitgreenvillesc.com/mice-on-main/
const MOUSE_NAMES := ["Father Marvin", "Mother Maggie", "Marvin Jr.", "Marcley", "Millie", "Mitch", "Melissa", "Aunt Mifflin", "Uncle Miles"]
# Approximate hiding places on walkable pavement beside the matching blocks.
# Save keys are positional, so preserve the north-to-south family order.
const MOUSE_XZ := [
	Vector2(300.53,-835.68), Vector2(271.73,-811.98), Vector2(246.36,-690.35),
	Vector2(165.43,-719.08), Vector2(195.24,-613.26), Vector2(189.35,-542.23),
	Vector2(162.37,-470.14), Vector2(124.91,-423.41), Vector2(132.06,-389.23)
]

const YAW:=[-1.31,1.09,-1.02,.77,1.48,-1.62,-.67,1.04,-1.13]
const MODEL:="res://assets/v2/props/mice_on_main.glb"
# Preserve the readable size of the old hunt pieces on the handheld.
const HUNT_SCALE:=4.5
const MOUSE_POSE := [1,2,0,2,0,2,0,2,0]
const MOUSE_MODELS := [
	preload("res://world/market/mouse_0.res"),
	preload("res://world/market/mouse_1.res"),
	preload("res://world/market/mouse_2.res"),
]

static func point(city: Node,q:Vector2,figure:MeshInstance3D)->Vector3:
	var y:float=city.ground_y(q)
	if city.in_one_plaza(q):
		y=maxf(y,city.surface_y(q)+city.Y.main_walk+city.PLAZA_LIFT)
	return Vector3(q.x,y-figure.mesh.get_aabb().position.y*figure.scale.y,q.y)

static func install(city: Node):
	var family:=Node3D.new()
	family.name="MiceOnMain"
	city.add_child(family)
	var figures:Node=load(MODEL).instantiate() if ResourceLoader.exists(MODEL) else null
	for i in MOUSE_XZ.size():
		var q:Vector2=MOUSE_XZ[i]
		var n:=MeshInstance3D.new()
		n.name="Mouse_%d"%(i+1)
		n.set_meta("mouse_name",MOUSE_NAMES[i])
		var source:=figures.find_child("mouse_%d"%(i+1),true,false) as MeshInstance3D if figures else null
		if source:
			n.mesh=source.mesh
			n.rotation.y=PI+YAW[i]
			n.scale=Vector3.ONE*HUNT_SCALE
		else:
			n.mesh=MOUSE_MODELS[MOUSE_POSE[i]]
			n.rotation.y=YAW[i]
		n.position=point(city,q,n)
		n.visibility_range_end=58.
		n.visibility_range_end_margin=4.
		family.add_child(n)
		city.mice.append([n,q])
	if figures: figures.free()
	city.stats.mice=city.mice.size()

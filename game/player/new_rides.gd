extends RefCounted
# b53: compact freestyle geometry and a four-wheel carving deck. No imported rig
# assumptions: poses solve limb lengths from each wardrobe build's own skeleton.
const MOTION = preload("res://player/locomotion.gd")

static func mesh(parent: Node3D, shape: Mesh, at: Vector3, color: Color, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = shape
	node.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = .68
	node.material_override = material
	parent.add_child(node, true)
	return node

static func box(parent: Node3D, size: Vector3, at: Vector3, color: Color, label: String):
	var shape := BoxMesh.new()
	shape.size = size
	return mesh(parent, shape, at, color, label)

static func tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color, label: String):
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = a.distance_to(b)
	shape.radial_segments = 12
	var node := mesh(parent, shape, (a+b)*.5, color, label)
	node.quaternion = Quaternion(Vector3.UP, (b-a).normalized())
	return node

static func build(parent: Node3D, id: String, deck_color: Color = Color("c47d43")):
	var root := Node3D.new()
	root.name = "NewRide"
	parent.add_child(root)
	var black := Color("252a31")
	var silver := Color("b9c2c9")
	if id == "longboard":
		box(root, Vector3(.34,.045,1.05), Vector3(0,.14,0), deck_color, "Deck")
		box(root, Vector3(.30,.007,.95), Vector3(0,.167,0), black, "GripTape")
		for z in [-.43,.43]:
			var end = box(root,Vector3(.30,.035,.20),Vector3(0,.15,z),deck_color,"Kicktail")
			end.rotation.x = -.12 * signf(z)
			box(root,Vector3(.40,.025,.025),Vector3(0,.093,z),silver,"Truck")
			for x in [-.19,.19]:
				var wheel: MeshInstance3D = tube(root,Vector3(x-.035,.065,z),Vector3(x+.035,.065,z),.065,Color("63b8aa"),"RideWheel")
				wheel.set_meta("radius",.065)
	else:
		var paint := Color("dc6848")
		var rear := Vector3(0,.28,.60)
		var front := Vector3(0,.28,-.65)
		var crank := Vector3(0,.34,.06)
		var seat := Vector3(0,.69,.20)
		var head := Vector3(0,.80,-.48)
		for pair in [[rear,crank],[crank,seat],[seat,rear],[seat,head],[head,crank],[head,front]]:
			tube(root,pair[0],pair[1],.035,paint,"FrameTube")
		tube(root,seat,Vector3(0,.76,.20),.027,silver,"Seatpost")
		box(root,Vector3(.20,.07,.27),Vector3(0,.79,.20),black,"Saddle")
		for x in [-.27,.27]:
			tube(root,head,Vector3(x,.99,-.48),.024,silver,"Handlebar")
			tube(root,Vector3(x,.99,-.48),Vector3(x,1.03,-.59),.030,black,"Grip")
		tube(root,Vector3(-.27,.97,-.48),Vector3(.27,.97,-.48),.017,silver,"BarBrace")
		tube(root,Vector3(0,.97,-.48),Vector3(0,.98,-.62),.018,black,"LampMount")
		for at in [front,rear]:
			var wheel := Node3D.new()
			wheel.name = "RideWheel"
			wheel.position = at
			wheel.set_meta("radius",.28)
			root.add_child(wheel, true)
			var tire := TorusMesh.new()
			tire.inner_radius = .23
			tire.outer_radius = .28
			tire.rings = 24
			tire.ring_segments = 8
			mesh(wheel,tire,Vector3.ZERO,black,"Tire").rotation.z = PI/2
			for i in 12:
				var a := i*TAU/12
				tube(wheel,Vector3.ZERO,Vector3(0,sin(a),cos(a))*.245,.004,silver,"Spoke")
			tube(root,at-Vector3(.20,0,0),at+Vector3(.20,0,0),.033,black,"AxlePegs")
		var pedals := Node3D.new()
		pedals.name = "RideCrank"
		pedals.position = crank
		root.add_child(pedals)
		for side in [-1,1]:
			tube(pedals,Vector3(side*.10,0,0),Vector3(side*.10,0,side*.13),.016,silver,"CrankArm")
			box(pedals,Vector3(.14,.04,.10),Vector3(side*.17,0,side*.13),black,"Pedal")

static func animate(visual: Node3D, speed: float, dt: float, phase: float):
	for wheel in visual.find_children("RideWheel*","Node3D",true,false):
		# Axles point across the trail. Spin the wheel, not its axle position.
		if wheel is MeshInstance3D: wheel.rotate_object_local(Vector3.UP,-speed*dt/float(wheel.get_meta("radius")))
		else: wheel.rotate_x(-speed*dt/float(wheel.get_meta("radius")))
	var crank := visual.find_child("RideCrank",true,false)
	if crank: crank.rotation.x = -phase*TAU

static func install(animator: AnimationPlayer, sk: Skeleton3D, id: String):
	if animator == null or sk == null: return
	var library := AnimationLibrary.new()
	var path := String(animator.get_node(animator.root_node).get_path_to(sk))
	for clip in ["coast","drive"]: library.add_animation(clip,bake(sk,path,id,clip=="drive"))
	if animator.has_animation_library("ride"): animator.remove_animation_library("ride")
	animator.add_animation_library("ride",library)

# Lift out first, put the sole on the pavement, push back, then lift in. The
# kick foot stays beyond the deck edge throughout the entire low part of the arc.
static func board_kick(t: float) -> Vector3:
	var times := [0.0,.12,.22,.50,.68,.86,1.0]
	var points := [Vector3(0,.23,.23),Vector3(-.36,.28,.08),Vector3(-.36,.07,.08),Vector3(-.36,.07,.50),Vector3(-.36,.29,.48),Vector3(-.36,.30,.23),Vector3(0,.23,.23)]
	for i in times.size()-1:
		if t <= times[i+1]: return points[i].lerp(points[i+1],smoothstep(times[i],times[i+1],t))
	return points[0]

static func bake(sk: Skeleton3D, path: String, id: String, drive: bool) -> Animation:
	var anim := Animation.new()
	anim.length = 1.2 if id=="longboard" else 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	var rest := {}
	var tracks := {}
	var endpoints := {"hips":"spine","spine":"neck","neck":"head"}
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		rest[n] = sk.get_bone_global_rest(i)
		tracks[n] = [anim.add_track(Animation.TYPE_ROTATION_3D),anim.add_track(Animation.TYPE_POSITION_3D)]
		for track in tracks[n]: anim.track_set_path(track,NodePath(path+":"+n))
	for side in ["L","R"]:
		for pair in [["upper_arm","forearm"],["forearm","hand"],["thigh","shin"],["shin","foot"],["foot","toe"]]: endpoints[pair[0]+"."+side]=pair[1]+"."+side
	var scale: float = rest.hips.origin.y/.98
	for frame in 33:
		var t := frame/32.0
		var board := id=="longboard"
		var turn := Basis(Vector3.UP,PI/2 if board else 0.0)
		var weight := sin(t*PI) if board and drive else 0.0
		var hip_y := (.86-.12*weight) if board and drive else (.89 if board else .79)
		var hips: Vector3 = Vector3(-.08*weight,hip_y,.08+.06*weight if board else .18)*scale
		var torso := turn*Basis(Vector3.RIGHT,-.12 if board else -.55)
		var spine: Vector3 = hips+torso*(rest.spine.origin-rest.hips.origin)
		var neck: Vector3 = spine+torso*(rest.neck.origin-rest.spine.origin)
		var head: Vector3 = neck+torso*(rest.head.origin-rest.neck.origin)
		var positions := {"hips":hips,"spine":spine,"neck":neck,"head":head}
		var ends := {"head":head+Vector3.UP*.23*scale}
		for side in ["L","R"]:
			var sign := 1.0 if side=="L" else -1.0
			var hip: Vector3 = hips+turn*(rest["thigh."+side].origin-rest.hips.origin)
			var phase: float = t*TAU+(0 if side=="L" else PI) if drive else (0 if side=="L" else PI)
			var ankle := Vector3(sign*.17,.47+.13*sin(phase),.06+.13*cos(phase))*scale
			if board:
				ankle = Vector3(0,.23,-sign*.23)*scale
				if drive and side=="R": ankle = board_kick(t)*scale
			var thigh: float = rest["thigh."+side].origin.distance_to(rest["shin."+side].origin)
			var shin: float = rest["shin."+side].origin.distance_to(rest["foot."+side].origin)
			if hip.distance_to(ankle) > thigh+shin-.001: ankle = hip+(ankle-hip).normalized()*(thigh+shin-.001)
			positions["thigh."+side]=hip
			positions["shin."+side]=MOTION.joint(hip,ankle,thigh,shin,turn*Vector3.FORWARD)
			positions["foot."+side]=ankle
			positions["toe."+side]=ankle+turn*(rest["toe."+side].origin-rest["foot."+side].origin)
			ends["toe."+side]=positions["toe."+side]+turn*Vector3(0,-.01,-.09)*scale
			var shoulder: Vector3 = neck+torso*(rest["upper_arm."+side].origin-rest.neck.origin)
			var wrist := Vector3(sign*.27,1.03,-.59)*scale if not board else shoulder+turn*Vector3(sign*.15,-.40,-.04)*scale
			var upper: float = rest["upper_arm."+side].origin.distance_to(rest["forearm."+side].origin)
			var lower: float = rest["forearm."+side].origin.distance_to(rest["hand."+side].origin)
			if shoulder.distance_to(wrist) > upper+lower-.001: wrist = shoulder+(wrist-shoulder).normalized()*(upper+lower-.001)
			positions["upper_arm."+side]=shoulder
			positions["forearm."+side]=MOTION.joint(shoulder,wrist,upper,lower,Vector3.BACK)
			positions["hand."+side]=wrist
			ends["hand."+side]=wrist+(wrist-positions["forearm."+side]).normalized()*.09*scale
		MOTION._key(anim,sk,rest,tracks,endpoints,positions,ends,t*anim.length)
	return anim

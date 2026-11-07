extends SceneTree
# Focused real-physics proof: original native Terrain3D and the production
# bridge builder, with every ordinary grading pass. No replacement floor.
const BRIDGES=preload("res://world/unity_trail_bridges.gd")
var world: Node3D
var rider: CharacterBody3D
var failures:=0
var checks:=0
var results: Array=[]
var ride_speed:=10.0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
	checks+=1;failures+=int(not ok);print("TRAIL85_MOTION ","PASS " if ok else "FAIL ",label)
func floor_hit(at: Vector2) -> Dictionary:
	var height: float=world.ground_y(at,true)
	var q:=PhysicsRayQueryParameters3D.create(Vector3(at.x,height+.7,at.y),Vector3(at.x,height-2,at.y),1,[rider.get_rid()])
	q.hit_back_faces=true
	return world.get_world_3d().direct_space_state.intersect_ray(q)
func survey(path: Array) -> Dictionary:
	var blocked: Array=[];var unsupported: Array=[];var mismatch: Array=[];var floor_contacts: Array=[]
	var points: Array=load("res://party/greenville_routes.gd").sampled(path,.35)
	var shape:=CapsuleShape3D.new();shape.radius=.38;shape.height=1.8
	for i in points.size():
		var p: Vector2=points[i]
		if i%20==0:
			rider.position=Vector3(p.x,world.ground_y(p,true)+.1,p.y)
			world.terrain.stream(p)
			for frame in 4: await physics_frame
		var direction: Vector2=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		for lane: float in [-.75,0.0,.75]:
			var at: Vector2=p+direction.orthogonal()*lane
			var hit:=floor_hit(at)
			if hit.is_empty(): unsupported.append(at);continue
			var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.collision_mask=1;q.exclude=[rider.get_rid()]
			q.transform=Transform3D(Basis.IDENTITY,hit.position+Vector3.UP*.94)
			var hits:=world.get_world_3d().direct_space_state.intersect_shape(q,8)
			if not hits.is_empty():
				var rest: Dictionary=world.get_world_3d().direct_space_state.get_rest_info(q)
				var contact: Dictionary={"at":at,"hits":hits.map(func(h):return str(h.collider.get_path())),"rest":rest}
				# A capsule tangent to a rising deck can touch its walkable floor.
				# Keep those explicit; a side, rail or steep edge still fails.
				if hits.all(func(h):return str(h.collider.name)=="SupportedTrailDeck") and rest.get("normal",Vector3.ZERO).y>.9: floor_contacts.append(contact)
				else: blocked.append(contact)
			var expected: float=BRIDGES.floor_y(world._unity_trail_bridges,at)
			if not is_nan(expected) and absf(float(hit.position.y)-expected)>.12: mismatch.append([at,hit.position.y,expected])
	return {"samples":points.size()*3,"blocked":blocked,"unsupported":unsupported,"mismatch":mismatch,"floor_contacts":floor_contacts}
func ride(path: Array,label: String) -> Dictionary:
	var start: Vector2=path[0]
	rider.position=Vector3(start.x,world.ground_y(start,true)+.15,start.y);rider.velocity=Vector3.ZERO
	world.terrain.stream(start)
	for frame in 5: await physics_frame
	var hit:=floor_hit(start)
	if not hit.is_empty(): rider.position.y=hit.position.y+.04
	var target:=1;var stuck:=0;var max_gap:=0.0;var frames:=0
	var dt:=1.0/Engine.physics_ticks_per_second
	for frame in 7200:
		frames=frame
		var at:=Vector2(rider.position.x,rider.position.z)
		var aim: Vector2=path[target]
		if at.distance_to(aim)<.6:
			target+=1
			if target>=path.size(): break
			aim=path[target]
		var direction: Vector2=(aim-at).normalized()
		var previous: Vector3=rider.position
		rider.velocity=Vector3(direction.x*ride_speed,rider.velocity.y-24*dt,direction.y*ride_speed)
		rider._move_with_curb_step(dt,rider.is_on_floor())
		if Vector2(rider.position.x-previous.x,rider.position.z-previous.z).length()<.005: stuck+=1
		else: stuck=0
		max_gap=maxf(max_gap,absf(rider.position.y-world.ground_y(Vector2(rider.position.x,rider.position.z),true)))
		if stuck>120 or not rider.position.is_finite() or rider.position.y<world.ground_y(at,true)-3: break
		if frame%15==0: await physics_frame
	var result: Dictionary={"label":label,"finished":target>=path.size(),"reached":target,"count":path.size(),"frames":frames,"max_floor_gap":max_gap,"at":rider.position,"stuck":stuck}
	check(result.finished and max_gap<.6,label+" actual bike capsule rides without clipping, teleport or rescue")
	results.append(result);return result
func run():
	for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
	world=load("res://world/world_builder.gd").new();world.name="World";world.async_boot=true
	world.world_json=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"));load("res://world/deck_clean.gd").clean(world.world_json)
	world.tier=world.TIERS.Ultra;world.density=1.0;world.fx_quality="Ultra"
	world.terrain=load("res://world/terrain.gd").new(true);world.terrain.radius=world.tier.terrain;world.terrain.focus0=Vector2(-1390,-1000)
	world._path_grade_apply();world._xing_grade();world._falls_srt_south_grade();world._lm_pad_grade();world._paperclip_prepare();world._srt_level_across()
	root.add_child(world);world.add_child(world.terrain)
	for landmark: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		world.landmarks_xz[landmark.id]=Vector2(landmark.x,landmark.z)
	world._find_bridges(world.world_json)
	for record: Dictionary in world._unity_trail_bridges: world.add_child(BRIDGES.build(record,"RealTrailBridge"))
	world.set_process(false);world.set_physics_process(false)
	rider=load("res://../tools/b85_bridge_rider.gd").new();rider.mode="bike";root.add_child(rider);rider.add_to_group("collide_focus")
	check(world._unity_trail_bridges.size()==2,"both real Reedy crossings remain at their authored trail banks")
	var corners_only: bool="--corners-only" in OS.get_cmdline_user_args()
	if corners_only: ride_speed=14.0
	var paths: Array=[]
	for record: Dictionary in world._unity_trail_bridges:
		paths.append([record.a,record.b])
		for ramp: Array in record.ramps: paths.append(ramp.map(func(p):return Vector2(p.x,p.z)))
	var samples:=0;var bad: Array=[];var floor_contacts: Array=[]
	for path: Array in ([] if corners_only else paths):
		var surveyed: Dictionary=await survey(path);samples+=surveyed.samples
		floor_contacts.append_array(surveyed.floor_contacts)
		if not surveyed.blocked.is_empty() or not surveyed.unsupported.is_empty() or not surveyed.mismatch.is_empty(): bad.append(surveyed)
	if not corners_only: check(bad.is_empty(),"every deck and connected bank ramp has supported clear three-lane capsules and matching ground heights: "+str(samples)+" samples")
	var courses: Array=[
		[Vector2(-1386.3,-1020.8),Vector2(-1379.3,-1014),Vector2(-1396.3,-999.2),Vector2(-1397.3,-996.9),Vector2(-1397.1,-994.3),Vector2(-1374.3,-968.6)],
		[Vector2(-879,-478.9),Vector2(-866.5,-477.8),Vector2(-852.7,-476.4),Vector2(-843.8,-475),Vector2(-830.7,-469.2),Vector2(-806,-454.4)],
		[Vector2(-852.7,-476.4),Vector2(-843.8,-475),Vector2(-830.3,-499.3),Vector2(-838.5,-504),Vector2(-845.2,-510.6)]]
	if corners_only:
		courses=[]
		for corner: Array in [[Vector2(-1396.8982,-999.6525),Vector2(-.7542233,.656618),Vector2(-.398726,.91707)],[Vector2(-829.5578,-499.1918),Vector2(.485643,-.874157),Vector2(-.8676,-.4973)]]:
			var lateral: Vector2=(corner[1]+corner[2]).normalized().orthogonal()
			for lane: float in [-.35,0.0,.35]:
				var at: Vector2=corner[0]+lateral*lane
				courses.append([at-corner[1]*4.0,at,at+corner[2]*4.0])
	for index in courses.size():
		var path: Array=courses[index]
		await ride(path,"crossing/junction %d forward"%index)
		path=path.duplicate();path.reverse();await ride(path,"crossing/junction %d reverse"%index)
	var route: Array=load("res://party/greenville_routes.gd").TRAIL
	var forward: Vector2=(route[1]-route[0]).normalized();var side:=forward.orthogonal()
	for seat in (0 if corners_only else 6):
		var start: Vector2=route[0]-forward*(4+floorf(seat/2.0)*2.4)+side*((seat%2-.5)*1.5)
		await ride([start,route[0],route[1],route[2],route[3],route[4]],"seat%d launch across real bridge and bank"%(seat+1))
	print("TRAIL85_MOTION_REPORT ",JSON.stringify({"checks":checks,"failures":failures,"survey_samples":samples,"bad":bad,"walkable_floor_contacts":floor_contacts,"rides":results},"\t"))
	var output:="user://trail-motion.json"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"survey_samples":samples,"bad":bad,"walkable_floor_contacts":floor_contacts,"rides":results},"\t"))
	rider.free();world.free();await process_frame;quit(failures)

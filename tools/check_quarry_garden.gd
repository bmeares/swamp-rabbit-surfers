extends SceneTree
## Whole-city check. Run with tools/run_check.sh check_quarry_garden.
## The test uses the installed physics and height queries, including the
## gaps between chords, as well as the original streets bordering the park.
const Q = preload("res://world/quarry_garden.gd")
var host: Node
var world: Node
var garden: Node3D
var space: PhysicsDirectSpaceState3D
var body := PhysicsShapeQueryParameters3D.new()
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok:bool, message:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<35: print("QUARRY FAIL ",message)

func wait_frames(n:int):
	for i in n: await physics_frame

func passage(p:Vector3):
	body.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*1.025)
	var obstacle:=""
	for hit in space.intersect_shape(body):
		if hit.collider is StaticBody3D:
			obstacle=str(hit.collider.get_path())
			break
	check(obstacle.is_empty(),"blocked at %s by %s"%[p,obstacle])

func floor_hit(p:Vector3):
	var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.24,p-Vector3.UP*.24)
	var hit:=space.intersect_ray(ray)
	check(not hit.is_empty() and absf(hit.position.y-p.y)<.045,"surface at %s, hit %s"%[p,hit.get("position","none")])

func crossings():
	for row in Q.BRIDGES:
		var a:Vector2=row[0]
		var b:Vector2=row[1]
		var n:=a.direction_to(b).orthogonal()
		for j in range(1,Q.N*4):
			var t:=float(j)/(Q.N*4)
			var y:=Q.bridge_y(row,t)
			for d:float in [-.62,0.,.62]:
				var q:=a.lerp(b,t)+n*d
				var p:=Vector3(q.x,y,q.y)
				check(absf(world.ground_y(q)-y)<.009,"deck grade at %s, got %.3f"%[p,world.ground_y(q)])
				floor_hit(p)
				passage(p)
		for p:Vector2 in [a,b]:
			check(absf(world.terrain.height(p.x,p.y)+Q.WALK-row[2])<.06,"flush landing at %s"%p)
		for side:float in [-1.,1.]:
			var p:=a.lerp(b,.5)
			var edge:=p+n*side*2.25
			check(is_nan(world._falls_bench_y(edge)),"deck stays within parapets at %s"%edge)
			var y:=Q.bridge_y(row,.5)+.66
			var ray:=PhysicsRayQueryParameters3D.create(Vector3(p.x,y,p.y),Vector3(edge.x,y,edge.y))
			var hit:=space.intersect_ray(ray)
			check(hit.get("collider")==garden.get_node("Stonework"),"parapet at %s"%edge)

func walks():
	for lane in Q.TRAILS:
		var pts:Array=lane[1]
		for i in range(1,pts.size()):
			var a:=Q.xz(pts[i-1])
			var b:=Q.xz(pts[i])
			var steps:=ceili(a.distance_to(b)*2.5)
			var n:=a.direction_to(b).orthogonal()
			for j in steps:
				var q:=a.lerp(b,(j+.5)/steps)
				var y:float=world.ground_y(q)
				check(Q.lift(q)>0.,"missing trail at %s"%q)
				var p:=Vector3(q.x,y,q.y)
				var floor_y:float=world.surface_y(q)
				check(absf(y-floor_y-Q.WALK)<.016,"wheel lift at %s"%p)
				floor_hit(Vector3(q.x,floor_y,q.y))
				passage(p)
				for side:float in [-.43,.43]:
					var v:=q+n*side
					passage(Vector3(v.x,world.ground_y(v),v.y))

# Traverse the real collision shape from each landing in both directions,
# including the first and last wheel contact with the graded approaches.
func ride():
	var actor:CharacterBody3D=host.me()
	actor.set_physics_process(false)
	actor.mode="bike"
	var dt:=actor.get_physics_process_delta_time()
	for row in Q.BRIDGES:
		for reverse in [false,true]:
			var start:Vector2=row[1] if reverse else row[0]
			var finish:Vector2=row[0] if reverse else row[1]
			var heading:=start.direction_to(finish)
			var from:=start-heading*1.27
			var to:=finish+heading*1.27
			var speed:=5.
			actor.global_position=host.ground(from)+Vector3.UP*.025
			actor.velocity=Vector3.ZERO
			var peak_error:=.0
			for i in ceili((from.distance_to(to)+1.5)/(speed*dt)):
				var q:=Q.xz(actor.global_position)
				if (to-q).dot(heading)<=0.: break
				var grounded:=actor.is_on_floor()
				actor.velocity=Vector3(heading.x*speed,minf(.0,actor.velocity.y)-9.8*dt,heading.y*speed)
				actor._move_with_curb_step(dt,grounded)
				var p:=actor.global_position
				peak_error=maxf(peak_error,absf(p.y-world.surface_y(Q.xz(p))))
			check(Q.xz(actor.global_position).distance_to(to)<.35 and peak_error<.17,
				"ride from %s to %s stopped at %s, height error %.3f"%[from,to,actor.global_position,peak_error])

func streets():
	# Use the city's terrain sampler on a sentinel raster to catch even
	# indirect changes through the diagonal triangles between grade knots.
	var probe=load("res://world/terrain.gd").new(true)
	probe.origin=Q.BOUNDS.position-Vector2(4.,4.)
	probe.img=Image.create_empty(18,48,false,Image.FORMAT_RH)
	probe.img.fill(Color(10.,0.,0.))
	Q.grade(probe)
	var roads:=0
	for x in range(704,761):
		for z in range(208,386):
			var q:=Vector2(x,z)
			if not world.in_carriageway(q,.1): continue
			roads+=1
			check(probe.height(x,z)==10.,"road grade touched at %s"%q)
	check(roads>50,"checked bordering carriageways")
	probe.free()
	var shape:ConcavePolygonShape3D=garden.get_node("Stonework").get_child(0).shape
	for v:Vector3 in shape.get_faces():
		var p:=garden.to_global(v)
		if p.y>world.terrain.height(p.x,p.z)+.16:
			check(not world.in_carriageway(Q.xz(p),.25),"obstruction in the road at %s"%p)

func run():
	seed(1086)
	load("res://world/env.gd").save_quality("Basic")
	host=load("res://main.tscn").instantiate()
	host.SAVE="user://quarry-check.json"
	root.add_child(host)
	current_scene=host
	await wait_frames(4)
	host.save.free_play=true
	host.save.new_slot=true
	host.save.done=[]
	host.save.story_completed=[]
	host.save.quests={}
	host.save.time={"hour":10.5,"season":"spring","day":0}
	host.save.calendar_month=4
	host.save.position=[729.2,-16.9,266.1]
	await host.begin(false)
	world=host.get_node("World")
	var focus:=Vector2(734.,298.)
	world.terrain.stream(focus)
	world.stream_focus=focus
	world.stream([focus],-1.)
	world.update_colliders([host.ground(focus),host.ground(Q.PHOTO),host.ground(Q.LOWER_E)])
	await wait_frames(12)
	garden=world.find_child("RockQuarryGarden",true,false)
	check(garden!=null,"installed in Falls District")
	if garden:
		space=root.get_world_3d().direct_space_state
		var rider:=CapsuleShape3D.new()
		rider.radius=.35
		rider.height=1.8
		body.shape=rider
		crossings()
		walks()
		streets()
		ride()
		var seats:=0
		for s in host.content._meeting_places.seats:
			if s[2]!=Q.NAME: continue
			seats+=1
			check(world.trees_near(Q.xz(s[0]),1.2).is_empty(),"open seat at %s"%s[0])
		check(seats==6,"six seats at the cascade, lawn and arch")
		var retained:=0
		for i in world.trees_near(focus,90.):
			var q:Vector2=world.tree_spots[i]
			if not Q.BOUNDS.has_point(q): continue
			check(not Q.clear(q),"tree on a walk, seat or water at %s"%q)
			retained+=1
		print("QUARRY retained trees ",retained)
		check(retained>=10,"existing tree cover retained")
	print("QUARRY DONE %d checks failures=%d"%[checks,failures])
	host.queue_free()
	await wait_frames(5)
	quit(1 if failures else 0)

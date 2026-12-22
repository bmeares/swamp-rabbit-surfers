extends "res://../tools/bake_meeting_places.gd"
## Unity Park time trial. Two-sided trailhead and scalloped enamel route
## markers, one surface each. Local -Z points down the race course.
## godot --headless --path game -s ../tools/bake_trail_events.gd -- --write
func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for item in ["timekeeper","course_arrow"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		rng.seed = 48619
		call(item)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("UNITY ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>0 and tris<(3300 if item=="timekeeper" else 100)
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func timekeeper():
	var dial := U*1.884
	plank(U*1.458,Vector3(1.046,.62,.111),CEDAR)
	plank(U*1.458,Vector3(1.003,.579,.129),GOLD)
	plank(U*1.458,Vector3(.972,.548,.148),IVY)
	taper(dial-Z*.057,dial+Z*.057,.273,.273,32,CEDAR)
	for side in [-1.,1.]:
		var post_at: Vector3 = X*.439*side
		plank(post_at+U*.682,Vector3(.104,1.823,.091),CHERRY)
		plank(post_at+U*.247,Vector3(.118,.062,.109),CEDAR)
		plank(post_at+U*.949,Vector3(.118,.096,.109),CEDAR)
		plank(post_at+U*1.015,Vector3(.123,.029,.113),GOLD)
		plank(post_at+U*1.746,Vector3(.151,.077,.151),CEDAR)
		taper(post_at+U*1.764,post_at+U*1.85,.11,.043,4,CHERRY)
		pipe(post_at+U*1.835,post_at+U*1.864,.041,GOLD,8)
		rail(post_at+U*.91,X*.143*side+U*1.201,.061,.062,CHERRY)
	plank(U*1.156,Vector3(1.1,.063,.176),CHERRY)
	plank(U*1.114,Vector3(.989,.042,.158),CEDAR)
	plank(U*1.765,Vector3(1.078,.064,.18),CHERRY)
	for k in 2:
		xf = Transform3D(Basis(U,k*PI),Vector3.ZERO)
		for row in 2:
			for col in 12:
				plank(Vector3((col-5.5)*.076,1.231+row*.076,.076),Vector3(.076,.076,.008),CREAM if (row+col)%2==0 else INK)
		for side in [-1.,1.]:
			for y in [1.423,1.654]:
				disk(Vector3(.442*side,y,.076),.016,GOLD,7,Z)
		disk(dial+.093*Z,.256,GOLD,32,Z,.14)
		disk(dial+.097*Z,.23,IVY,32,Z)
		disk(dial+.102*Z,.2,CREAM,32,Z,.12)
		for i in 12:
			var a := TAU*i/12
			plank(dial+Vector3(.174*sin(a),.174*cos(a),.109),Vector3(.014,.031,.011),IVY,Basis(Z,-a))
		rail(dial+.112*Z,dial+Vector3(.113,.099,.112),.021,.021,RED)
		rail(dial+.113*Z,dial+Vector3(-.075,.039,.113),.026,.026,INK)
		disk(dial+.127*Z,.028,COPPER,12,Z)
	xf = Transform3D.IDENTITY
	pipe(dial+U*.263,dial+U*.306,.026,IRON)
	pipe(dial+U*.302,dial+U*.342,.064,GOLD,10)
	for side in [-1.,1.]:
		var end := Vector3(.191*side, .191,0)
		pipe(dial+end*.93,dial+end*1.16,.03,BRASS)
		pipe(dial+end*1.13,dial+end*1.25,.041,IVY)
	# Timber flower trough between the posts.
	plank(U*.288,Vector3(.847,.228,.396),CEDAR)
	for y in [.205,.286,.367]:
		plank(U*y,Vector3(.844,.071,.426),CHERRY)
	plank(U*.412,Vector3(.871,.046,.449),ASPEN)
	for i in 15:
		var stem := Vector3(randf_range(-.33,.33),.435,randf_range(-.118,.118))
		var head := stem+Vector3(randf_range(-.054,.054),randf_range(.078,.315),.053)
		pipe(stem,head,.009,LEAVES[0],4)
		sphere(stem+U*.058,Vector3(.1,.069,.102),LEAVES[i%3],4)
		if i%2==1:
			sphere(head,Vector3(.062,.051,.056),PETALS[i%3],5)
			sphere(head+Z*.046+U*.018,Vector3.ONE*.028,SUN,4)

func course_arrow():
	for layer in 2:
		var color := IVY if layer==0 else SUN
		for side in [-1.,1.]:
			var w := .363 if layer==0 else .309
			var t := .114 if layer==0 else .078
			var y := .01*layer
			var a := Vector3(w*side,y,.164)
			var b := Vector3(0,y,-.179 if layer==0 else -.157)
			plank((a+b)*.5,Vector3(t,.012,a.distance_to(b)),color,
				Basis(U,atan2(a.x,a.z-b.z)),.55*layer)

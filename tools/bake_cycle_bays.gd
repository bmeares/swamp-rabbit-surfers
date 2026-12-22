extends "res://../tools/bake_meeting_places.gd"
## Precast parking pads for the BCycle stations. The lock line sits at
## z=0, the back tires at z=1.44 and the display post at x=-3.17.
## godot --headless --path game -s ../tools/bake_cycle_bays.gd -- --write
func _initialize():
	material.shader=load(DEST+"ironwork.gdshader")
	surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone:=Color("ceb89a")
	var curbstone:=Color("927b63")
	var fern:=Color("497466")
	var sand:=Color("e2cdaa")
	var straw:=Color("f4dc9e")
	var span:=6.86
	var center:=Vector3(-.43,0,.704)
	# Recessed joints, a low bullnose edge and five green tile bays.
	plank(center-U*.245,Vector3(span,.421,2.936),curbstone)
	plank(center-U*.044,Vector3(span+.041,.036,2.977),stone)
	for j in 14:
		var xx:=center.x+(j-6.5)*.49
		for i in [0,1]:
			plank(Vector3(xx,-.015,-.62+2.657*i),Vector3(.481,.043,.254),sand if (j+i)%3 else stone)
	for i in 5:
		var c:=Vector3(i-2.,-.014,.711)
		plank(c,Vector3(.986,.028,2.36),Color("587d71") if i%2 else fern)
		for side:float in [-1.,1.]:
			plank(c+Vector3(side*.434,.014,.066),Vector3(.029,.006,2.08),CREAM)
			plank(c+Vector3(side*.327,.014,.978),Vector3(.21,.006,.039),CREAM)
		plank(c+Vector3(0.,.014,-1.031),Vector3(.894,.006,.038),straw)
	plank(Vector3(2.735,-.017,.711),Vector3(.498,.042,2.36),stone)
	for i in 2:
		plank(Vector3(-3.156,-.016,.119+1.194*i),Vector3(1.299,.04,1.181),stone if i==0 else sand)
	# Small inset traction marks at the rental kiosk.
	for j in 4:
		for i in 8:
			disk(Vector3(-3.638+i*.136,.009,.669+j*.107),.022,BRASS,7)
	surface.index()
	var mesh:=surface.commit()
	mesh.surface_set_material(0,material)
	var count:=mesh.surface_get_array_index_len(0)/3
	print("PARKING PAD ",mesh.get_aabb()," ",count," triangles")
	valid=count<1500 and count>0
	if "--write" in OS.get_cmdline_user_args():
		valid=valid and ResourceSaver.save(mesh,DEST+"bike_bay.res",ResourceSaver.FLAG_COMPRESS)==OK
	quit(0 if valid else 1)

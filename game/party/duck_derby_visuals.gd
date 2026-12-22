extends Node3D
# Duck Derby presentation (every peer, local only): river props, the racing ducks,
# splashes, comic pops and sound. Reads replicated rider positions and diffs the
# host's monotonically increasing *_seq counters in state.duck. Pools everything:
# one merged mesh per duck, MultiMeshes for rocks/pads/crumbs/buoys, a fixed ring pool.
const DUCK=preload("res://party/duck_derby_duck.gd")
const HUD=preload("res://party/duck_derby_hud.gd")
const COMIC_PATH:="res://party/comic_fx.gd"
const RINGS:=12
const RING_LIFE:=.9
const TOSS_FLIGHT:=.8
const MALLARD_FLOCKS:=3
const SCARE_RADIUS:=7.5
const BOB:=.05
const SPLASH_POP_GAP:=1.2   # one big SPLASH! word at a time; rings and sound for every landing
var game: RefCounted
var course: RefCounted
var party: Node
var ducks: Dictionary={}        # id -> {root, body, air, height, tumble, spin_until, toss_seq, toss_t, from, to}
var _rings: Array=[]
var _next_ring:=0
var _logs: Array=[]
var _whirls: Array=[]
var _crumbs: MultiMeshInstance3D
var _boom: Node3D
var _mallards: Array=[]
var _seen: Dictionary={"toss":0,"horn":0,"bump":0,"finish":0}
var _roar_played: Dictionary={}
var _time:=0.0
var _hud: CanvasLayer
var _victory: Node
var _round:=-1
var _last_splash_pop:=-9.0

func setup(owner_game: RefCounted):
	game=owner_game;course=game.course;party=game.party
	_round=int(party.state.get("round",-1))
	_build_props()
	_build_rings()
	_build_mallards()
	_hud=HUD.new();_hud.name="DuckDerbyHud";add_child(_hud);_hud.setup(game,self)
	for key in _seen:_seen[key]=int(game.data().get(key+"_seq",0))

func _exit_tree():
	for id in ducks.keys():_release(id)
	if is_instance_valid(party) and game!=null:
		for rider in party._riders().values():
			if is_instance_valid(rider):
				game._hide_rider(rider,false)
				if rider.has_meta("duck_body"):rider.remove_meta("duck_body")

# ---- props -----------------------------------------------------------------------------
func _material(color: Color,rough:=.8,unshaded:=false,alpha:=1.0) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=Color(color,alpha);m.roughness=rough
	if unshaded:m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha<1.0:m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
func _multimesh(mesh: Mesh,transforms: Array,material: Material) -> MultiMeshInstance3D:
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=transforms.size()
	for i in transforms.size():mm.set_instance_transform(i,transforms[i])
	var node:=MultiMeshInstance3D.new();node.multimesh=mm;node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(node)
	return node
func _label(text: String,at: Vector3,size:=64,color:=Color("fff4d6"),billboard:=true) -> Label3D:
	var l:=Label3D.new();l.text=text;l.font_size=size;l.outline_size=14;l.modulate=color;l.outline_modulate=Color("1b1420")
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.pixel_size=.01;l.position=at;l.visibility_range_end=160;add_child(l)
	return l

func _build_props():
	var rock_mesh:=SphereMesh.new();rock_mesh.radial_segments=7;rock_mesh.rings=4;rock_mesh.radius=1.0;rock_mesh.height=2.0
	var rocks: Array=[]
	for rock: Dictionary in course.rocks:
		var at: Vector3=course.world(float(rock.s),float(rock.lat))
		var r:=float(rock.r)
		rocks.append(Transform3D(Basis.from_euler(Vector3(0,float(rock.s)*1.7,0)).scaled(Vector3(r*1.05,float(rock.h)+.25,r)),at+Vector3.UP*(-.05)))
	_multimesh(rock_mesh,rocks,_material(Color("7d7a73"),.95))
	var pad_mesh:=CylinderMesh.new();pad_mesh.top_radius=1.0;pad_mesh.bottom_radius=1.0;pad_mesh.height=.04;pad_mesh.radial_segments=10;pad_mesh.rings=1
	var pads: Array=[];var flowers: Array=[]
	for pad: Dictionary in course.lilies:
		for k in 5:
			var a:=k*2.4+float(pad.s);var d:=float(pad.r)*(.25+.6*fposmod(k*.37,1.0))
			var at: Vector3=course.world(float(pad.s)+cos(a)*d,float(pad.lat)+sin(a)*d)
			pads.append(Transform3D(Basis.from_scale(Vector3(.55,1,.55)),at+Vector3.UP*.03))
			if k%2==0:flowers.append(Transform3D(Basis.from_scale(Vector3(.14,.1,.14)),at+Vector3.UP*.12))
	_multimesh(pad_mesh,pads,_material(Color("4f9a3a"),.9))
	_multimesh(rock_mesh,flowers,_material(Color("ff9fd0"),.6))
	var crumb_mesh:=BoxMesh.new();crumb_mesh.size=Vector3(.22,.1,.16)
	var crumbs: Array=[]
	for crumb: Dictionary in course.crumbs:
		crumbs.append(Transform3D(Basis.from_euler(Vector3(0,float(crumb.s),0)),course.world(float(crumb.s),float(crumb.lat))+Vector3.UP*.06))
	_crumbs=_multimesh(crumb_mesh,crumbs,_material(Color("e8b86a"),.9))
	var log_mesh:=CylinderMesh.new();log_mesh.top_radius=.32;log_mesh.bottom_radius=.36;log_mesh.height=3.2;log_mesh.radial_segments=8
	for i in course.logs.size():
		var node:=MeshInstance3D.new();node.mesh=log_mesh;node.material_override=_material(Color("6b4a2e"));add_child(node);_logs.append(node)
	var torus:=TorusMesh.new();torus.inner_radius=.82;torus.outer_radius=1.0;torus.rings=20;torus.ring_segments=4
	for pool: Dictionary in course.whirlpools:
		var holder:=Node3D.new();holder.position=course.world(float(pool.s),float(pool.lat))+Vector3.UP*.04;add_child(holder)
		for k in 3:
			var ring:=MeshInstance3D.new();ring.mesh=torus;ring.scale=Vector3.ONE*float(pool.r)*(.35+k*.3)*Vector3(1,.06,1)
			ring.material_override=_material(Color("e6f6ff"),.3,true,.55);holder.add_child(ring)
		_whirls.append(holder)
	var wave_mesh:=CapsuleMesh.new();wave_mesh.radius=.25;wave_mesh.height=2.6
	for wave: Dictionary in course.waves:
		var at: Vector3=course.world(float(wave.s),float(wave.lat))
		var f: Vector3=course.forward3(float(wave.s))
		var node:=MeshInstance3D.new();node.mesh=wave_mesh;node.material_override=_material(Color("f4fbff"),.2,true,.85)
		add_child(node);node.global_transform=Transform3D(Basis.looking_at(f,Vector3.UP)*Basis(Vector3.FORWARD,PI*.5),at+Vector3.UP*.12)
		node.scale=Vector3(1,1,.5)
	_build_water()
	_build_white_water()
	_build_boom();_build_finish();_build_signs()

## The derby's own water surface along the corridor (the city's river ribbon is not
## drawn in every reach), skipped inside Falls Park where the authored cascade is.
const WATER_LIFT:=.07
const WATER_MARGIN:=.9
func _build_water():
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s:=0.0;var prev: Array=[]
	while s<=course.end_s:
		var inside: bool=course.core_in>=0 and s>course.core_in+2.0 and s<course.core_out-2.0
		if inside:prev=[];s+=course.spacing;continue
		var y: float=course.surface(s)+WATER_LIFT
		var l: Vector3=course.world(s,-course.half(s,-1)-WATER_MARGIN);var r: Vector3=course.world(s,course.half(s,1)+WATER_MARGIN)
		l.y=y;r.y=y
		if not prev.is_empty():
			for v: Vector3 in [prev[0],prev[1],l,prev[1],r,l]:
				st.set_normal(Vector3.UP);st.set_uv(Vector2(v.x,v.z)*.1);st.add_vertex(v)
		prev=[l,r];s+=course.spacing
	var node:=MeshInstance3D.new();node.name="DerbyWater";node.mesh=st.commit();node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var world: Node=party.main.get_node_or_null("World") if party.main else null
	node.material_override=world._water_mat() if world and world.has_method("_water_mat") else _material(Color("3f8f95"),.15,false,.92)
	add_child(node)
	if course.core_in>=0 and world and world.has_method("_falls_mat"):_build_film(world._falls_mat("water"))

## The great flat stone before the rapids lies dry in the park. The race brings the high water that carries the ducks over it: the park's own
## water, which bends down into the river on both sides of the stone and over the brink at its end.
const FILM_RUN:=14.0 # metres before the lip
const FILM_ROW:=[[-1.0,1.3,-.8,.8,0.0],[-1.0,.4,-.08,.5,.25],[-.5,0.0,0.0,.36,1.0],[0.0,0.0,0.0,.36,1.0],[.5,0.0,0.0,.36,1.0],[1.0,.4,-.08,.5,.25],[1.0,1.3,-.8,.8,0.0]] # share of the half width, metres past it, lift, foam, room to the edge
func _build_film(material: Material):
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows:=int(FILM_RUN)+2
	for i in rows:
		var s: float=course.lip_s-FILM_RUN+i;var thin:=clampf((i-1)/6.0,0,1) # it begins as deep, plain river, so nobody sees where
		for e: Array in FILM_ROW:
			var lat: float=course.half(s,e[0])*float(e[0])+signf(e[0])*float(e[1])
			var at: Vector3=course.world(s,lat);at.y+=float(e[2])+.02-(.4 if i==0 else 0.0)
			st.set_normal(Vector3.UP);st.set_uv(Vector2(lat,s));st.set_uv2(Vector2(3.2,0));st.set_color(Color(float(e[3])*thin,lerpf(1,e[4],thin),lerpf(.62,.2,thin),0));st.add_vertex(at)
		if i==0:continue
		for k in FILM_ROW.size()-1:
			var a: int=(i-1)*FILM_ROW.size()+k;var b: int=a+FILM_ROW.size()
			for v: int in [a,b,a+1,a+1,b,b+1]:st.add_index(v)
	var node:=MeshInstance3D.new();node.name="DerbyFilm";node.mesh=st.commit();node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(node)

## White water: foam bands along every cascade ledge (one MultiMesh, pulsing), and a
## pool of short foam streaks thrown up wherever a duck hits a ledge. No particles.
const LEDGE_DROP:=1.25 # per 2 m: only where the ducks really leap; the new falls bring their own white water
const STREAKS:=10
const STREAK_LIFE:=.55
var _ledge_foam: MultiMeshInstance3D
var _streaks: Array=[]
var _next_streak:=0
func _build_white_water():
	var blob:=CapsuleMesh.new();blob.radius=.32;blob.height=1.6;blob.radial_segments=6;blob.rings=1
	var foam: Array=[]
	var s: float=course.lip_s-2.0
	while s<course.base_s+4.0:
		if course.surface(s)-course.surface(s+2.0)>LEDGE_DROP:
			var lim: Vector2=course.lat_limits(s+1.0);var f: Vector3=course.forward3(s+1.0)
			var lat:=lim.x-.4
			while lat<lim.y+.4:
				var at: Vector3=course.world(s+1.4,lat);at.y=lerpf(course.surface(s),course.surface(s+2.0),.6)+.08
				var across:=Basis.looking_at(f,Vector3.UP)*Basis(Vector3.UP,PI*.5+fposmod(lat*1.7,.5)-.25)*Basis(Vector3.FORWARD,PI*.5)
				foam.append(Transform3D(across.scaled(Vector3(1.6,.9+fposmod(lat*.9,.5),.45)),at));lat+=.8
			s+=2.0
		else:s+=1.0
	if not foam.is_empty():_ledge_foam=_multimesh(blob,foam,_material(Color("f6fbff"),.2,true,.85))
	for i in STREAKS:
		var node:=MeshInstance3D.new();node.mesh=blob;node.visible=false;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.material_override=_material(Color("ffffff"),.2,true,.9);add_child(node);_streaks.append({"node":node,"t":STREAK_LIFE,"dir":Vector3.FORWARD})
func white_water(at: Vector3,s: float):
	var f: Vector3=course.forward3(s);var r:=f.cross(Vector3.UP)
	for k in 3:
		var slot: Dictionary=_streaks[_next_streak];_next_streak=(_next_streak+1)%STREAKS
		var dir:=(f+r*(k-1)*.6).normalized()
		slot.t=0.0;slot.dir=dir;slot.node.visible=true
		slot.node.global_transform=Transform3D(Basis.looking_at(dir,Vector3.UP)*Basis(Vector3.RIGHT,PI*.5),at+Vector3.UP*.15)

func _build_boom():
	_boom=Node3D.new();_boom.name="StartBoom";add_child(_boom)
	var s: float=course.start_s+1.6
	var limits: Vector2=course.lat_limits(s)
	var ball:=SphereMesh.new();ball.radius=.22;ball.height=.44;ball.radial_segments=8;ball.rings=4
	var buoys: Array=[]
	var lat:=limits.x-.4
	while lat<=limits.y+.4:
		buoys.append(Transform3D(Basis.IDENTITY,course.world(s,lat)+Vector3.UP*.12));lat+=.9
	var mm:=_multimesh(ball,buoys,_material(Color("ffcc33"),.5))
	remove_child(mm);_boom.add_child(mm)

func _build_finish():
	var s: float=course.finish_s
	var limits: Vector2=course.lat_limits(s)
	var left: Vector3=course.world(s,limits.x-1.2);var right: Vector3=course.world(s,limits.y+1.2)
	var pole:=CylinderMesh.new();pole.top_radius=.12;pole.bottom_radius=.12;pole.height=4.4
	for at in [left,right]:
		var node:=MeshInstance3D.new();node.mesh=pole;node.material_override=_material(Color("f2efe6"),.5);add_child(node);node.position=at+Vector3.UP*2.0
	var span:=left.distance_to(right)
	var banner:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(span,.9,.08);banner.mesh=box
	var shader:=Shader.new();shader.code="shader_type spatial;render_mode unshaded,cull_disabled;void fragment(){vec2 c=floor(UV*vec2(24.0,3.0));float k=mod(c.x+c.y,2.0);ALBEDO=mix(vec3(0.07),vec3(0.97),k);}"
	var sm:=ShaderMaterial.new();sm.shader=shader;banner.material_override=sm
	add_child(banner)
	var mid:=(left+right)*.5+Vector3.UP*3.6
	banner.global_transform=Transform3D(Basis.looking_at((right-left).cross(Vector3.UP).normalized(),Vector3.UP),mid)
	var title:=_label("FINISH",mid+Vector3.UP*.95,140,Color("ffe066"));title.billboard=BaseMaterial3D.BILLBOARD_FIXED_Y
	var ball:=SphereMesh.new();ball.radius=.2;ball.height=.4;ball.radial_segments=8;ball.rings=4
	var buoys: Array=[];var lat:=limits.x-.5
	while lat<=limits.y+.5:buoys.append(Transform3D(Basis.IDENTITY,course.world(s,lat)+Vector3.UP*.1));lat+=.8
	_multimesh(ball,buoys,_material(Color("ff5a5a"),.5))

func _build_signs():
	var start: Vector3=course.world(course.start_s-6,0)+Vector3.UP*5.5
	_label("REEDY RIVER DUCK DERBY",start,120,Color("ffe066"))
	for chute: Dictionary in course.chutes:
		var lat:=(float(chute.lat0)+float(chute.lat1))*.5
		var limits: Vector2=course.lat_limits(course.lip_s-16)
		lat=clampf(lat,limits.x,limits.y)
		var color:=Color("ff8a5c") if chute.kind=="fast" else Color("ffe066") if chute.kind=="mid" else Color("8ee6a0")
		var text:=str(chute.name).to_upper()+("\nFAST · ROCKY" if chute.kind=="fast" else "\nSAFE · SLOW" if chute.kind=="safe" else "")
		_label(text,course.world(course.lip_s-16,lat)+Vector3.UP*3.0,70,color)
	_label("REEDY RIVER FALLS ▼",course.world(course.lip_s-course.APPROACH,0)+Vector3.UP*4.5,90,Color("bfe8ff"))

func _build_rings():
	var torus:=TorusMesh.new();torus.inner_radius=.85;torus.outer_radius=1.0;torus.rings=18;torus.ring_segments=4
	for i in RINGS:
		var node:=MeshInstance3D.new();node.mesh=torus;node.visible=false
		node.material_override=_material(Color("f4fbff"),.2,true,.8);node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node);_rings.append({"node":node,"t":RING_LIFE,"size":1.0})

func _build_mallards():
	var mesh:=DUCK.mallard()
	for k in MALLARD_FLOCKS:
		var s: float=course.start_s+(course.lip_s-course.start_s)*(.22+k*.27)
		var side:=-1.0 if k%2==0 else 1.0
		var limits: Vector2=course.lat_limits(s)
		for j in 3:
			var node:=MeshInstance3D.new();node.mesh=mesh;add_child(node)
			var lat:=(limits.y-.6-j*.9) if side>0 else (limits.x+.6+j*.9)
			var home: Vector3=course.world(s+j*1.3,lat)
			node.position=home;node.rotation.y=float(j)*1.3
			_mallards.append({"node":node,"home":home,"fly":0.0,"away":Vector3(course.right(s).x*side,0,course.right(s).y*side)})

func ring(at: Vector3,size:=1.0):
	var slot: Dictionary=_rings[_next_ring];_next_ring=(_next_ring+1)%RINGS
	slot.t=0.0;slot.size=size;slot.node.position=at+Vector3.UP*.05;slot.node.visible=true

func pop(at: Vector3,word: String,color: Color,size:=1.0):
	if not ResourceLoader.exists(COMIC_PATH):return
	var fx: Node=load(COMIC_PATH).ensure(party)
	if fx:fx.pop(at,word,color,size)

func sound(event: String,at: Variant=null,db:=0.0,pitch:=1.0):
	var audio:=get_node_or_null("/root/Audio")
	if audio and audio.has_method("play_event"):audio.play_event(event,at,db,pitch)

# ---- ducks -------------------------------------------------------------------------------
func _duck(id: String) -> Dictionary:
	if ducks.has(id):return ducks[id]
	var lane: int=game.local_lane(id)
	var team: int=party.team_of(id)
	var root:=Node3D.new();root.name="Duck_"+id;add_child(root)
	var body:=MeshInstance3D.new();body.mesh=DUCK.mesh(lane,team);root.add_child(body)
	for side in [-1.0,1.0]:
		var number:=Label3D.new();number.text=str(lane+1);number.font_size=96;number.outline_size=18;number.pixel_size=.0042
		number.modulate=Color.WHITE;number.outline_modulate=Color("1b1420");number.position=Vector3(.6*side,.38,.08)
		number.rotation.y=PI*.5*side;number.double_sided=false;body.add_child(number)
	var entry:={"root":root,"body":body,"lane":lane,"height":0.0,"air":false,"tumble":0.0,"spin_until":-1.0,"spin":0.0,"toss_t":-1.0,"from":Vector3.ZERO,"to":Vector3.ZERO,"squash":0.0,"last_s":course.start_s}
	ducks[id]=entry
	return entry

func _release(id: String):
	var entry: Dictionary=ducks.get(id,{})
	if entry.has("root") and is_instance_valid(entry.root):entry.root.queue_free()
	ducks.erase(id)

func _process(dt: float):
	if not is_instance_valid(party) or party.state.is_empty() or int(party.state.get("round",-1))!=_round:return
	_time+=dt
	var riders: Dictionary=party._riders()
	var phase: String=game.phase()
	for id: String in ducks.keys():
		if not party.state.roster.has(id):_release(id)
	for id: String in party.state.roster:_place_duck(id,_duck(id),riders.get(id),phase,dt)
	_observe(phase)
	_animate_props(dt,riders)
	_boom.visible=phase=="toss" or (phase=="race" and float(game.data().get("race_t",0))<.6)
	if phase=="victory" and party.state.get("phase","")=="playing":_ensure_victory()
	elif is_instance_valid(_victory):_victory.finish();_victory=null

func _place_duck(id: String,entry: Dictionary,rider: Node3D,phase: String,dt: float):
	var root: Node3D=entry.root
	var row: Dictionary=party.state.roster[id].get("duck",{})
	var at:=root.position;var yaw:=root.rotation.y;var scale:=1.0
	if phase=="toss" or (phase=="race" and float(entry.toss_t)>=0 and float(entry.toss_t)<TOSS_FLIGHT):
		if float(entry.toss_t)>=0:
			entry.toss_t=float(entry.toss_t)+dt
			var t:=clampf(float(entry.toss_t)/TOSS_FLIGHT,0,1)
			at=entry.from.lerp(entry.to,t)+Vector3.UP*sin(t*PI)*2.4
			yaw+=dt*9.0
			if t>=1.0 and not bool(entry.get("landed",false)):
				entry.landed=true;ring(entry.to,1.2);sound("party_duck_splash",entry.to,-2.0)
				if bool(entry.get("great",false)):pop(entry.to+Vector3.UP*1.2,"SPLASH!",Color("7fd6ff"),1.0)
				else:pop(entry.to+Vector3.UP*1.0,"QUACK!",DUCK.body_color(int(entry.lane)),.8)
			if t>=1.0:at=entry.to+Vector3.UP*sin(_time*3.0+entry.lane)*BOB
		elif bool(row.get("tossed",false)):
			var land: Array=row.get("land",[course.start_s,0.0])
			at=course.world(float(land[0]),float(land[1]))+Vector3.UP*sin(_time*3.0+entry.lane)*BOB
		elif is_instance_valid(rider):
			var f:=-rider.global_basis.z
			at=rider.global_position+f*.5+Vector3.UP*(1.05+.04*sin(_time*6.0));yaw=rider.rotation.y;scale=.55
	elif phase=="victory" and id==str(game.data().get("winner","")) and row.get("final",[]).size()==3:
		var final: Array=row.final
		at=Vector3(float(final[0]),course.surface(course.project_global(Vector2(float(final[0]),float(final[2]))).x),float(final[2]))+Vector3.UP*(.12+.1*absf(sin(_time*4.0)))
		if is_instance_valid(_victory):yaw=_victory.trophy_yaw(at);at.y+=_victory.trophy_lift()
	elif is_instance_valid(rider):
		at=rider.global_position;yaw=rider.rotation.y
		if phase=="victory" and _near_trophy(at):scale=0.0
		var proj: Vector2=course.project(Vector2(at.x,at.z),float(entry.last_s),10.0)
		entry.last_s=proj.x
		var surf: float=course.surface(proj.x)
		var height:=at.y-surf
		if bool(entry.air) and height<.08:
			var big: bool=course.zone(proj.x)=="falls" or (course.zone(proj.x)=="pool" and proj.x<course.base_s+12)
			if big:white_water(Vector3(at.x,surf,at.z),proj.x)
			ring(Vector3(at.x,surf,at.z),1.6 if big else .9);entry.squash=.3
			sound("party_duck_splash",at,-4.0 if not big else 0.0,randf_range(.9,1.1))
			if big and float(entry.get("last_big",-9))<_time-1.0 and _time-_last_splash_pop>SPLASH_POP_GAP:
				entry.last_big=_time;_last_splash_pop=_time;pop(at+Vector3.UP*1.4,"SPLASH!",Color("7fd6ff"),1.1)
		entry.air=height>.3
		if entry.air and course.zone(proj.x)=="falls":entry.tumble=float(entry.tumble)+dt*7.0
		else:entry.tumble=lerp_angle(float(entry.tumble),0.0,1.0-exp(-8.0*dt))
		if not entry.air:at.y=surf+sin(_time*3.1+entry.lane*1.7)*BOB
		if course.zone(proj.x) in ["approach","falls"] and not _roar_played.has(id) and _is_local(rider):
			_roar_played[id]=true;sound("party_falls_roar",at,0.0)
	if float(entry.spin_until)>_time:entry.spin=float(entry.spin)+dt*16.0
	else:entry.spin=lerp_angle(float(entry.spin),0.0,1.0-exp(-10.0*dt))
	entry.squash=maxf(0,float(entry.squash)-dt)
	var sq:=sin(float(entry.squash)/.3*PI)*.25
	root.position=at
	root.rotation=Vector3(float(entry.tumble),yaw+float(entry.spin),0)
	root.visible=scale>0.0
	if scale>0.0:root.scale=Vector3.ONE*scale*Vector3(1+sq*.5,1-sq,1+sq*.5)

## During the victory the trophy duck gets the water to itself on camera.
func _near_trophy(at: Vector3) -> bool:
	var final: Array=party.state.roster.get(str(game.data().get("winner","")),{}).get("duck",{}).get("final",[])
	return final.size()==3 and Vector2(at.x-float(final[0]),at.z-float(final[2])).length()<4.0

func _is_local(rider: Node) -> bool:
	return party.main!=null and rider in party.main.local_riders()

func _observe(phase: String):
	var d: Dictionary=game.data()
	if int(d.get("toss_seq",0))>int(_seen.toss):
		for event: Dictionary in d.get("tosses",[]):
			if int(event.seq)<=int(_seen.toss):continue
			var entry:=_duck(str(event.id))
			entry.toss_t=0.0;entry.from=event.from;entry.to=event.to;entry.great=bool(event.great);entry.landed=false
			sound("party_duck_quack",event.from,-3.0,randf_range(.95,1.08))
			if bool(event.great):pop(event.from+Vector3.UP*1.0,"GREAT THROW!",Color("ffe066"),.9)
		_seen.toss=int(d.toss_seq)
	if int(d.get("horn_seq",0))>int(_seen.horn):
		_seen.horn=int(d.horn_seq)
		sound("party_go",null,0.0)
		pop(course.world(course.start_s+2,0)+Vector3.UP*2.2,"GO!",Color("ffe066"),1.6)
		ring(course.world(course.start_s+1.6,0),3.0)
	if int(d.get("bump_seq",0))>int(_seen.bump):
		for event: Dictionary in d.get("bumps",[]):
			if int(event.seq)<=int(_seen.bump):continue
			var victim:=str(event.victim)
			if bool(event.hard):
				_duck(victim).spin_until=_time+game.SPIN_TIME
				pop(event.at+Vector3.UP*1.3,["BONK!","QUACK!","BOP!"][int(event.seq)%3],DUCK.body_color(game.local_lane(str(event.attacker))),1.0)
				sound("party_comic_bonk",event.at,-6.0)
			sound("party_duck_squeak",event.at,-1.0 if bool(event.hard) else -5.0,randf_range(.92,1.12))
		_seen.bump=int(d.bump_seq)
	if int(d.get("finish_seq",0))>int(_seen.finish):
		for event: Dictionary in d.get("finishes",[]):
			if int(event.seq)<=int(_seen.finish):continue
			var first: bool=int(event.seq)==1
			pop(event.at+Vector3.UP*1.6,"WINNER!" if first else "FINISH!",DUCK.body_color(game.local_lane(str(event.id))),1.3 if first else .9)
			sound("party_finish" if first else "party_duck_squeak",event.at,0.0 if first else -3.0)
			ring(event.at,2.2)
		_seen.finish=int(d.finish_seq)

## Owner-side motion events of local ducks (rocks, hops, bursts, waves, the falls).
func local_events(id: String,body: RefCounted,events: Dictionary):
	var at: Vector3=body.pos
	if events.has("rock"):pop(at+Vector3.UP*1.2,"BONK!",Color("ffb347"),.8);sound("party_duck_squeak",at,-2.0,.85)
	if events.has("hop"):sound("party_duck_squeak",at,-6.0,1.25)
	if events.has("burst"):ring(at,.7);sound("party_duck_splash",at,-10.0,1.3)
	if events.has("wave"):pop(at+Vector3.UP*1.2,"SURF'S UP!",Color("7fd6ff"),.8);sound("party_race_boost",at,-4.0)
	if events.has("launch"):sound("party_duck_squeak",at,-2.0,1.4)
	if events.has("bounce"):ring(at,1.0);sound("party_duck_splash",at,-6.0,1.15)
	if events.has("crumb") and int(events.crumb)%3==0:sound("party_pickup",at,-14.0,1.5)
	if events.has("crumb") and is_instance_valid(_crumbs):
		var me: Node=party.main.me() if party.main and party.main.has_method("me") else null
		if is_instance_valid(me) and party._id(me)==id:
			var xf:=_crumbs.multimesh.get_instance_transform(int(events.crumb));xf.basis=Basis.from_scale(Vector3.ZERO)
			_crumbs.multimesh.set_instance_transform(int(events.crumb),xf)

func _animate_props(dt: float,riders: Dictionary):
	for i in _logs.size():
		var pose: Dictionary=course.log_pose(i,game.clock())
		var node: MeshInstance3D=_logs[i]
		var axis: Vector3=(pose.b-pose.a).normalized()
		node.global_transform=Transform3D(Basis(axis.cross(Vector3.UP).normalized(),axis,axis.cross(axis.cross(Vector3.UP)).normalized()*-1.0).orthonormalized(),pose.mid+Vector3.UP*.12)
	for k in _whirls.size():_whirls[k].rotation.y-=dt*2.4
	if is_instance_valid(_ledge_foam):_ledge_foam.material_override.albedo_color.a=.72+.18*sin(_time*7.0)
	for slot: Dictionary in _streaks:
		if float(slot.t)>=STREAK_LIFE:continue
		slot.t=float(slot.t)+dt
		var u:=float(slot.t)/STREAK_LIFE
		slot.node.global_position+=(slot.dir*3.5+Vector3.UP*(2.0-u*5.0))*dt
		slot.node.scale=Vector3(1.0+u,1.0+u*1.5,1.0+u)*(1.0-u*.4)
		slot.node.material_override.albedo_color.a=.9*(1.0-u)
		if u>=1.0:slot.node.visible=false
	for slot: Dictionary in _rings:
		if float(slot.t)>=RING_LIFE:continue
		slot.t=float(slot.t)+dt
		var u:=float(slot.t)/RING_LIFE
		slot.node.scale=Vector3.ONE*float(slot.size)*(.4+u*1.8)*Vector3(1,.1,1)
		slot.node.material_override.albedo_color.a=.8*(1.0-u)
		if u>=1.0:slot.node.visible=false
	for bird: Dictionary in _mallards:
		var node: MeshInstance3D=bird.node
		if float(bird.fly)>0:
			bird.fly=float(bird.fly)+dt
			node.position+=(bird.away*4.0+Vector3.UP*3.0)*dt;node.rotation.z=sin(_time*30.0)*.4
			if float(bird.fly)>2.5:node.visible=false
			if float(bird.fly)>14.0:bird.fly=0.0;node.visible=true;node.position=bird.home;node.rotation.z=0
			continue
		node.position.y=bird.home.y+sin(_time*2.0+bird.home.x)*.03
		for rider: Node3D in riders.values():
			if is_instance_valid(rider) and rider.global_position.distance_squared_to(bird.home)<SCARE_RADIUS*SCARE_RADIUS and game.phase()=="race":
				bird.fly=.01;sound("party_duck_quack",bird.home,-8.0,1.25);break

func _ensure_victory():
	if is_instance_valid(_victory):return
	var winner:=str(game.data().get("winner",""))
	if winner=="" or not ducks.has(winner):return
	_victory=load("res://party/duck_derby_victory.gd").new();_victory.name="DuckDerbyVictory";add_child(_victory)
	_victory.setup(game,self,winner)
	sound("party_duck_fanfare",null,0.0)

func duck_node(id: String) -> Node3D:
	return ducks.get(id,{}).get("root")

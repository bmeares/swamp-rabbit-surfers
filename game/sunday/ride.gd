extends Node3D
const VALLEY = preload("res://sunday/valley.gd")
const CYCLE = preload("res://sunday/cycle.gd")
const UP = Vector3.UP
var valley := VALLEY.new()
var bike := CYCLE.new()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var bounce := OmniLight3D.new()
var t := 0.0
var d := 0.0
var active := false
var lane := 0.0
var heading := 1
var yaw := 0.0

func _ready():
	add_child(valley)
	valley.plot()
	valley.build()
	add_child(bike)
	bike.build("159e91","df9264","522b24","ffac24")
	add_child(camera)
	camera.current = true
	camera.far = 64
	camera.fov = 46
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c7e8f1")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dae6ff")
	env.ambient_light_energy = .53
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 17
	env.fog_depth_end = 57
	env.fog_depth_curve = 1.42
	env.fog_light_color = Color("f2dfc1")
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.16
	env.fog_density = 1
	camera.environment = env
	add_child(sun)
	sun.rotation_degrees = Vector3(-48,-38,0)
	sun.light_color = Color("ffe6b6")
	sun.light_energy = .67
	sun.shadow_enabled = true
	sun.shadow_opacity = .79
	sun.shadow_blur = 2.0
	sun.directional_shadow_max_distance = 38
	# Fill the rider and conversation partner under the downtown canopy.
	add_child(bounce)
	bounce.omni_range = 4.8
	bounce.light_color = Color("ffe6c5")
	bounce.light_energy = 1.15
	bounce.shadow_enabled = false
	d = valley.span
	update_view(0)

func update_view(dt: float):
	bike.position = valley.at(d,lane)+UP*(.075 if absf(d-valley.span)<6.82 else .018)
	bike.position.y += (0.057 if d<valley.span-21 else 0.0)+sin(jump*PI/.76)*.89
	bike.rotation.z = roll
	var dir := valley.direction(d)*heading
	bike.rotation.y = atan2(-dir.x,-dir.z)
	if page=="book":
		bike.position = Vector3(600,0,0)
		bike.rotation = Vector3.ZERO
	var pivot := bike.position+UP*.96
	var talking := page in ["hello","reply","thanks"]
	if bike.visible == talking:
		bike.visible = not talking
		for petal in particles: petal.visible = not talking
		for b in blooms: b.object.visible = not talking and b.regrow<=0 and absf(b.d-d)<27
	if talking:
		var p: Vector3 = current.root
		camera.position = p-valley.side(current.d)*current.side*3.26+UP*1.69+valley.direction(current.d)*.57
		camera.look_at(p+UP*1.02)
	elif page=="book":
		camera.position = pivot + (Vector3(-3.05,.51,-1.56)).rotated(UP,bike.rotation.y)
		camera.look_at(pivot+UP*.045)
	elif active:
		var f := valley.direction(d+heading*2,4)*heading
		yaw = lerp_angle(yaw,atan2(-f.x,-f.z),1.0-exp(-dt*4)) if dt else atan2(-f.x,-f.z)
		camera.position = pivot+Vector3(0,2.45,5.85).rotated(UP,yaw)
		camera.look_at(pivot+UP*.46+Vector3.FORWARD.rotated(UP,yaw)*1.6)
	else:
		camera.position = pivot+Vector3(-2.18+sin(t*.22)*.2,1.24,3.25)
		camera.look_at(pivot+Vector3(-1.12,.09,-.82))
	var focus: Vector3 = current.root if talking else bike.position
	bounce.position = focus+(camera.position-focus).normalized()*1.86+UP*1.43
	bounce.light_energy = (1.21 if not active else (.82 if talking or page=="book" else .53)) * (.53 if sun_time==2 else 1.)


func _process(dt):
	t += dt
	if active:
		advance(minf(dt,.06),Input.get_action_strength("move_forward"),Input.get_action_strength("move_back"),Input.get_axis("move_left","move_right"))
	else: bike.ride(0,t)
	update_view(dt)

const KIT = preload("res://sunday/workshop.gd")
const SAVE := "user://sunday.cfg"
const PALETTE := ["159e91","d74738","385b86","875d9c","eba22e","ee8a83","568b3a","384052","5999ca","be623d","e3c983"]
var speed := 0.0
var jump := 0.0
var roll := 0.0
var flowers := 0
var friends := []
var gifts := []
var blooms := []
var paint := 0
var page := ""
var current := {}
var selected := 0
var toast := ""
var ttl := 0.0
var total := 0.0
var time_since_save := 0.0
var sun_time := 0
var bell_cooldown := 0.0
var particles := []
var rider_style := 0

func start():
	var cfg := ConfigFile.new()
	if cfg.load(SAVE)==OK:
		d = clampf(cfg.get_value("trip","d",valley.span),0,valley.length)
		heading = -1 if cfg.get_value("trip","heading",1)<0 else 1
		flowers = clampi(cfg.get_value("trip","flowers",0),0,99)
		total = maxf(0,cfg.get_value("trip","total",0))
		for stop in valley.stops:
			if cfg.get_value("met",stop.id,false): friends.append(stop.id)
			if cfg.get_value("gifts",stop.id,false):
				gifts.append(stop.id)
				stop.actor.receive()
		paint = clampi(cfg.get_value("trip","paint",0),0,gifts.size())
		rider_style = clampi(cfg.get_value("trip","style",0),0,3)
		sun_time = clampi(cfg.get_value("trip","light",0),0,2)
		_dress()
	_light()
	active = true
	_sow()
	_place()
	update_view(0)

func _exit_tree():
	if active: store_trip()

func store_trip():
	var cfg := ConfigFile.new()
	for id in friends: cfg.set_value("met",id,true)
	for id in gifts: cfg.set_value("gifts",id,true)
	for key in ["d","heading","flowers","total","paint","style","light"]:
		cfg.set_value("trip",key,get({"style":"rider_style","light":"sun_time"}.get(key,key)))
	if cfg.save(SAVE+".tmp") != OK or DirAccess.rename_absolute(SAVE+".tmp",SAVE) != OK:
		_note("Couldn’t save this ride")
	time_since_save = 0

func _dress():
	bike.queue_free()
	bike = CYCLE.new()
	add_child(bike)
	var look := [["df9264","522b24","ffac24"],["f1c4a2","71382b","38887b"],["965437","2b2026","ed7542"],["e5a07b","d6934e","525894"]][rider_style] as Array
	bike.build(PALETTE[paint],look[0],look[1],look[2])
	update_view(0)

func _light():
	sun.rotation_degrees = [Vector3(-51,-38,0),Vector3(-22,47,0),Vector3(-39,143,0)][sun_time]
	sun.light_color = Color(["ffe8c4","ffba70","c4d8ff"][sun_time])
	sun.light_energy = [.85,.97,.32][sun_time]
	camera.environment.ambient_light_color = Color(["dae6ff","f4d1ce","c7bcff"][sun_time])
	camera.environment.ambient_light_energy = [.53,.49,.32][sun_time]
	camera.environment.fog_light_color = Color(["f3e6d6","ffc790","b8a6e1"][sun_time])

func _sow():
	# A small display plinth away from the path. The book uses the same bike,
	# animation and camera, without spending another render pass on a preview.
	var display := KIT.new()
	add_child(display)
	display.position = Vector3.RIGHT * 600.0
	display.rod(-UP*.15,Vector3.ZERO,1.57,"659f86")
	display.rod(-UP*.18,-UP*.088,1.61,"ffb947")
	display.rod(-UP*.29,-UP*.18,1.57,"346a5a")
	display.shade(UP*.006,2.85,2.75)
	display.finish()
	var model := KIT.new()
	for i in 8:
		var a := i*PI/4
		model.ball(Vector3(.128*cos(a),.128*sin(a),0),Vector3(.098,.059,.052),"fff8d1",Basis(Vector3.BACK,a))
	model.ball(Vector3.ZERO,Vector3(.102,.102,.083),"ffae17")
	model.finish()
	for i in range(4,int(valley.length)-2,5):
		var blossom := model.duplicate() as Node3D
		add_child(blossom)
		var offset := 1.16*sin(i*.157)
		var high := i%7==0
		blossom.position = valley.at(i,offset)+UP*(1.65 if high else .57)
		blooms.append({"d":i,"lane":offset,"high":high,"object":blossom,"regrow":0.0})
	model.free()
	for i in 36:
		var petal := KIT.new()
		petal.puff(Vector3.ZERO,Vector3(.061,.015,.033),["fff2b8","ff8871","ffba34"][i%3])
		petal.finish()
		add_child(petal)
		particles.append(petal)

func _note(message: String):
	toast = message
	ttl = 3.6

func _sound(clip: String, pitch := 1.0):
	var path := "res://assets/v2/audio/"+clip+".ogg"
	if not ResourceLoader.exists(path): return
	var sound := AudioStreamPlayer.new()
	sound.stream = load(path)
	sound.bus = "SFX"
	sound.volume_db = -10
	sound.pitch_scale = pitch
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()

func _place():
	var best := INF
	current = {}
	for stop in valley.stops:
		var delta: float = stop.d-d
		if absf(delta) < minf(4.3,best):
			current = stop
			best = absf(delta)

func travel(where: float):
	heading = -1 if where>=valley.length-1 else 1
	d = clampf(where,0,valley.length)
	lane = 0
	speed = 0
	jump = 0
	page = ""
	ttl = 0
	_place()
	update_view(0)
	store_trip()

func enter_book():
	page = "book"
	speed = 0
	var best := INF
	for i in valley.stops.size():
		var dist := absf(valley.stops[i].d-d)
		if dist < best:
			best = dist
			selected = i

func action(key: String):
	if key=="back" or key=="menu":
		if key=="menu" and page=="thanks": enter_book()
		elif page=="history": page = "book"
		elif page=="": enter_book()
		else: page = ""
		return
	if page=="book":
		match key:
			"up","down":
				selected = posmod(selected+(-1 if key=="up" else 1),valley.stops.size()+2)
			"ok":
				travel(valley.stops[selected].d if selected<valley.stops.size() else (valley.length if selected==valley.stops.size() else valley.span))
			"bell":
				if selected<valley.stops.size() and valley.stops[selected].id in friends: page = "history"
			"left","right":
				paint = posmod(paint+(1 if key=="right" else -1),gifts.size()+1)
				_dress()
			"reverse":
				rider_style = (rider_style+1)%4
				_dress()
			"sun":
				sun_time = (sun_time+1)%3
				_light()
		return
	if page=="hello":
		if key=="ok":
			page = "reply"
			current.actor.react(true)
			if current.id not in friends:
				friends.append(current.id)
				_sound("victory_chime" if friends.size()==10 else "ui_confirm")
				store_trip()
		return
	if page=="reply":
		if key=="bell" and current.id not in gifts and flowers>=3:
			flowers -= 3
			gifts.append(current.id)
			paint = gifts.size()
			_dress()
			_sound("victory_chime")
			store_trip()
			page = "thanks"
			current.actor.receive()
			current.actor.react(true,true)
		elif key=="ok": page = ""
		return
	if page=="thanks":
		if key=="ok": page = ""
		return
	if page!="": return
	if key=="reverse":
		heading *= -1
		speed = 0
		_place()
		update_view(0)
	elif key=="ok" and jump<=0:
		jump = .76
	elif key=="bell":
		if not current.is_empty():
			speed = 0
			jump = 0
			page = "hello"
			current.actor.react(false)
		elif bell_cooldown<=0:
			bell_cooldown = .6
			_sound("bicycle_bell")
			for b in blooms:
				if absf(b.d-d)<3.1 and not b.high: _pick(b)

func _pick(b: Dictionary):
	if b.regrow>0 or flowers>=99: return
	flowers += 1
	b.regrow = 36.0
	b.object.visible = false
	_sound("ui_confirm",[1.0,1.125,1.25,1.5,1.67][flowers%5])
	if flowers==3: _note("Three flowers make a bouquet. Give one after a chat!")

func advance(dt: float, throttle: float, brake: float, steer: float):
	if page!="": return
	ttl -= dt
	bell_cooldown -= dt
	time_since_save += dt
	if time_since_save>=12: store_trip()
	var target := throttle*6.75
	speed = move_toward(speed,target if brake<.1 else 0.0,dt*(14.0 if brake>.1 else (4.9 if target>speed else 2.2)))
	var old := d
	d = clampf(d+speed*heading*dt,0,valley.length)
	if d==0 or d==valley.length:
		speed = 0
		if old!=d:
			_note("Tea at the café  ·  Turn around for the trip home" if d else "Heritage Green  ·  Turn around to head south")
			_sound("bird_wren_1")
	var step := absf(d-old)
	total += step
	lane = clampf(lane+steer*heading*dt*3.5,-1.44,1.44)
	roll = lerpf(roll,-steer*.16*speed/6.75,1-exp(-dt*6))
	jump = maxf(0,jump-dt)
	bike.ride(step,t)
	_place()
	for b in blooms:
		if b.regrow>0:
			b.regrow -= dt
			if b.regrow>0: continue
		var obj: Node3D = b.object
		obj.visible = absf(b.d-d)<27
		if not obj.visible: continue
		obj.rotation.y = yaw+sin(t*2+b.d)*.41
		obj.rotation.z = t*.58+b.d
		if (step>0 or jump>0 or absf(steer)>.1) and absf(b.d-d)<.84 and absf(b.lane-lane)<.73 and (not b.high or jump>.1 and jump<.7): _pick(b)
	for i in particles.size():
		var a := t*.42+i*3.71
		particles[i].position = valley.at(d+heading*(i*.43-3.0),sin(a)*3.14)+UP*fposmod(1.9*i-t*.67,5.)
		particles[i].rotation = Vector3(t+i,a*3,a)

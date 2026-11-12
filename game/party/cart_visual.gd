extends Node3D
# A round-scoped appearance lease. The rider keeps the proven rolling controller;
# only its borrowed board geometry is hidden and every visibility flag is restored.
var rider_ref: WeakRef
var color := Color("f0a45b")
var cart: Node3D
var _visual: WeakRef
var _hidden: Array = []
var _wheels: Array = []
var style := "basket"

func start(rider: Node3D, tint: Color, appearance := "basket"):
 rider_ref=weakref(rider); color=tint;style=appearance
 _install()

func _restore():
 for entry in _hidden:
  var node=entry.ref.get_ref()
  if is_instance_valid(node): node.visible=entry.visible
 _hidden.clear()
 if is_instance_valid(cart): cart.free()
 cart=null; _wheels.clear()

func _exit_tree(): _restore()

func _install():
 var rider=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(rider) or not is_instance_valid(rider.get("visual")): return
 var visual: Node3D=rider.visual
 _restore(); _visual=weakref(visual)
 # _build_visual adds the main rider first, then its optional LOD rider. Vehicle
 # imports, board detail and their lamps follow those two actor roots.
 var actor: Node=visual.get_child(0) if visual.get_child_count()>0 else null
 for child in visual.get_children():
  if not child is Node3D or child==actor or child==rider.get("rider_lod1"): continue
  _hidden.append({"ref":weakref(child),"visible":child.visible}); child.visible=false
 cart=Node3D.new(); cart.name="PartyShoppingCart"; visual.add_child(cart)
 _racing_cart() # the only style left: the Cup soapbox (the shopping-cart basket went with cart_race)

func _racing_cart():
 cart.name="GreenvilleSoapbox"
 # One merged body per material and four shared rotating tires. Six carts
 # remain inexpensive in split views, with no per-wire meshes or lights.
 var art: Script=load("res://party/arena_art.gd")
 var painted: Array=[art._part(art._box(Vector3(.95,.14,1.55)),Vector3(0,.10,-.35)),art._part(art._box(Vector3(.84,.32,.38)),Vector3(0,.30,-.98))]
 for side in [-1.0,1.0]:
  painted.append(art._part(art._box(Vector3(.12,.24,1.10)),Vector3(side*.46,.23,-.22)))
 art._batch(cart,painted,art.mat("wood",color))
 var axles: Array=[]
 for z in [-.88,.20]: axles.append(art._part(art._box(Vector3(1.26,.07,.07)),Vector3(0,.02,z)))
 axles.append(art._part(art._box(Vector3(.10,.48,.10)),Vector3(0,.48,-.54),Vector3.ONE,Vector3(.25,0,0)))
 axles.append(art._part(art._box(Vector3(.52,.055,.055)),Vector3(0,.72,-.60)))
 art._batch(cart,axles,art.mat("metal",Color("d7e3df")))
 var tire:=CylinderMesh.new();tire.top_radius=.22;tire.bottom_radius=.22;tire.height=.13;tire.radial_segments=12
 tire.material=art.mat("rubber",Color("263a41"))
 for side in [-1.0,1.0]:
  for z in [-.88,.20]:
   var wheel:=MeshInstance3D.new();wheel.mesh=tire;wheel.position=Vector3(side*.60,.01,z);wheel.rotation.z=PI*.5;cart.add_child(wheel);_wheels.append(wheel)
 art._batch(cart,[art._part(art._box(Vector3(.42,.24,.035)),Vector3(0,.31,-1.19))],art.mat("metal",Color("f5efd0")))

func _process(dt: float):
 var rider=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(rider): queue_free(); return
 if style=="racing" and str(rider.party_stats.get("race_vehicle",""))!="cart":queue_free();return
 var visual: Node3D=rider.get("visual")
 if not is_instance_valid(visual): return
 if not _visual or _visual.get_ref()!=visual: _install()
 if not is_instance_valid(cart): return
 for wheel in _wheels:
  if is_instance_valid(wheel): wheel.rotate_object_local(Vector3.UP,-float(rider.speed)*dt/.15)
 cart.rotation.z=sin(Time.get_ticks_msec()*.012+float(rider.get_instance_id()%17))*.025*clampf(absf(float(rider.speed))/8,0,1)

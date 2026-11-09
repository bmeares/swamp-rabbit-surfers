extends SceneTree
# Real factory geometry, camera framing, independent carousel callbacks and
# cached texture ownership. Native captures review the actual rendered pixels.
var PREVIEW: Script
var PICKER: Script
var STATS: Script
var RULES: Script
var checks:=0
var failures:=0
var changes: Array=[]
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("CUP_PICKER ","PASS " if ok else "FAIL ",label)
func run():
 PREVIEW=load("res://party/vehicle_preview.gd");PICKER=load("res://party/vehicle_picker.gd")
 STATS=load("res://party/vehicle_stats.gd");RULES=load("res://party/vehicle_rules.gd")
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var stage:=Node3D.new();root.add_child(stage)
 var camera:=Camera3D.new();stage.add_child(camera)
 var measured: Dictionary={}
 for key: String in RULES.RACE_CHOICES:
  var model: Node3D=PREVIEW.model(key);stage.add_child(model)
  var box: AABB=PREVIEW.bounds(model);PREVIEW.frame(camera,box)
  var meshes:=model.find_children("*","MeshInstance3D",true,false)
  check(not meshes.is_empty() and box.size.is_finite() and box.size.x>.1 and box.size.y>.025 and box.size.z>.3,key+" uses actual production vehicle geometry")
  var visible:=true
  for corner in 8:
   var point: Vector3=camera.global_transform.affine_inverse()*box.get_endpoint(corner)
   visible=visible and absf(point.y)<camera.size*.5 and absf(point.x)<camera.size*.8 and -point.z>camera.near and -point.z<camera.far
  check(visible,key+" entire model fits the thumbnail camera")
  measured[key]={"meshes":meshes.size(),"bounds":str(box),"height":camera.size,"profile":RULES.race_profile(key)}
  model.free()
 check(measured.cart.meshes==7 and measured.cargo_bike.meshes>measured.bike.meshes,"soapbox uses race geometry and cargo includes actual rack")
 var renderer: Node=PREVIEW.new();root.add_child(renderer)
 var image:=Image.create(2,2,false,Image.FORMAT_RGBA8);image.fill(Color("59ba9f"))
 var bike_texture:=ImageTexture.create_from_image(image);image.fill(Color("d7aa64"));var cart_texture:=ImageTexture.create_from_image(image)
 PREVIEW.cache.bike=bike_texture;PREVIEW.cache.cart=cart_texture
 var first: Control=PICKER.new();root.add_child(first);first.setup(renderer,1.0,"bike",func(v):changes.append([1,v]))
 var second: Control=PICKER.new();root.add_child(second);second.setup(renderer,1.0,"cart",func(v):changes.append([2,v]))
 first.cycle(-1)
 check(first.vehicle()==RULES.RACE_CHOICES.back() and second.vehicle()=="cart" and changes==[[1,RULES.RACE_CHOICES.back()]],"left wraps only the owning picker and emits exactly one callback")
 first.cycle(1);second.next.pressed.emit()
 check(first.vehicle()=="bike" and second.vehicle()=="bmx" and changes.back()==[2,"bmx"],"right button selects the real next ride without changing another seat")
 first.set_vehicle("cart")
 check(first.preview.texture==cart_texture and changes.size()==3,"programmatic refresh uses cached actual selection without committing a draft")
 first.set_vehicle("bike");renderer._apply("cart")
 check(first.preview.texture==bike_texture,"late previous-vehicle completion cannot overwrite a newer selection")
 check(renderer.get_child_count()==0 and renderer.queue.is_empty(),"cached or headless previews retain no live renderer")
 var all_ratios:=true
 for key: String in RULES.RACE_CHOICES:
  all_ratios=all_ratios and STATS.ratios(key).all(func(v):return v>0 and v<=1)
 check(all_ratios and STATS.ratios("ebike")[0]>STATS.ratios("skates")[0] and STATS.ratios("skates")[2]>STATS.ratios("ebike")[2],"fixed stat scales honestly compare faster straights and stronger corner grip")
 check(PICKER.stat_line("bmx").contains("3 air hops") and PICKER.stat_line("ebike").contains("1 air hop"),"displayed hop counts use the same race profiles as actual riders")
 var minimum_growth:=INF;var old_speed: Array=[16.2,17.3,15.4,16.6,15.8,16.0,17.0,16.1,15.9]
 for i in RULES.RACE_CHOICES.size():minimum_growth=minf(minimum_growth,float(RULES.race_profile(RULES.RACE_CHOICES[i]).speed)/old_speed[i])
 check(minimum_growth>=1.249 and RULES.race_profile("ebike").speed*1.35<42,"every Cup ride is 25 percent faster while boosted speed remains within unchanged tracking limits")
 root.size=Vector2i(390,844);first.position=Vector2(16,16);first.size.x=358
 for i in 3:await process_frame
 check(first.get_combined_minimum_size().x<=358 and first.previous.custom_minimum_size.x>=44,"full picker has usable targets and fits a narrow phone editor")
 first.free();second.free();renderer.free();stage.free();PREVIEW.cache.clear()
 FileAccess.open("user://cup-vehicle-picker.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"models":measured},"\t"))
 print("CUP_PICKER_RESULT ",checks," checks ",failures," failures");quit(int(failures>0))

extends SceneTree
# Native/software-rendered visual evidence. No production source replacement,
# save edits, sound listening, performance claims or hardware GPU assumptions.
var failures:=0
var checks:=0
var out:=""
var rows: Array=[]
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("VEHICLE_NATIVE ","PASS " if ok else "FAIL ",label)
func run():
 if DisplayServer.get_name()=="headless":push_error("This capture requires an actual display renderer");quit(2);return
 out=ProjectSettings.globalize_path("res://../build/b91/vehicle-preview-native")
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(out)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 AudioServer.set_bus_mute(0,true)
 root.size=Vector2i(1280,960)
 var rules: Script=load("res://party/vehicle_rules.gd")
 var previews: Node=load("res://party/vehicle_preview.gd").new();root.add_child(previews)
 var background:=ColorRect.new();background.color=Color("102a23");background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.add_child(background)
 var margin:=MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 for side: String in ["left","top","right","bottom"]:margin.add_theme_constant_override("margin_"+side,18)
 root.add_child(margin)
 var column:=VBoxContainer.new();column.add_theme_constant_override("separation",12);margin.add_child(column)
 var title:=Label.new();title.text="Greenville Cup · Choose your wheels";title.add_theme_font_size_override("font_size",27);column.add_child(title)
 var grid:=GridContainer.new();grid.columns=3;grid.size_flags_vertical=Control.SIZE_EXPAND_FILL
 grid.add_theme_constant_override("h_separation",12);grid.add_theme_constant_override("v_separation",12);column.add_child(grid)
 for key: String in rules.RACE_CHOICES:
  var panel:=PanelContainer.new();panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL;panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
  var style:=StyleBoxFlat.new();style.bg_color=Color("1b3b32");style.border_color=Color("477866");style.set_border_width_all(1);style.set_corner_radius_all(8);style.set_content_margin_all(10);panel.add_theme_stylebox_override("panel",style);grid.add_child(panel)
  var content:=VBoxContainer.new();content.add_theme_constant_override("separation",5);panel.add_child(content)
  var name_label:=Label.new();name_label.text=str(rules.race_profile(key).name);name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;name_label.add_theme_font_size_override("font_size",20);content.add_child(name_label)
  var image:=TextureRect.new();image.custom_minimum_size=Vector2(365,145);image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;image.size_flags_vertical=Control.SIZE_EXPAND_FILL;content.add_child(image);previews.request(image,key)
  var line:=Label.new();line.text=load("res://party/vehicle_picker.gd").stat_line(key);line.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;content.add_child(line)
  var bars: Control=load("res://party/vehicle_stats.gd").new();content.add_child(bars);bars.setup(key,1,true)
  rows.append({"vehicle":key,"target":image})
 var deadline:=Time.get_ticks_msec()+30000
 while Time.get_ticks_msec()<deadline and (previews.rendered<9 or previews.busy or not previews.queue.is_empty()):await process_frame
 for i in 3:await process_frame
 var report_rows: Array=[]
 for row: Dictionary in rows:
  var texture: Texture2D=row.target.texture
  check(texture!=null,str(row.vehicle)+" has a real rendered texture")
  var occupied:=0;var samples:=0
  if texture:
   var image:=texture.get_image()
   for y in range(0,image.get_height(),4):
    for x in range(0,image.get_width(),4):
     samples+=1
     var pixel:=image.get_pixel(x,y)
     if pixel.a>.1 and pixel.get_luminance()>.02:occupied+=1
   image.save_png(out+"/"+str(row.vehicle)+".png")
  check(occupied>40,str(row.vehicle)+" contains visible model pixels")
  report_rows.append({"vehicle":row.vehicle,"occupied":occupied,"samples":samples,"profile":rules.race_profile(row.vehicle)})
 check(previews.get_child_count()==0 and not previews.busy and previews.queue.is_empty(),"all transient model renderers are released after caching")
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(out+"/all-vehicles.png")
 var identities: Dictionary={}
 for path: String in ["res://party/vehicle_preview.gd","res://party/vehicle_picker.gd","res://party/vehicle_stats.gd","res://party/vehicle_rules.gd"]:identities[path]=FileAccess.get_sha256(path)
 FileAccess.open(out+"/report.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"rendered":previews.rendered,"sources":identities,"models":report_rows},"\t"))
 print("VEHICLE_NATIVE_RESULT ",checks," checks ",failures," failures out=",out)
 quit(int(failures>0))

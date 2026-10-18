extends SceneTree
var failures:=0
func check(ok: bool,message: String):
 print("CLIPBOARD_POSE ","PASS " if ok else "FAIL ",message)
 failures+=int(not ok)
func _initialize(): call_deferred("run")
func same_track(a: Animation, ai: int, b: Animation, bi: int) -> bool:
 if ai<0 or bi<0 or a.track_get_key_count(ai)!=b.track_get_key_count(bi): return false
 for key in a.track_get_key_count(ai):
  if a.track_get_key_time(ai,key)!=b.track_get_key_time(bi,key) or a.track_get_key_value(ai,key)!=b.track_get_key_value(bi,key): return false
 return true
func run():
 var kit=load("res://content/char_kit.gd")
 var rows: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
 var row: Dictionary=rows.filter(func(r): return r.id=="cameron_campbell")[0]
 var body: Node3D=load("res://content/content.gd").npc_body(row)
 for node in [body,body.get_meta("lod1")]:
  var ap: AnimationPlayer=node.get_meta("anim")
  var carrying:=ap.get_animation("idle_clipboard")
  for clip in ["talk","wave"]:
   var pose:=ap.get_animation(clip)
   var arms:=0
   for i in carrying.get_track_count():
    var path:=carrying.track_get_path(i)
    if not kit._clipboard_arm(path): continue
    arms+=1
    check(same_track(carrying,i,pose,pose.find_track(path,carrying.track_get_type(i))),"%s %s retains carrying track %s"%[node.name,clip,path])
   check(arms>0,"real clipboard animation has hand and arm tracks")
  # The imported shared gesture remains available to residents without a prop.
  var t: Dictionary=kit.template(kit.NPC % ("average_female_lod1" if node!=body else "average_female"))
  var bare: Node=t.bare.instantiate()
  var original: AnimationPlayer=bare.find_children("*","AnimationPlayer",true,false)[0]
  var source:=original.get_animation("talk"); var talk:=ap.get_animation("talk")
  var heads:=0
  for i in source.get_track_count():
   var path:=source.track_get_path(i)
   if path.get_subname_count()>0 and String(path.get_subname(0)) in ["head","neck"]:
    heads+=1
    check(same_track(source,i,talk,talk.find_track(path,source.track_get_type(i))),"conversation retains its head gesture")
  check(heads>0 and source!=talk,"clipboard gesture is private and retains the original head animation")
  bare.free()
 body.get_meta("lod1").free(); body.free()
 check(kit.stats().readbacks==0,"clipboard fix adds no mesh readbacks")
 print("CLIPBOARD_POSE DONE failures=",failures); quit(1 if failures else 0)

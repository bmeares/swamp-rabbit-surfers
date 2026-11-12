extends SceneTree
const ARENA = preload("res://party/arena_camera.gd")
var failures := 0
func _initialize(): call_deferred("run")
func run():
 var points: Array = []
 for i in 16:
  for height in [0.0, 3.0]:
   points.append(Vector3(cos(i * TAU / 16) * 34.0, height, sin(i * TAU / 16) * 34.0))
 points.append(Vector3(45, 9, -39))
 for size in [Vector2(1280,800), Vector2(1920,1080), Vector2(600,1000), Vector2(1000,600)]:
  var aspect: float = size.x / size.y
  for pitch in [45.0,65.0,78.0,86.0]:
   var xf: Transform3D = ARENA.fit_transform(points,aspect,deg_to_rad(pitch))
   var good := true
   var t := tan(deg_to_rad(ARENA.FOV * 0.5))
   for p: Vector3 in points:
    var local := xf.affine_inverse() * p
    good = good and local.z < 0.0 and absf(local.x / -local.z / (t * aspect)) <= ARENA.EDGE and absf(local.y / -local.z / t) <= ARENA.EDGE
   print("%s party fit %s pitch%s" % ["PASS" if good else "FAIL",size,pitch])
   if not good: failures += 1
 var helper := ARENA.new()
 root.add_child(helper)
 var right: Vector3 = helper.walk_direction(Vector2.RIGHT)
 var up: Vector3 = helper.walk_direction(Vector2.UP)
 var diagonal: Vector3 = helper.walk_direction(Vector2(1,-1))
 var stable: bool = right.is_equal_approx(Vector3.RIGHT) and up.is_equal_approx(Vector3.FORWARD) and is_equal_approx(diagonal.length(),1.0)
 print("%s fixed heading screen controls" % ("PASS" if stable else "FAIL"))
 if not stable: failures += 1
 helper.free()
 var coop: Node = load("res://coop/coop.gd").new()
 root.add_child(coop)
 var original_shared: bool = coop.shared
 var originals: Array = []
 var tag_originals: Array = []
 for i in 6:
  var vp := SubViewport.new()
  coop.add_child(vp)
  vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if i % 2 == 0 else SubViewport.UPDATE_WHEN_VISIBLE
  originals.append(vp.render_target_update_mode)
  var tag := Label3D.new()
  tag.pixel_size = 0.002 + float(i) * 0.0001
  coop.add_child(tag)
  tag_originals.append(tag.pixel_size)
  if i == 0:
   coop._p1 = {"vp":vp}
   coop._p1_tag = tag
  else: coop.members.append({"index":i+1,"rider":null,"view":{"vp":vp},"tag":tag})  # real members carry index (2-6); coop._exit_tree releases its actions
 coop.set_party_view(1)
 var disabled: bool = coop._p1.vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
 for member in coop.members: disabled = disabled and member.view.vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
 print("%s shared arena disables every retained split render" % ("PASS" if disabled else "FAIL"))
 if not disabled: failures += 1
 var tags_scaled: bool = is_equal_approx(coop._p1_tag.pixel_size,tag_originals[0]*0.25)
 for i in coop.members.size(): tags_scaled = tags_scaled and is_equal_approx(coop.members[i].tag.pixel_size,tag_originals[i+1]*0.25)
 print("%s shared labels scale below rider silhouettes" % ("PASS" if tags_scaled else "FAIL"))
 if not tags_scaled: failures += 1
 coop.set_party_view(-1)
 var restored: bool = coop.shared == original_shared and coop._p1.vp.render_target_update_mode == originals[0]
 for i in coop.members.size(): restored = restored and coop.members[i].view.vp.render_target_update_mode == originals[i+1]
 print("%s exact render mode and preference restoration" % ("PASS" if restored else "FAIL"))
 if not restored: failures += 1
 var tags_restored: bool = is_equal_approx(coop._p1_tag.pixel_size,tag_originals[0]) and coop._p1_tag.position.is_equal_approx(Vector3.ZERO)
 for i in coop.members.size(): tags_restored = tags_restored and is_equal_approx(coop.members[i].tag.pixel_size,tag_originals[i+1])
 print("%s label sizes restore exactly" % ("PASS" if tags_restored else "FAIL"))
 if not tags_restored: failures += 1
 coop.free()
 quit(failures)

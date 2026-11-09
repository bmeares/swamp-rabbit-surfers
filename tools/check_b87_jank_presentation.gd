extends "res://../tools/check_b81_party_ui.gd"

func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("JANK87_PRESENT ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":"local2"}]
 while crew.size()<6:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("greenville_race","unity",{"format":"practice","participants":crew}),"actual six-rider round starts")
 freeze();party.state.roster["1"].name="Zoë Rabbit";party.state.roster.local2.name="Long Greenville"
 var original: Dictionary=party.state.roster.duplicate(true)
 tags.sync(party.state.roster,party._riders(),main.local_riders())
 var order: Array=party.state.roster.keys();var valid:=true
 for id: String in order:
  var tag: Label3D=tags.labels[id]
  valid=valid and tag.text==str(order.find(id)+1) and not tag.fixed_size and tag.font_size==28 and is_equal_approx(tag.pixel_size,.006) and tag.visibility_range_begin==3.0 and tag.outline_size==6 and tag.modulate==tags.COLORS[order.find(id)]
 check(valid,"all racers have compact world-scaled numbers matching map colors")
 check(party.state.roster==original and party.participant_name("1")=="Zoë Rabbit" and party.participant_name("local2")=="Long Greenville","compact overhead markers retain custom roster/result identities and authoritative state")
 var track: Node=party._game_module()._venue.track
 var visual: MeshInstance3D=track.get_node("RaceAsphalt")
 var collision_faces: PackedVector3Array=track.get_node("RaceRoadCollision").get_child(0).shape.get_faces()
 var visible_faces: PackedVector3Array=visual.mesh.get_faces()
 var triangle_match:=collision_faces.size()==visible_faces.size();var maximum_error:=0.0
 if triangle_match:
  for i in collision_faces.size():maximum_error=maxf(maximum_error,collision_faces[i].distance_to(visible_faces[i]))
 check(track._faces.size()==track.center.size()*6 and triangle_match and maximum_error<.001,"rendered asphalt and raised shortcuts match all collision triangles to sub-millimeter precision",{"collision":collision_faces.size(),"visible":visible_faces.size(),"maximum_error_m":maximum_error})
 check(visual.material_override.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,"road uses mipmapped anisotropic sampling at grazing angles")
 var image: Image=visual.material_override.albedo_texture.get_image()
 if image!=null:check(image.has_mipmaps() and image.get_width()==64 and image.get_height()==64,"procedural asphalt has the full mip chain without added texture resolution")
 var source:=GDScript.new();source.source_code='extends "res://party/racing_dashboard.gd"\nvar calls: Array=[]\nfunc _text(at: Vector2,value: String,pixels: int,color:=PAPER,width:=-1.0):calls.append({"at":at,"value":value,"pixels":pixels})\n'
 check(source.reload()==OK,"actual dashboard text recorder compiles")
 var dashboard: Control=source.new()
 for size_value: Vector2 in [Vector2(1280,800),Vector2(640,800),Vector2(640,360)]:
  var rect: Rect2=dashboard.map_rect(Rect2(Vector2.ZERO,size_value));var slot:=Rect2(Vector2(rect.position.x-65,rect.end.y-58),Vector2.ONE*58)
  for item: String in dashboard.ITEM_NAMES:
   var title: String=dashboard.ITEM_NAMES[item];dashboard._right(Vector2(slot.end.x,slot.position.y-7),title,10)
   var call: Dictionary=dashboard.calls.back();var width:=ThemeDB.fallback_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,10).x
   check(call.at.x>=0 and call.at.x+width<=rect.position.x-6.9,"held "+title+" label stays left of map at "+str(size_value))
 dashboard.free()
 party.state.kind="soccer";tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(tags.labels["1"].text=="Zoë Rabbit" and tags.labels.local2.text=="Long Greenville" and tags.labels["1"].fixed_size and tags.labels["1"].font_size==36 and tags.labels["1"].visibility_range_begin==0 and tags.labels["1"].outline_size==10 and is_equal_approx(tags.labels["1"].pixel_size,.001),"leaving racing restores full readable shared-arena names and original label sizing")
 var original_tag:=Label3D.new();original_tag.name="CoopTag";main.me().add_child(original_tag)
 party.state.kind="manhunt";party.state.phase="countdown";tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(tags.labels.values().all(func(tag):return not tag.visible) and not original_tag.visible,"Manhunt countdown hides participant and original co-op tags above cover")
 party.state.phase="playing";tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(tags.labels.values().all(func(tag):return not tag.visible) and party.participant_name("1")=="Zoë Rabbit","active Manhunt keeps names hidden while roster identity remains available")
 party.state.phase="results";tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(tags.labels.values().all(func(tag):return tag.visible) and tags.labels["1"].text=="Zoë Rabbit","Manhunt results restore full world identities")
 party.state.phase="playing";party.state.kind="soccer";tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(tags.labels.values().all(func(tag):return tag.visible),"switching from hiding to another event restores every participant label")
 tags.restore_tags();check(original_tag.visible,"restoring the label lease also restores the original co-op tag")
 await clear();print("JANK87_PRESENT_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

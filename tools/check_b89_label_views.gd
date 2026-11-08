extends "res://../tools/check_b81_party_ui.gd"
const FP=preload("res://player/first_person_visual.gd")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("LABEL89_VIEWS ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func visible_to(label: VisualInstance3D,camera: Camera3D) -> bool:return label.visible and (label.layers&camera.cull_mask)!=0
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 var locals: Array=main.local_riders();var cards: Array=[];var body_layers: Dictionary={}
 for actor: Node3D in locals:
  actor._build_visual();actor.cam=Camera3D.new();actor.add_child(actor.cam)
  FP.apply(actor,false);body_layers[party._id(actor)]=actor.visual.find_children("*","MeshInstance3D",true,false).map(func(mesh):return mesh.layers)
  var original:=Label3D.new();original.name="CoopTag";actor.add_child(original)
  cards.append({"type":"human","id":party._id(actor)})
 check(party.start_round("shootout","unity",{"format":"practice","participants":cards,"arena_camera":"split"}),"actual two-seat Foam scene starts")
 freeze();party.state.phase="playing";party._prepare();freeze()
 for actor: Node3D in locals:party.state.roster[party._id(actor)].shield=2.4
 tags.sync(party.state.roster,party._riders(),locals)
 var first: Node3D=locals[0];var second: Node3D=locals[1]
 var a: Label3D=tags.labels[party._id(first)];var b: Label3D=tags.labels[party._id(second)]
 check(a.text.ends_with("SAFE") and b.text.ends_with("SAFE"),"both real protected labels include SAFE")
 check(not visible_to(a,first.cam) and visible_to(b,first.cam),"P1 hides its own name and SAFE while seeing P2")
 second.cam.cull_mask=FP.camera_mask(second,first.cam.cull_mask)
 check(not visible_to(b,second.cam) and visible_to(a,second.cam),"mirrored P2 mask restores P1 and hides only P2")
 check(a.layers==FP.head_layer(first) and b.layers==FP.head_layer(second) and a.layers!=b.layers,"local labels use distinct reserved owner layers in third person")
 for actor: Node3D in locals:
  check(actor.visual.find_children("*","MeshInstance3D",true,false).map(func(mesh):return mesh.layers)==body_layers[party._id(actor)],"third-person body layers remain unchanged for "+party._id(actor))
 # Stage the group in clear space: Foam's protected returns can correctly
 # trigger the arena camera's obstruction/spread fallback before mask testing.
 first.global_position=Vector3(-2,0,100);second.global_position=Vector3(2,0,100)
 party._arena_camera.stop();party.set_camera_view("shared");party._arena_camera.sync()
 check(party._arena_camera.enabled() and visible_to(a,party._arena_camera.camera) and visible_to(b,party._arena_camera.camera),"actual shared arena camera retains both names and SAFE labels",{"enabled":party._arena_camera.enabled(),"fallback":party._arena_camera.fallback_reason,"mask":party._arena_camera.camera.cull_mask if party._arena_camera.enabled() else -1})
 party.set_camera_view("split");party._arena_camera.sync()
 var duplicate: Node=load("res://party/participant_labels.gd").new();duplicate.party=party;party.add_child(duplicate);duplicate.set_process(false)
 duplicate.sync(party.state.roster,party._riders(),locals);duplicate.free()
 check(not visible_to(a,first.cam) and first.has_meta(FP.PARTY_LABEL_OWNERS),"removing another label presenter keeps the active owner's exclusion")
 tags.sync(party.state.roster,party._riders(),[first])
 check(b.layers==1 and not second.has_meta(FP.PARTY_LABEL_OWNERS) and (second.cam.cull_mask&FP.HEAD_LAYERS)==FP.HEAD_LAYERS,"losing local ownership removes its label metadata and restores the camera mask")
 tags.sync(party.state.roster,party._riders(),locals)
 FP.apply(first,true)
 check((first.cam.cull_mask&FP.head_layer(first))==0,"Party labels preserve ordinary first-person owner culling")
 tags.restore_tags()
 check(not first.has_meta(FP.PARTY_LABEL_OWNERS) and not second.has_meta(FP.PARTY_LABEL_OWNERS),"label cleanup removes every temporary owner record")
 check((first.cam.cull_mask&FP.head_layer(first))==0,"cleanup keeps first-person body culling active")
 FP.apply(first,false);FP.apply(second,false)
 check((first.cam.cull_mask&FP.HEAD_LAYERS)==FP.HEAD_LAYERS and (second.cam.cull_mask&FP.HEAD_LAYERS)==FP.HEAD_LAYERS,"third-person cleanup restores all reserved camera layers")
 check(first.get_node("CoopTag").visible and second.get_node("CoopTag").visible,"cleanup restores the original exploration tags")
 tags.sync(party.state.roster,party._riders(),locals);tags.free();tags=null
 check(not first.has_meta(FP.PARTY_LABEL_OWNERS) and not second.has_meta(FP.PARTY_LABEL_OWNERS) and (first.cam.cull_mask&FP.HEAD_LAYERS)==FP.HEAD_LAYERS,"freeing the presenter also clears metadata and masks")
 await clear();print("LABEL89_VIEWS_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)

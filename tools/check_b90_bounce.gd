extends "res://../tools/check_b88_bounce_bump.gd"
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2);party.name="Party"
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":"local2"}]
 check(party.start_round("platform_climb","unity",{"format":"practice","participants":crew}),"contact competition starts")
 freeze();party.state.phase="playing";party._prepare();freeze();game=party._game_module()
 var a: Node3D=main.me();a._build_visual();game.prepare_rider(a,party.state.roster["1"])
 var at: Vector3=game.pads[0].at+Vector3.UP*7
 pair(at,Vector3.RIGHT*10,Vector3.ZERO,3.1);clock_step()
 check(party.state.roster["1"].points==1,"visible padded near miss now produces a physical contact")
 pair(at,Vector3.RIGHT*10,Vector3.ZERO,3.5);clock_step(1)
 check(party.state.roster["1"].points==1,"outside the actual spheres never scores")
 var bumper: Node=a.get_node("PartyBounceBumper")
 var bubble: MeshInstance3D=bumper.shell.get_node("ContactBubble")
 check(is_equal_approx(bubble.mesh.radius,game._bumps.RADIUS) and bubble.material_override.albedo_color.a<.2,"transparent bubble matches the swept contact radius")
 clock_step(.1)
 check(party.state.roster["1"].points==1,"spheres cannot farm repeated points")
 await clear();game=null;quit(int(failures>0))

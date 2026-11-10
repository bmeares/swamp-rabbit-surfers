extends SceneTree
var fails:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 print("B92_GUEST ","PASS " if ok else "FAIL ",label);fails+=int(not ok)
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 var fixture=load("res://../tools/check_guest_wardrobe.gd")
 var host: Node3D=fixture.Host.new();host.name="Main";root.add_child(host)
 host.rider=fixture.Rider.new();host.add_child(host.rider)
 var coop: Node=load("res://../tools/guest_wardrobe_fixture.gd").CoopProbe.new();coop.main=host;host.coop=coop;host.add_child(coop)
 var player=load("res://player/player.gd");var gear=load("res://player/gear_visuals.gd")
 var party: Dictionary=player.normalize({"build":"female","skin_tone":5,"hair":"bob","hair_colour":3,"gear":{"costume":"party_costume_robot","head":"party_hat_wizard"}})
 var guest: Node3D=load("res://../tools/guest_wardrobe_fixture.gd").Rider.new();coop.add_child(guest)
 var member: Dictionary={"index":2,"device":1,"slot":0,"save":{},"appearance":party.duplicate(true),"rider":guest}
 coop.members.append(member)
 var before: Dictionary=host.save.duplicate(true)
 host.party_session=true;set_meta("coop_pending",[{"device":1,"slot":0,"appearance":party.duplicate(true)}]);coop.restore_pending()
 check(gear.equipped(member.appearance,"costume")=="party_costume_robot" and guest.appearance==member.appearance,"Party restores the guest's costume")
 host.party_session=false;set_meta("coop_pending",[{"device":1,"slot":0,"appearance":party.duplicate(true)}]);coop.restore_pending()
 check(gear.equipped(member.appearance,"costume")=="" and gear.equipped(guest.appearance,"head")=="","returning to Story removes Party wear from guest and rider")
 check(member.appearance.build=="female" and member.appearance.skin_tone==5 and member.appearance.hair=="bob" and member.appearance.hair_colour==3,"Story transition preserves body, skin and hair")
 check(host.save==before,"guest transition does not change host save")
 check(gear.equipped(party,"costume")=="party_costume_robot","Story cleanup preserves the Party appearance source")
 host.free();await process_frame
 print("B92_GUEST RESULT failures=",fails);quit(int(fails>0))

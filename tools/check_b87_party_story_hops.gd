extends SceneTree
# Exercise the real Story update against all racing profiles and the live HUD helper.
const VEHICLES=preload("res://party/vehicle_rules.gd")
var checks:=0
var failures:=0

class Rider extends Node3D:
	signal air_hopped
	signal hops_refreshed
	var air_hops_max:=0
	var air_hops_used:=0
	var party_stats: Dictionary={}
	var rider_skel: Skeleton3D

class MainFixture extends Node:
	var rider: Node3D
	var save: Dictionary={"rabbit_ears":["story_1","story_2","story_3"]}
	var econ: Dictionary={}
	func me() -> Node3D:return rider

class SecretsFixture extends Node:
	var main: Node
	var data: Dictionary={}
	func can_collect(_rider: Node) -> bool:return false
	func commit(value: Dictionary,_message: String):main.save=value
	func toast(_title: String,_value: String,_description: String):pass

func check(ok: bool,label: String):
	checks+=1
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)

func _initialize():call_deferred("run")

func run():
	# Load after autoloads register ControllerUI, as a real Main scene does.
	var ears_script: Script=load("res://explore/rabbit_ears.gd")
	var dashboard: Script=load("res://party/racing_dashboard.gd")
	# This progression fixture does not test SFX or launch async Ogg decoding on exit.
	var audio: Node=root.get_node_or_null("Audio")
	if audio:audio.name="HopGuardAudio"
	var main:=MainFixture.new();root.add_child(main)
	var rider:=Rider.new();main.rider=rider;main.add_child(rider)
	var sec:=SecretsFixture.new();sec.main=main;main.add_child(sec)
	var ears: Node3D=ears_script.new();ears.main=main;ears.sec=sec;main.add_child(ears);ears.set_physics_process(false)
	ears._physics_process(1.0/60)
	check(rider.air_hops_max==3,"Story applies three owned ears")
	ears.grant("story_4");ears._physics_process(1.0/60)
	check(rider.air_hops_max==4 and ears.count()==4,"A real Story ear grant immediately increases hops")
	ears.grant("story_4");ears._physics_process(1.0/60)
	check(rider.air_hops_max==4,"Repeated Story grant stays idempotent")
	main.save.rabbit_ears=[]
	for index in 16:main.save.rabbit_ears.append("story_%d"%index)
	ears._physics_process(1.0/60)
	check(rider.air_hops_max==ears_script.TOTAL,"Story retains the fourteen-ear cap")
	for vehicle: String in VEHICLES.RACE_CHOICES:
		var stats: Dictionary=VEHICLES.race_profile(vehicle)
		rider.party_stats=stats.duplicate(true);rider.air_hops_max=int(stats.hops)
		# The Story callback runs after Party preparation in the observed retail bug.
		for index in 3:ears._physics_process(1.0/60)
		check(rider.air_hops_max==int(stats.hops) and rider.party_stats==stats,vehicle+" keeps its actual Party hop budget and stats")
		check(int(dashboard.hop_state(rider).maximum)==int(stats.hops),vehicle+" dashboard matches the advertised hop count")
		# A Story upgrade during the round must remain stored without changing the match.
		main.save.rabbit_ears=["story_1","story_2","story_3"]
		ears.grant("new_ear_"+vehicle);ears._physics_process(1.0/60)
		check(ears.count()==4 and rider.air_hops_max==int(stats.hops),vehicle+" is isolated from Story upgrades during the round")
	rider.party_stats={"flight":true};rider.air_hops_max=0
	ears._physics_process(1.0/60)
	check(rider.air_hops_max==0,"A nonempty Party loadout without a hops key still owns its zero-hop budget")
	rider.party_stats={"hops":1};rider.air_hops_max=1
	ears._physics_process(1.0/60)
	check(rider.air_hops_max==1,"Non-racing Party rounds retain their own hop budget")
	rider.party_stats.clear();ears._physics_process(1.0/60)
	check(rider.air_hops_max==4,"Leaving Party resumes the latest Story upgrades")
	main.save.rabbit_ears=[];ears._physics_process(1.0/60)
	check(rider.air_hops_max==0,"A Story save with no ears returns to no air hops")
	main.queue_free();await process_frame
	if audio:audio.name="Audio"
	print("RESULT ",checks-failures,"/",checks," Party/Story hop checks")
	quit(1 if failures else 0)

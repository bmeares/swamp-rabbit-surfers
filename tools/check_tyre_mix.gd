# Focused P20 audio path: asphalt-only bus/trim, speed rise, and a stable 0.3 s
# surface transition. Run: godot --headless --path game -s ../tools/check_tyre_mix.gd
extends SceneTree

func _initialize() -> void:
	await process_frame
	var a: Node = root.get_node("Audio")
	var bi := AudioServer.get_bus_index("AsphaltTyre")
	var bus_ok: bool = bi > AudioServer.get_bus_index("Vehicle") and AudioServer.get_bus_send(bi) == "Vehicle"
	bus_ok = bus_ok and AudioServer.get_bus_effect_count(bi) == 1
	var effect: AudioEffect = AudioServer.get_bus_effect(bi, 0) if bi >= 0 and AudioServer.get_bus_effect_count(bi) > 0 else null
	bus_ok = bus_ok and effect is AudioEffectLowPassFilter and absf((effect as AudioEffectLowPassFilter).cutoff_hz - 1800.0) < 0.1
	bus_ok = bus_ok and a.loops.tire_asphalt.bus == "AsphaltTyre" and a.loops.tire_grass.bus == "GrassTyre"
	var slow: float = a.tire_gain(2.0)
	var fast: float = a.tire_gain(8.0)
	var gain_ok: bool = fast > slow and absf(a.ASPHALT_TIRE_TRIM_DB + 10.0) < 0.001
	a.surface = "asphalt"
	a._surface_candidate = "asphalt"
	a._surface_candidate_s = 0.0
	a._surface_sample("grass", 0.1)
	for i in 2: a._surface_sample("grass", 0.1)
	var held: bool = a.surface == "asphalt"
	a._surface_sample("grass", 0.1)
	var changed: bool = a.surface == "grass"
	a._surface_sample("asphalt", 0.1)
	a._surface_sample("grass", 0.1)  # a one-sample bounce never changes the committed surface
	var stable: bool = a.surface == "grass"
	# Drive twenty seconds of loop levels without world streaming. The first
	# asphalt start, grass switch, and asphalt return should each start at a
	# different point of its 4 s file, with a pitch drift of at most 2 %.
	var before_switches: int = a.tyre_switch_count
	for frame in 200:
		for n in a.loop_db: a.loop_db[n] = -80.0
		var tyre := "tire_grass" if frame >= 60 and frame < 120 else "tire_asphalt"
		a.loop_db[tyre] = a.gain(tyre) + (-10.0 if tyre == "tire_asphalt" else 0.0)
		a._loops(0.1)
	var switches: int = a.tyre_switch_count - before_switches
	var offset_ok: bool = switches >= 3 and a.tyre_start_offsets.size() >= 3
	if offset_ok:
		offset_ok = absf(a.tyre_start_offsets[-1] - a.tyre_start_offsets[-3]) > 0.01
	var drift_ok: bool = a._tyre_pitch_drift.values().all(func(v): return v >= 0.98 and v <= 1.02)
	var ok: bool = bus_ok and gain_ok and held and changed and stable and offset_ok and drift_ok
	print("TYRE_MIX %s bus=%s gain=%s slow=%.3f fast=%.3f held=%s changed=%s stable=%s cutoff=%s switches_20s=%d offsets=%s drift=%s" % [
		"PASS" if ok else "FAIL", bus_ok, gain_ok, slow, fast, held, changed, stable,
		(effect as AudioEffectLowPassFilter).cutoff_hz if effect is AudioEffectLowPassFilter else "missing",
		switches, a.tyre_start_offsets, a._tyre_pitch_drift])
	quit(0 if ok else 1)

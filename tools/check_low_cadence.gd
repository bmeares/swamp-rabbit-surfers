# Deterministic real-time cadence check for the runtime paths used by traffic and crowd.
extends SceneTree

var TRAFFIC
var CROWD

func _initialize(): call_deferred("run")

func run():
	TRAFFIC = load("res://crowd/traffic.gd")
	CROWD = load("res://crowd/crowd.gd")
	var bad := 0
	for ticks in [30, 60]:
		var stride: int = TRAFFIC.scan_stride(ticks)
		var far_stride: int = CROWD.far_update_stride(ticks)
		for phase in 3:
			var scans := 0
			var far_drives := 0
			var far_agents := 0
			var last_obstacle_delay := 0.0
			var obstacle_seen := false
			for frame in range(1, ticks + 1):
				if (frame + phase) % stride == 0:
					scans += 1
					if frame >= ticks / 2 and not obstacle_seen:
						last_obstacle_delay = float(frame - ticks / 2) / float(ticks)
						obstacle_seen = true
				if TRAFFIC.far_due(frame, phase, ticks): far_drives += 1
				if (frame + phase) % far_stride == 0: far_agents += 1
			var good := scans == 10 and far_drives == int(TRAFFIC.FAR_HZ) and far_agents == 30 and obstacle_seen and last_obstacle_delay <= 0.1
			print("LOW_CADENCE %s ticks=%d phase=%d near_scans=%d far_drives=%d far_agents=%d obstacle_delay_s=%.3f" % [
				"ok" if good else "FAIL", ticks, phase, scans, far_drives, far_agents, last_obstacle_delay])
			bad += int(not good)
	print("LOW_CADENCE %s" % ("PASS" if bad == 0 else "FAIL count=%d" % bad))
	quit(0 if bad == 0 else 1)

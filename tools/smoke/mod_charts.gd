extends RefCounted
# Concert charts for 2 / 3 / 4 lanes (Easy / Medium / Hard), ported from check_b39_rhythm.gd (pure data, no world).

# The 2.17 (97107f7) gentle chart, verbatim: Easy must stay identical.
func chart_217(source: Array) -> Array:
	var chart: Array = []
	for source_note in source:
		if not chart.is_empty() and float(source_note.t) - float(chart.back().t) < 1.2: continue
		chart.append({"t": float(source_note.t), "lane": int(source_note.lane)})
	for i in range(7, chart.size() - 1, 8):
		chart[i]["hold"] = minf(1.0, float(chart[i + 1].t) - float(chart[i].t) - .4)
	return chart

func run(s) -> void:
	var track = load("res://ui/concert_track.gd")
	var source: Array = s.raw("res://data/concert_chart.json").notes
	if s.broke("chart"): source = source.slice(0, 4)
	var authored := {}
	for n in source: authored[float(n.t)] = true
	var easy: Array = track.chart_for(source, 2)
	s.check(easy.size() > 100 and JSON.stringify(easy) == JSON.stringify(chart_217(source)), "Easy chart identical to 2.17 (%d notes)" % easy.size())
	var sizes := {}
	for lanes in [2, 3, 4]:
		var chart: Array = track.chart_for(source, lanes)
		sizes[lanes] = chart.size()
		var counts := []
		counts.resize(lanes)
		counts.fill(0)
		var ok_slots := true
		var ok_sync := true
		var ok_gap := true
		var ok_hold := true
		var max_run := 0
		var run_len := 0
		for i in chart.size():
			var sl: int = track.slot_for(chart[i])
			if sl < 0 or sl >= lanes: ok_slots = false
			else: counts[sl] += 1
			if not authored.has(float(chart[i].t)): ok_sync = false
			if i > 0:
				if float(chart[i].t) - float(chart[i - 1].t) < (1.2 if lanes < 4 else .6): ok_gap = false
				run_len = run_len + 1 if track.slot_for(chart[i]) == track.slot_for(chart[i - 1]) else 1
				max_run = maxi(max_run, run_len)
			if chart[i].has("hold") and i + 1 < chart.size() and float(chart[i].t) + float(chart[i].hold) > float(chart[i + 1].t) - .3: ok_hold = false
		var balanced: bool = chart.size() > 0 and counts.min() >= chart.size() / (lanes * 3)
		s.check(ok_slots and balanced, "%d lanes: every lane used, balanced %s" % [lanes, str(counts)])
		s.check(ok_sync and ok_gap and ok_hold and max_run <= 3, "%d lanes: on authored beats, readable gaps, holds release, max same-lane run %d" % [lanes, max_run])
	s.check(sizes[3] == sizes[2] and sizes[4] > sizes[3] and sizes[4] < sizes[2] * 1.6, "density: Medium = Easy (%d), Hard a bit denser (%d)" % [sizes[3], sizes[4]])

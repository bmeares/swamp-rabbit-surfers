extends RefCounted
# Every JSON file under res:// parses; the content files hang together; the cast and text rules hold (from
# check_b39_cast.gd sections 1-2 and check_b35_story.gd "data"). Raw files only, no world.

const P := "res://data/content/"
const SKIP_KEYS := ["url", "id", "source", "source_url", "cards", "npc", "giver", "place", "from", "to", "near", "business", "type", "activity", "requires", "requires_all", "unlock", "reward_unlocks", "species_any", "observation_species", "item", "mode", "allowed_modes", "landmark", "home", "dialogue_id", "speaker", "actors", "_doc", "note", "pronouns", "sex", "hair", "face", "outfit_style", "body_type", "age_band", "skin_colour", "hair_colour", "outfit_colour", "badge", "if", "next", "effects", "condition", "task_for", "task_also", "access", "style", "backdrop", "anim", "shot", "give_quest", "color", "color_a", "color_b", "kind"]
const OLD_NAMES := ["Mira Sutton", "Devon Pratt", "Nell Calder", "Kit Morales", "Ellis Cho", "Ravi Mercer", "June Bell", "Coach Lena",
	"Mira", "Devon", "Nell", "Kit", "Ravi", "Lena", "Earl", "Bev", "Tasha", "Hollis", "Nico", "Priya", "Mateo", "Odessa", "Grace", "Ted", "Nan", "Dale", "Sam", "Elena", "Gus", "Benji", "Tomas", "Marcus", "Walt", "Carla", "Sofia", "Ana", "Frank"]

func _walk(path: String, out: Array):
	if path.begins_with("res://.godot") or path.begins_with("res://addons") or path.begins_with("res://android"): return
	var da := DirAccess.open(path)
	if da == null: return
	for f in da.get_files():
		if f.ends_with(".json"): out.append(path.path_join(f))
	for sub in da.get_directories():
		if not sub.begins_with("."): _walk(path.path_join(sub), out)

# Every player-facing string under o, with its key path (ids, urls, sources and look fields are not prose).
func strings(o, path: String, out: Array):
	if o is Dictionary:
		for k in o:
			if str(k) in SKIP_KEYS: continue
			strings(o[k], path + "." + str(k), out)
	elif o is Array:
		for i in o.size(): strings(o[i], "%s[%d]" % [path, i], out)
	elif o is String:
		out.append([path, o])

func run(s) -> void:
	# 1. every JSON parses
	var files: Array = []
	_walk("res://", files)
	var bad: Array = []
	var json := JSON.new()
	for f in files:
		var txt := FileAccess.get_file_as_string(f)
		if f.ends_with("quests.json") and s.broke("json"): txt = txt.substr(0, txt.length() - 3)
		if json.parse(txt) == OK: continue
		var why := "%s: %s (line %d)" % [f, json.get_error_message(), json.get_error_line()]
		var lines_ok := true  # JSON lines (buildings.json: one footprint per line)
		var n := 0
		for line in txt.split("\n", false):
			n += 1
			if json.parse(line) != OK:
				lines_ok = false
				why = "%s: line %d: %s" % [f, n, json.get_error_message()]
				break
		if not lines_ok or n < 2: bad.append(why)
	s.check(files.size() > 100 and bad.is_empty(), "%d JSON files parse%s" % [files.size(), s.list(bad)])
	var qf = s.raw(P + "quests.json")
	var npcs = s.raw(P + "npcs.json")
	var dlg = s.raw(P + "dialogue.json")
	var shortcuts: Dictionary = s.raw("res://explore/shortcuts.json")
	s.check(not shortcuts.shortcuts.any(func(shortcut): return shortcut.id == "gate_peace_center"), "RiverPlace has no shortcut footbridge through River Walk BCycle")
	var cs = s.raw(P + "cutscenes.json")
	var pr = s.raw(P + "photo_requests.json")
	var places = s.raw(P + "story_places.json")
	if not (qf is Dictionary and npcs is Dictionary and dlg is Dictionary and cs is Dictionary and pr is Dictionary and places is Dictionary):
		s.check(false, "content files are dictionaries")
		return
	var quests: Array = qf.quests
	var Q := {}
	for q in quests: Q[q.id] = q
	var cast: Array = s.CAST.duplicate()
	if s.broke("cast"): cast.erase("cameron_campbell")
	# 2. ids, references
	s.check(Q.size() == quests.size() and Q.size() >= 44, "%d quests, ids unique" % quests.size())
	var refs: Array = []
	for q in quests:
		for r in ([q.get("requires")] if q.get("requires") is String else []) + Array(q.get("requires_all", [])):
			if not Q.has(r): refs.append("%s requires %s" % [q.id, r])
		for sp in q.steps:
			for k in ["place", "from", "to"]:
				if sp.get(k) is String and str(sp[k]).begins_with("story:") and not places.has(str(sp[k]).trim_prefix("story:")): refs.append("%s %s %s" % [q.id, k, sp[k]])
			for cp in sp.get("checkpoints", []):
				if str(cp.place).begins_with("story:") and not places.has(str(cp.place).trim_prefix("story:")): refs.append("%s checkpoint %s" % [q.id, cp.place])
	s.check(refs.is_empty(), "quest requires and story: places all exist%s" % s.list(refs))
	var npc_ids: Array = npcs.npcs.map(func(n): return n.id)
	var dl: Array = []
	for n in npcs.npcs:
		var did: String = str(n.get("dialogue_id", n.id))
		if n.get("story", false) and not dlg.has(did): dl.append(n.id)
	s.check(dl.is_empty(), "every story NPC has its dialogue tree%s" % s.list(dl))
	# 3. the eight real people (docs/CHECKPOINT-b39-cast.md)
	bad = []
	for q in quests:
		if str(q.get("giver", "")) not in cast: bad.append("%s giver %s" % [q.id, q.get("giver")])
		for sp in q.steps:
			if sp.has("npc") and str(sp.npc) not in cast: bad.append("%s npc %s" % [q.id, sp.npc])
	s.check(bad.is_empty(), "every quest giver / talk_to is a verified real resident%s" % s.list(bad))
	bad = []
	for r in pr.requests:
		if str(r.npc) not in cast: bad.append("%s %s" % [r.id, r.npc])
	for sid in cs.scenes:
		for a in cs.scenes[sid].get("actors", []): if str(a) not in cast: bad.append("%s actor %s" % [sid, a])
		for l in cs.scenes[sid].get("lines", []): if str(l.get("speaker", "")) not in cast + [""]: bad.append("%s speaker %s" % [sid, l.speaker])
	s.check(bad.is_empty(), "photo requests and cutscene actors / speakers are verified real residents%s" % s.list(bad))
	var story_ids: Array = npcs.npcs.filter(func(n): return n.get("story", false)).map(func(n): return n.id)
	story_ids.sort()
	var want: Array = cast.duplicate()
	want.sort()
	var fr_txt := FileAccess.get_file_as_string(P + "friends.json")
	var lingering: Array = RETIRED_IN(npc_ids, dlg, fr_txt, s.RETIRED)
	s.check(story_ids == want and lingering.is_empty() and not npcs.npcs.any(func(n): return n.get("fictional", false)),
		"Story NPCs are exactly the verified real residents; the invented mission characters are gone%s" % s.list(lingering if not lingering.is_empty() else ([story_ids] if story_ids != want else [])))
	var gives: Array = []
	for tid in dlg:
		if tid in s.CAST or not dlg[tid] is Dictionary: continue
		for nid in dlg[tid].get("nodes", {}):
			for e in dlg[tid].nodes[nid].get("effects", []):
				if str(e).begins_with("give_quest:"): gives.append("%s/%s" % [tid, nid])
	s.check(gives.is_empty(), "no ambient resident's conversation gives a mission%s" % s.list(gives))
	# 4. the story chain in data (check_b35_story.gd)
	var order: Array = quests.map(func(q): return q.id).filter(func(id): return id in s.CHAIN)
	s.check(order == s.CHAIN, "chapters in story order: %s" % [order])
	if Q.has("q_knox_district") and Q.has("q_tima_daycare") and Q.has("q_mary_parade"):
		s.check(Q.q_mary_parade.get("requires") == "q_shannon_tour" and Q.q_tima_daycare.get("requires") == "q_mary_parade" and Q.q_knox_district.get("requires") == "q_tima_daycare"
			and Array(Q.q_knox_district.get("requires_all", [])) == s.CHAIN.slice(0, s.CHAIN.size()-1), "requires chain Mike → Ty and Calin → Steve → Shannon → Mary → Tina → Knox")
		var kinds: Array = Q.q_knox_district.steps.map(func(sp): return str(sp.get("task", sp.type)))  # b93: played jobs (district/jobs/)
		s.check(kinds == ["convoy", "break_ground", "raise_center", "raise_homes", "park", "talk_to"] and Q.q_knox_district.get("final", false) and Q.q_knox_district.steps.all(func(sp): return sp.has("lore")), "Knox is the six-stage final chapter, every step keeping its lore: %s" % [kinds])
	# 5. text rules: no invented names, no "Tima", never the hop maximum
	var names: Array = OLD_NAMES.duplicate()
	for n in npcs.npcs: if n.id not in s.CAST: names.append(str(n.name))
	var texts: Array = []
	strings(qf, "quests", texts)
	strings(places, "story_places", texts)
	strings(pr.requests, "photo_requests", texts)
	strings(cs.scenes, "cutscenes", texts)
	for n in npcs.npcs: if n.id in s.CAST: strings(n, "npcs." + n.id, texts)
	for id in s.CAST: strings(dlg.get(id, {}), "dialogue." + id, texts)
	var rxs: Array = names.map(func(nm): return RegEx.create_from_string("\\b" + nm + "\\b(?! \\d)"))
	var hits: Array = []
	for pair in texts:
		var t: String = pair[1].replace("Paul B. Ellis", "").replace("Bell Tower", "").replace("bell tower", "").replace("Kit Dye", "")
		for i in rxs.size():
			if rxs[i].search(t): hits.append("%s: %s" % [pair[0], names[i]])
	s.check(hits.is_empty(), "no invented name in mission-facing text (%d strings)%s" % [texts.size(), s.list(hits)])
	var all_text: Array = []
	for p in ["quests", "cutscenes", "dialogue", "npcs", "friends", "photo_requests", "story_places", "lore", "tips"]:
		strings(s.raw(P + p + ".json"), p, all_text)
	strings(s.raw("res://data/lifestyle.json"), "lifestyle", all_text)
	var hop := RegEx.create_from_string(s.HOP_RX)
	var hop_hits: Array = []
	for pair in all_text:
		if hop.search(str(pair[1])): hop_hits.append(pair[0])
	for dname in ["res://ui", "res://explore", "res://content"]:
		for f in DirAccess.get_files_at(dname):
			if f.ends_with(".gd") and hop.search(FileAccess.get_file_as_string(dname.path_join(f))): hop_hits.append(dname.path_join(f))
	s.check(hop_hits.is_empty(), "no string states the hop maximum (/up to 15|15 hops|15 jumps|15 in a row/; %d strings + ui/explore/content scripts)%s" % [all_text.size(), s.list(hop_hits)])
	var visible := JSON.stringify(npcs) + JSON.stringify(dlg) + JSON.stringify(qf) + JSON.stringify(cs) + FileAccess.get_file_as_string(P + "lore.json")
	s.check(not visible.contains("Tima"), "no player-visible \"Tima\" (Tina Belge)")

func RETIRED_IN(npc_ids: Array, dlg: Dictionary, fr_txt: String, retired: Array) -> Array:
	var out: Array = []
	for id in retired:
		if id in npc_ids: out.append("npcs.json " + id)
		if dlg.has(id): out.append("dialogue.json " + id)
		if fr_txt.contains("\"%s\"" % id): out.append("friends.json " + id)
	return out

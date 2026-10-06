#!/usr/bin/env python3
"""Story / content data for the web build (phase 3a): quests, dialogue, restaurants, lore cards, minigames, tips, NPC cards, resolved to web-map coordinates.
Output: web3/public/story/story.json (committed; re-run after the web map grows and quests whose destinations were off-map become playable). No deps.
Place resolution mirrors game/content/content.gd place(): landmark id, hammock spot, restaurant, park, neighborhood centroid. A quest is `reach` only when
every destination is inside the web map bbox and every NPC it needs has an on-map schedule slot (content.gd quest_reachable, with the web map as the focus)."""
import json, os, re
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
G = os.path.join(ROOT, 'game', 'data'); C = os.path.join(G, 'content')
OUT = os.path.join(ROOT, 'web3', 'public', 'story'); os.makedirs(OUT, exist_ok=True)
meta = json.load(open(os.path.join(ROOT, 'web3', 'public', 'data', 'meta.json')))
x0, z0, x1, z1 = meta['bbox']
def inb(p, m=30): return bool(p) and x0 + m < p[0] < x1 - m and z0 + m < p[1] < z1 - m
J = lambda *a: json.load(open(os.path.join(*a)))
places = J(G, 'places.json'); lms_full = J(G, 'landmarks.json')
lms = {l['id']: l for l in lms_full}
npcs = J(C, 'npcs.json')['npcs']; dlg = J(C, 'dialogue.json'); quests = J(C, 'quests.json')['quests']; rest = J(C, 'restaurants.json')['restaurants']
lore = J(C, 'lore.json')['cards']; mini = J(C, 'minigames.json')['activities']; tips = J(C, 'tips.json')['tips']; hs = {h['id']: h for h in J(C, 'hammock_spots.json')['hammock_spots']}
profiles = J(C, 'profiles.json')
norm = lambda s: re.sub(r'[^A-Z0-9]', '', str(s).upper())
WANDER = {"srt_downtown": "falls_park", "downtown": "main_street", "reedy_river": "falls_park", "srt_north": "trailblazer_park", "srt_furman": "furman_bell_tower",
          "west_end": "fluor_field", "mill_villages": "judson_mill", "east_side": "cultural_corridor", "village_of_west_greenville": "brandon_mill", "greenlink_routes": "hughes_main_library"}
def centroid(ring): n = len(ring); return [sum(p[0] for p in ring) / n, sum(p[1] for p in ring) / n]
def nb(name):
    a = norm(name); a = {"EASTSIDE": "EASTSIDE", "FURMANAREA": "FURMAN", "NORTHERNCOUNTY": "TRAVELERSREST"}.get(a, a)
    for n in places['neighborhoods']:
        prof = profiles.get(n['key'], {}) if isinstance(profiles, dict) else {}
        if norm(n['key']) == a or norm(n['name']) == a or any(norm(x) == a for x in prof.get('aka', [])): return n
    return None
story_places = json.load(open(os.path.join(G, 'content', 'story_places.json')))
def place(pid):
    if pid.startswith('story:'): return story_places.get(pid[6:], {}).get('xz')
    if pid.startswith('wander:'): pid = WANDER.get(pid[7:], 'main_street')
    if pid in lms: return [lms[pid]['x'], lms[pid]['z']]
    for k in ('hammock_spots', 'restaurants'):
        if pid in places[k]: return places[k][pid]
    nid = norm(pid.replace('park:', ''))
    for pk in places['parks']:
        if norm(pk['name']) == nid or norm(pk['display']) == nid: return pk['c']
    if pid.startswith('neighborhood:'):
        n = nb(pid[13:])
        if n and n['rings']: return centroid(n['rings'][0])
        if n: return n['c']
    return None
def rd(p): return [round(p[0], 1), round(p[1], 1)]

# ---- NPCs (all, with the schedule resolved; reach = an on-map slot)
npc_out = {}
for n in npcs:
    sched = []; reach = False
    for s in n['schedule']:
        p = place(s['place']); ok = inb(p); reach |= ok
        sched.append([s['start_hour'], s['end_hour']] + (rd(p) if ok else [None, None]) + [s['place']])
    hp = place(n['home']); reach |= inb(hp)
    npc_out[n['id']] = {'name': n['name'], 'pron': n.get('pronouns', ''), 'sex': n.get('sex', 'female'), 'age': n.get('age_band', 'adult'), 'body': n.get('body_type', 'average'),
        'outfit': n.get('outfit', ''), 'style': n.get('outfit_style', ''), 'persona': n.get('personality', ''), 'dlg': n.get('dialogue_id'), 'sched': sched, 'home': rd(hp) if inb(hp) else None, 'reach': reach}

# ---- places referenced by quests
qplaces = {}
def add_place(pid):
    if pid in qplaces: return
    p = place(pid); name = story_places.get(pid[6:], {}).get('name', pid) if pid.startswith('story:') else pid.replace('_', ' ')
    if pid in lms: name = lms[pid]['name']
    elif pid in hs: name = hs[pid]['name']
    elif pid.startswith('park:'):
        for pk in places['parks']:
            if norm(pk['name']) == norm(pid[5:]): name = pk['display']
    else:
        for r in rest:
            if r['id'] == pid: name = r['name']
    qplaces[pid] = {'n': name, 'x': round(p[0], 1) if p else None, 'z': round(p[1], 1) if p else None, 'on': inb(p), 'park': pid.startswith('park:') or any(norm(pk['name']) == norm(pid) for pk in places['parks'])}
q_out = []
for q in quests:
    # The browser still uses the outdoor civic rehearsal; the native parade scene ships in PCK updates.
    if any(step['type'] == 'parade' for step in q['steps']):
        q = {**q, 'description': 'Join Bike Walk Greenville at the parade assembly, then return to Mary.', 'steps': [dict(step) for step in q['steps']]}
        prompts = [
            ('Ready to join the BWG rehearsal?', 'Keep a safe gap and ride slowly'),
            ('What are we advocating for?', 'Safe connected walking and biking routes for everyone'),
            ('How can a volunteer keep helping?', 'Report route issues and join advocacy'),
        ]
        for index, step in enumerate(q['steps']):
            if step['type'] == 'parade':
                question, answer = prompts[min(index, 2)]
                step.update(type='service', question=question, choices=[answer, 'Come back better prepared'], correct=0, mode='bike')
    reach = q['giver'] in npc_out and npc_out[q['giver']]['reach']
    for s in q['steps']:
        for k in ('place', 'near', 'from', 'to', 'business'):
            if k in s:
                add_place(s[k])
                if not qplaces[s[k]]['on']: reach = False
        if s['type'] == 'talk_to' and not (s['npc'] in npc_out and npc_out[s['npc']]['reach']): reach = False
    q_out.append({**q, 'reach': reach})
for l in lms_full: add_place(l['id'])   # every landmark (name lookups for the map / journal)
for k in hs: add_place(k)

# ---- restaurants inside the web map
rest_out = []
for r in rest:
    p = places['restaurants'].get(r['id'])
    if not p or not inb(p, 10): continue
    rest_out.append({'id': r['id'], 'name': r['name'], 'cuisine': r.get('cuisine', ''), 'x': round(p[0], 1), 'z': round(p[1], 1), 'tier': r.get('price_tier'), 'menu': r['menu'], 'generic': bool(r.get('generic'))})

# ---- lore cards (position + radius per card, on-map only)
R = {'landmark': 25.0, 'neighborhood': 20.0, 'park': 40.0}
lore_out = []
for c in lore:
    p = None
    if c['kind'] == 'landmark' and c['key'] in lms: p = [lms[c['key']]['x'], lms[c['key']]['z']]
    elif c['kind'] == 'neighborhood':
        for n in places['neighborhoods']:
            if n['key'] == c['key']: p = n.get('entry') or n['c']
    elif c['kind'] == 'park': p = place('park:' + c['key'])
    if not inb(p, 5): continue
    lore_out.append({'id': c['id'], 'key': c['key'], 'kind': c['kind'], 'title': c['title'], 'one': c['one_liner'], 'detail': c['detail'], 'src': c.get('source_note', ''), 'x': round(p[0], 1), 'z': round(p[1], 1), 'r': R.get(c['kind'], 25.0)})

# ---- parks in the web map (discovery pays bucks; polygons come from ui/places.json)
parks_out = []
for pk in places['parks']:
    if inb(pk['c'], -400): parks_out.append({'name': pk['name'], 'display': pk['display'], 'cls': pk['class'], 'blurb': pk['blurb'], 'c': rd(pk['c'])})

# ---- neighborhood banners (title + line) shown on first entry (content.gd zones); the HUD already announces the name
nbs = []
for n in places['neighborhoods']:
    ring = n['rings'][0] if n['rings'] else None
    if not ring or not any(inb(p, 0) for p in ring): continue
    b = (profiles.get(n['key'], {}) if isinstance(profiles, dict) else {}).get('banner')
    nbs.append({'name': n['name'], 'key': n['key'], 'banner': b or ['Now entering ' + n['name'], '']})

statues = [{'id': l['id'], 'name': l['name'], 'x': l['x'], 'z': l['z']} for l in lms_full if l.get('statue') and inb([l['x'], l['z']], 0)]
fl = lms['fluor_field']
tr = J(ROOT, 'web3', 'public', 'data', 'traffic.json')
parade = next(e for e in tr['events'] if e['id'] == 'christmas_parade')['path']
out = {'bbox': meta['bbox'], 'places': qplaces, 'npcs': npc_out, 'dialogue': {k: v for k, v in dlg.items()}, 'quests': q_out, 'restaurants': rest_out, 'lore': lore_out, 'parks': parks_out, 'neighborhoods': nbs,
       'minigames': mini, 'tips': tips, 'statues': statues, 'fluor': {'x': fl['x'], 'z': fl['z'], 'heading': fl['heading_deg']}, 'mainSt': parade, 'westin': [78.4, -393.4]}
json.dump(out, open(os.path.join(OUT, 'story.json'), 'w'), separators=(',', ':'))
print(os.path.getsize(os.path.join(OUT, 'story.json')) // 1024, 'KB;', sum(1 for q in q_out if q['reach']), 'of', len(q_out), 'quests reachable;', len(rest_out), 'restaurants;', len(lore_out), 'lore cards;', len(parks_out), 'parks;', len(statues), 'statues')
print('quests:', [q['id'] for q in q_out if q['reach']])

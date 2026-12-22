"""Prepare the small, offline Sunday Rides project from the original Greenville data."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'game'
OUT = GAME / 'sunday'


def read(file):
    return json.loads((GAME / file).read_text())


def prepare():
    OUT.mkdir(exist_ok=True)
    world = read('data/world.json')
    people = read('assets/characters/likeness.json')['people']
    for npc in read('data/content/npcs.json')['npcs']:
        if npc['id'] in people:
            people[npc['id']]['name'] = npc['name']
    for person in people.values():
        person.pop('_why', None)
    # Source coordinates are in metres. Broaden the trail, open tight turns and
    # separate banks for the miniature, keeping the city and trail in one space.
    def scaled(points):
        return [[round(x/10, 2), round(z/10, 2)] for x,z in points]

    def reach(key, sections):
        out = []
        for i in sections:
            points = world[key][abs(i)]
            if i < 0:
                points = points[::-1]
            if out:
                assert out[-1] == points[0]
            out += points[1:] if out else points
        return scaled(out)
    river = reach('river', [7, 20, 27, 0, 25, 33, 34, 16])
    trail = reach('trail', [-25, 17, 10, -7, -6, -4, -75, -70])
    data = dict(river=[p for p in river if -285 < p[1] < 60 and p[0] < 60],
                trail=[p for p in trail if p[1] > -229], people=people,
                places={k:scaled([v['xz']])[0] for k,v in read('data/content/story_places.json').items() if 'xz' in v},
                landmarks={p['id']:scaled([[p['x'],p['z']]])[0] for p in read('data/landmarks.json')},
                lore=[c for c in read('data/content/lore.json')['cards'] if c['key'] in ('liberty_bridge', 'main_street', 'peace_center', 'falls_park', 'unity_park', 'unity_park_bridge', 'cultural_corridor', 'swamp_rabbit_cafe', 'monaghan_mill','max_heller_statue')])
    # The Sunday road and its people are drawn around these two: Knox would hang in the air at the city's own
    # overlook, and the road would end beside the café's terrace.
    data['places']['tour_falls'] = [-7.0, 10.0]
    data['landmarks']['swamp_rabbit_cafe'] = [-188.63, -269.98]
    (OUT / 'greenville.json').write_text(json.dumps(data, indent=1) + '\n')


if __name__ == '__main__':
    prepare()

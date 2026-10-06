#!/usr/bin/env python3
"""Validate authored spatial puzzles, non-quiz migration and story gating."""
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
raw = json.loads((ROOT / "game/data/content/quests.json").read_text())["quests"]
quests = {q["id"]: q for q in raw}
dialogue = json.loads((ROOT / "game/data/content/dialogue.json").read_text())
sites = json.loads((ROOT / "game/data/content/story_places.json").read_text())

def distance(a,b,w): return abs(a%w-b%w)+abs(a//w-b//w)
def neighbors(a,w,h):
    return [b for b in [a-1,a+1,a-w,a+w] if 0<=b<w*h and distance(a,b,w)==1]
def path(sp,positions):
    blocked=set(sp["blocked"])|set(sp.get("reserved",[]))|set(positions.values())
    todo=[sp["entry"]];seen=set(todo)
    while todo:
        at=todo.pop()
        if at==sp["exit"]:return True
        for b in neighbors(at,sp["width"],sp["height"]):
            if b not in seen and b not in blocked:todo.append(b);seen.add(b)
    return False
def possible(sp,positions):
    for rule in sp["rules"]:
        a=positions.get(rule["a"])
        b=sp["entry"] if rule["kind"]=="entry" else sp["exit"] if rule["kind"]=="exit" else positions.get(rule["b"])
        if a is None or b is None:continue
        d=distance(a,b,sp["width"])
        if rule["kind"]=="apart":
            if d<rule.get("distance",2):return False
        elif d>rule.get("distance",1):return False
    return path(sp,positions)
def solve(sp):
    cells=set(range(sp["width"]*sp["height"]))-set(sp["blocked"])-set(sp.get("reserved",[]))-{sp["entry"],sp["exit"]}
    weight={p["id"]:0 for p in sp["pieces"]}
    for rule in sp["rules"]:
        weight[rule["a"]]+=10 if rule["kind"] in ["entry","exit"] else 2
        if rule.get("b"):weight[rule["b"]]+=1
    order=sorted(weight,key=lambda p:-weight[p]);solutions=[]
    def visit(positions):
        if len(solutions)>=2:return
        if len(positions)==len(order):solutions.append(positions.copy());return
        key=order[len(positions)]
        for cell in sorted(cells-set(positions.values())):
            positions[key]=cell
            if possible(sp,positions):visit(positions)
            positions.pop(key)
    visit({});return solutions

solutions={}
for q in raw:
    for i,sp in enumerate(q["steps"]):
        assert not any(k in sp for k in ["question","correct"]), (q["id"],i,"quiz remains")
        assert sp.get("activity")!="layout",(q["id"],i,"b30 replaced every tabletop layout")
        if sp.get("activity")=="build":
            found=solve(sp);assert len(found)>=2,(q["id"],i,"needs multiple solutions")
            solutions[f"{q['id']}:{i}"]=found
    if "district_practice" in q:
        district=q["district_practice"]
        assert district["access"] in q["reward_unlocks"]
        assert district["place"].removeprefix("story:") in sites
        for i,sp in enumerate(district["activities"]):
            assert sp["activity"] in ("hop","tricks","build"),(district["name"],"bonus is an in-world game")
            if sp["activity"]=="build":
                found=solve(sp);assert len(found)>=2,(district["name"],"bonus needs multiple solutions")
                solutions[f"{q['id']}:bonus:{i}"]=found
expected={"q_mike_pizza":2,"q_steve_concert":2,"q_shannon_tour":4,"q_tima_daycare":3,"q_mary_parade":4,"q_knox_district":6}  # b35: Knox is the six-stage final chapter
for id,n in expected.items():assert len(quests[id]["steps"])==n,(id,"legacy step count changed")
new_counts={"q_world_cleanville":4,"q_world_reedy_relay":2,"q_world_fluor_batting":2}
assert all(len(q["steps"])==new_counts.get(q["id"],6) for q in raw if q.get("world_mission"))
assert quests["q_knox_district"]["requires_all"]==["q_mike_pizza","q_steve_concert","q_shannon_tour","q_mary_parade","q_tima_daycare"]  # b35: straight after Tina
def acyclic(id,ancestors=()):
    assert id not in ancestors,(id,"cycle")
    q=quests[id];required=set(q.get("requires_all",[]))|({q["requires"]} if q.get("requires") else set())
    for req in required:acyclic(req,ancestors+(id,))
for id in quests:acyclic(id)
assert len([d for d in dialogue.values() if len(d["nodes"])>=10])==12
for d in dialogue.values():
    for node in d["nodes"].values():
        assert len(node["choices"])<=3
        for c in node["choices"] + [v for c in node["choices"] for v in c.get("variants",[])]:
            condition=c.get("if","")
            if condition.startswith(("available:","active:","completed:","not_completed:")):assert condition.partition(":")[2] in quests
out=ROOT/"build/b27-worldqa/layout-solutions.json";out.parent.mkdir(parents=True,exist_ok=True)
out.write_text(json.dumps(solutions,indent=2)+"\n")
print(f"B27_DATA PASS {len(solutions)} builds each have multiple solutions; 0 quizzes; stable old steps; acyclic finale; 12 branching conversations")

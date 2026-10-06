#!/usr/bin/env python3
"""Cross-file/schema checks for the native World Missions expansion."""
from __future__ import annotations

import itertools
import json
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return json.loads((ROOT / path).read_text())


def check():
    quests = read("game/data/content/quests.json")["quests"]
    npcs = read("game/data/content/npcs.json")["npcs"]
    dialogue = read("game/data/content/dialogue.json")
    sites = read("game/data/content/story_places.json")
    source_pairs = [
        ("data/activities/quests.json", "game/data/content/quests.json"),
        ("data/npc/npcs.json", "game/data/content/npcs.json"),
        ("data/npc/dialogue.json", "game/data/content/dialogue.json"),
    ]
    for source, native in source_pairs:
        assert read(source) == read(native), f"source/native mismatch: {source}"
    for rows in [quests, npcs]:
        assert len({row["id"] for row in rows}) == len(rows), "duplicate content ID"
    missions = [q for q in quests if q.get("world_mission")]
    assert len(missions) == 10
    assert {q["region"] for q in missions} == {
        "Unity Park", "Cleveland Park", "West End & Reedy Riverwalk", "Furman Lake", "Hampton Station & the Trail", "Cleveland Park & Unity Park"
    }
    residents = {n["id"]: n for n in npcs}
    souvenirs = set()
    domains = {"www.greenvillesc.gov", "connections.greenvillesc.gov", "artisphere.org", "www.furman.edu", "hamptonstation.com", "www.milb.com"}
    counts = {"missions": len(missions), "characters": 0, "steps": 0, "checkpoints": 0, "planners": 0, "stencils": 0, "echoes": 0, "arena": 0}
    for q in missions:
        assert q["story"] and not q["repeatable"] and q["requires"] == ("q_world_cleveland_pollinators" if q["id"] == "q_world_reedy_field_notes" else "q_mike_pizza")
        assert q["intro"] and q["outro"] and q["duration"] and q["description"]
        assert q["unlock"] == q["souvenir"]["id"]
        assert q["unlock"] not in souvenirs
        souvenirs.add(q["unlock"])
        assert 300 <= q["reward_bucks"] <= 800
        assert len(q["steps"]) >= (2 if q["id"] in {"q_world_cleanville", "q_world_reedy_relay", "q_world_fluor_batting"} else 6) and q["steps"][-1] == {
            **q["steps"][-1], "type": "talk_to", "npc": q["giver"]
        }
        n = residents[q["giver"]]
        counts["characters"] += 1
        assert n["fictional"] and n["story"] and n["requires"] == "q_mike_pizza"
        assert n["schedule"] == [{"start_hour": 0, "end_hour": 24, "place": n["home"]}]
        tree = dialogue[n["dialogue_id"]]
        effects = [e for node in tree["nodes"].values() for e in node["effects"]]
        assert "give_quest:" + q["id"] in effects
        assert all(e.startswith(("give_quest:", "remember:")) for e in effects), "dialogue should not grant repeatable payouts"
        assert any(c.get("if") == "available:" + q["id"] for node in tree["nodes"].values() for c in node["choices"])
        for source in q["sources"]:
            assert urlparse(source["url"]).hostname in domains and source["note"]
        for step in q["steps"]:
            counts["steps"] += 1
            for key in ["place", "from", "to"]:
                if key in step:
                    assert step[key].startswith("story:world_")
                    assert step[key].removeprefix("story:") in sites
            if "activity" not in step:
                continue
            assert step["type"] == "service"
            if step["activity"] == "cleanup":
                assert 3 <= len(step["litter"]) <= 5
                assert len({tuple(xz) for xz in step["litter"]}) == len(step["litter"])
                assert all(sum(v*v for v in xz) <= 36 for xz in step["litter"])
            if step["activity"] == "timed_route":
                assert len(step["checkpoints"]) == 6
                assert 0 < step["gold_seconds"] < step["silver_seconds"] < step["time_limit"]
            if step["activity"] == "batting":
                assert q["id"] == "q_world_fluor_batting" and q["giver"] == "coach_lena"
            assert step["activity"] in {"route", "plan", "stencil", "echo", "cleanup", "timed_route", "batting", "hop", "tricks", "build"}
            if step["activity"] in {"hop", "tricks", "build"}:
                counts["arena"] += 1
            if step["activity"] == "hop":
                assert len(step["course"]) >= 8 and len(step["collect"]) >= 3
            if step["activity"] == "tricks":
                assert len(step["ramps"]) >= 3 and step["target"] < step["silver"] < step["gold"]
            if step["activity"] == "build":
                assert step["width"] >= 4 and step["height"] >= 4 and step["pieces"] and step["rules"]
            if step["activity"] in {"route", "timed_route"}:
                stops = step["checkpoints"]
                assert len(stops) >= 3 and len({s["place"] for s in stops}) == len(stops)
                assert step["allowed_modes"]
                for stop in stops:
                    assert stop["place"].removeprefix("story:") in sites
                    assert 4 <= stop["radius"] <= 10 and 1 <= stop["hold_seconds"] <= 3
                    assert stop["label"] and stop["note"]
                counts["checkpoints"] += len(stops)
            if step["activity"] == "plan":
                counts["planners"] += 1
                feasible = []
                for subset in itertools.product([False, True], repeat=len(step["items"])):
                    selected = [item for item, used in zip(step["items"], subset) if used]
                    within = sum(item["cost"] for item in selected) <= step["capacity"]
                    needs = all(sum(item["provides"].get(need, 0) for item in selected) >= amount for need, amount in step["needs"].items())
                    if within and needs:
                        feasible.append(subset)
                assert feasible, f"impossible plan: {step['label']}"
            if step["activity"] == "stencil":
                counts["stencils"] += 1
                assert len(step["target"]) == 9 and set(step["target"]) == {0, 1}
                assert all(0 <= cell < 9 for cell in step["scramble"])
            if step["activity"] == "echo":
                counts["echoes"] += 1
                assert len(step["notes"]) == len(step["frequencies"]) == 3
                assert [len(phrase) for phrase in step["rounds"]] == [3, 4, 5]
                assert all(0 <= note < 3 for phrase in step["rounds"] for note in phrase)
    assert counts == {"missions": 10, "characters": 10, "steps": 50, "checkpoints": 25, "planners": 5, "stencils": 3, "echoes": 1, "arena": 2}, counts
    assert len([k for k in sites if k.startswith("world_")]) == 37
    print("WORLD_MISSIONS ALL OK", counts)


if __name__ == "__main__":
    check()

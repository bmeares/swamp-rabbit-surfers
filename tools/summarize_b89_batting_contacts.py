#!/usr/bin/env python3
"""Describe real shaft/target observations without changing contact decisions."""
import argparse
from collections import Counter
import json
import math
from pathlib import Path


def segment_distance(point, start, end):
    delta = [b - a for a, b in zip(start, end)]
    weight = max(0, min(1, sum((p - a) * d for p, a, d in zip(point, start, delta)) /
                        max(1e-5, sum(d * d for d in delta))))
    return math.dist(point, [a + weight * d for a, d in zip(start, delta)])


def shaft_distance(bag, base, tip):
    return min(segment_distance([bag[0], bag[1] + height, bag[2]], base, tip)
               for height in (-.45, 0, .45))


def summarize(path):
    report = json.loads((path / "report.json").read_text())
    received = json.loads((path / "host-diagnostic.json").read_text())["received"]
    guest = json.loads((path / "guest.json").read_text())
    observations = [row for row in received if 1 <= row["seq"] <= 4]
    accepted = [row for row in observations if row["new_sample"]]
    eligible = [row for row in accepted if .1 <= row["phase"] <= .5 and
                row["contact_cooldown"] >= .55 and row["prior_hit_swing"] != row["seq"] and
                row.get("root_bag_distance", math.inf) <= 3.4]
    reasons = Counter()
    for row in observations:
        if row["new_sample"]:
            reasons["accepted"] += 1
        elif row["receipt_at"] - row["at"] > .28:
            reasons["outside_280ms_history"] += 1
        elif row["seq"] != row["admitted_seq"]:
            reasons["swing_not_admitted_yet"] += 1
        elif row["at"] <= row["prior_sample_at"] + .00001:
            reasons["duplicate_or_out_of_order"] += 1
        else:
            reasons["other_validation_rejection"] += 1
    nearest = min(eligible, key=lambda row: row["shaft_distance"], default=None)
    closest = None
    if nearest:
        visible = [row for row in guest["samples"] if "visible_bag" in row and row["seq"] == nearest["seq"]]
        sampled = min(visible, key=lambda row: abs(row["swing_at"] + row["visual_phase"] - nearest["at"]), default=None)
        closest = {"seq": nearest["seq"], "sample_at": nearest["at"],
                   "host_swept_distance_m": nearest["shaft_distance"],
                   "host_current_shaft_distance_m": shaft_distance(nearest["bag"], nearest["base"], nearest["tip"]),
                   "receipt_age_s": nearest["receipt_at"] - nearest["at"]}
        if sampled:
            closest.update(guest_observation_offset_s=sampled["swing_at"] + sampled["visual_phase"] - nearest["at"],
                           visible_target_difference_m=math.dist(sampled["visible_bag"], nearest["bag"]),
                           guest_current_shaft_distance_m=shaft_distance(sampled["visible_bag"], nearest["base"], nearest["tip"]))
    return {"case": str(path), "ok": report["ok"], "delivery": report.get("shaft_delivery", "unknown"),
            "transport": report["transport_kind"], "one_way_delay_ms": report["one_way_delay_ms"],
            "accepted_samples": len(accepted), "eligible_contact_samples": len(eligible),
            "physical_contacts": sum(row["scored"] for row in accepted), "sample_outcomes": dict(reasons),
            "closest_eligible_sample": closest, "source_changed_during_run": report["source_changed_during_run"]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    cases = [summarize(path.parent) for path in sorted(args.directory.rglob("host-diagnostic.json"))]
    result = {"cases": cases, "limits": [
        "Four scheduled swings per case with scripted ordinary movement inputs; neither human play nor a measured success-rate study.",
        "Guest/host target comparison uses the nearest recorded pre-physics guest observation and reports its timestamp offset.",
        "Rejection groups are observational diagnostics; the unchanged game implementation remains the authority."]}
    if args.out:
        args.out.write_text(json.dumps(result, indent=2) + "\n")
    for case in cases:
        nearest = case["closest_eligible_sample"] or {}
        print(case["case"], "PASS" if case["ok"] else "FAIL", "accepted", case["accepted_samples"],
              "contacts", case["physical_contacts"], "closest_m", round(nearest.get("host_swept_distance_m", -1), 3),
              "guest_m", round(nearest.get("guest_current_shaft_distance_m", -1), 3),
              "target_delta_m", round(nearest.get("visible_target_difference_m", -1), 3))

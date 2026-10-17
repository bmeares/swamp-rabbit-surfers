#!/usr/bin/env python3
"""Reject exports from an engine that differs from the installed release templates."""
from pathlib import Path
import subprocess


def check_engine():
    expected = (Path(__file__).resolve().parents[1] / ".godot-version").read_text().strip()
    actual = subprocess.check_output(["godot", "--version"], text=True).strip()
    normalized = expected.replace("-", ".")
    prefix = normalized + (".official." if "-" in expected else ".stable.official.")
    if not actual.startswith(prefix):
        raise SystemExit(f"Expected Godot {expected}, got {actual}")
    print("ENGINE PASS " + actual, flush=True)


if __name__ == "__main__":
    check_engine()

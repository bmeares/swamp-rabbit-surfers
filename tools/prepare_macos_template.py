#!/usr/bin/env python3
"""Work around 4.8 beta1's inverted universal Mac template selection.

Only names inside the installed template change. The official engine bytes are
preserved; Godot's normal export/signing process then produces the right app.
"""
from pathlib import Path
import hashlib
import json
import os
import shutil
import zipfile

MARKER = "srs-beta1-universal-selection.json"


def prepare():
    root = Path(__file__).resolve().parents[1]
    if (root / ".godot-version").read_text().strip() != "4.8-beta1":
        return
    data = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share")))
    directory = data / "godot/export_templates/4.8.beta1"
    if not directory.exists():
        directory = Path.home() / ".local/share/godot/export_templates/4.8.beta1"
    template = directory / "macos.zip"
    with zipfile.ZipFile(template) as source:
        prefix = (MARKER + "\n").encode()
        if source.comment.startswith(prefix) or MARKER in source.namelist():
            encoded = source.comment[len(prefix):] if source.comment.startswith(prefix) else source.read(MARKER)
            record = json.loads(encoded)
            for name, expected in record["renamed_entries"].items():
                assert hashlib.sha256(source.read(name)).hexdigest() == expected, name
            # Metadata belongs in the ZIP comment, never in the app's sealed root.
            if MARKER in source.namelist():
                temporary = template.with_suffix(".zip.next")
                with zipfile.ZipFile(temporary, "w", zipfile.ZIP_DEFLATED) as target:
                    for entry in source.infolist():
                        if entry.filename != MARKER:
                            target.writestr(entry, source.read(entry.filename))
                    target.comment = prefix + encoded
                temporary.replace(template)
            print("MAC TEMPLATE PASS beta1 universal workaround verified", flush=True)
            return
        entries = [name for name in source.namelist() if "/MacOS/godot_macos_" in name]
        assert len(entries) == 4 and all(name.endswith((".arm64", ".x86_64")) for name in entries), entries
        backup = template.with_name("macos.official-beta1.zip")
        assert not backup.exists(), "Unexpected previous template backup; inspect it first."
        shutil.copy2(template, backup)
        renamed = {}
        temporary = template.with_suffix(".zip.next")
        with zipfile.ZipFile(temporary, "w", zipfile.ZIP_DEFLATED) as target:
            for entry in source.infolist():
                data = source.read(entry.filename)
                if entry.filename in entries:
                    name = entry.filename.replace("_debug.", "_swap.").replace("_release.", "_debug.").replace("_swap.", "_release.")
                    entry.filename = name
                    renamed[name] = hashlib.sha256(data).hexdigest()
                target.writestr(entry, data)
            target.comment = prefix + json.dumps({"reason": "4.8-beta1 export_plugin.cpp inverted universal skip", "renamed_entries": renamed}, sort_keys=True).encode()
    temporary.replace(template)
    print("MAC TEMPLATE PASS swapped beta1 entry names; official engine bytes unchanged", flush=True)


if __name__ == "__main__":
    prepare()

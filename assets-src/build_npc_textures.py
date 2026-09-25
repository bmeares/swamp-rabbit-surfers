"""Neutral tintable garments; original natural skin, hair and shoe atlas regions."""
from pathlib import Path
from surface_atlas import build
build(Path(__file__).resolve().parents[1]/'game/assets/v2/npc','npc_atlas',overrides={'cloth':(172,172,172),'pants':(83,83,83)})

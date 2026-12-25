"""Build one or all Party Mode models with NumPy, SciPy, and Shapely 2.1+.

From the repository root, run python3 assets-src/party/build.py [model names].
Use --out for a preview directory, then import installed GLBs with Godot.
"""

import argparse
from pathlib import Path

import animals
import grounds
import karts
import market
from toys import ART

models = {f"kart_{k}": lambda k=k: karts.build(k) for k in range(1, 7)}
models["rabbit"] = animals.rabbit
models["duck"] = animals.duck
models["golden_carrot"] = lambda: market.carrot(True)
models["fox"] = animals.fox
models.update({f"lily_{k}": lambda k=k: grounds.lily(k) for k in range(1, 4)})
models["peach_crate"] = market.crate
models.update(
    {
        "produce_" + name: getattr(market, name)
        for name in ("peach", "tomato", "corn", "melon", "carrot", "bread")
    }
)
models.update(foam_block=grounds.foam_block, foam_ball=grounds.foam_ball)
models.update(stand=grounds.stand, arch=grounds.arch, podium=grounds.podium)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", nargs="*")
    parser.add_argument("--out", type=Path, default=ART)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for name in args.names or models:
        models[name]().save(name, args.out)

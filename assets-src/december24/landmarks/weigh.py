"""python3 weigh.py NAME: which lines of a model cost the most triangles."""
import collections
import importlib
import sys

import build
import kit

name = sys.argv[1]
module = importlib.import_module(build.WHERE[name])
count = collections.Counter()


def who():
    f = sys._getframe(2)
    while f and not f.f_code.co_filename.endswith(build.WHERE[name] + ".py"):
        f = f.f_back
    return f"{f.f_code.co_name}:{f.f_lineno}" if f else "?"


poly, tri = kit.Front.poly, kit.Model.tri
kit.Front.poly = lambda self, pts, *a, **k: (count.update({who(): len(pts) - 2}), poly(self, pts, *a, **k))[1]
kit.Model.tri = lambda self, *a, **k: (count.update({who(): 1}), tri(self, *a, **k))[1]
m = kit.Model(name)
module.draw(m)
print(sum(count.values()), *[f"{k} {v}" for k, v in count.most_common(26)], sep="\n")

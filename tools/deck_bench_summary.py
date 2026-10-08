#!/usr/bin/env python3
"""b40 DECK: summarise tools/deck_bench.sh results.  python3 tools/deck_bench_summary.py [glob, default '*']
Reads /mnt/data_pool/srs-scratch/b40/deck/bench/<label>/bench_*.json. 'dt' columns are the per-second samples of the
first 25 s of the route (the downtown leg from Falls Park toward Main St, where Fall for Greenville sits): mean of the
per-second average frame ms and the worst per-second p99."""
import glob, json, os, sys

ROOT = os.environ.get('DECK_BENCH_OUT', '/mnt/data_pool/srs-scratch/b40/deck/bench')
pat = sys.argv[1] if len(sys.argv) > 1 else '*'
cols = ['label', 'frames', 'fps', 'p50', 'p95', 'p99', 'max', '>=33', '>=50', '>=100', 'scale', 'draws', 'dt_avg', 'dt_p99', 'top causes']
print('| ' + ' | '.join(cols) + ' |')
print('|' + '---|' * len(cols))
for d in sorted(glob.glob(os.path.join(ROOT, pat))):
	js = sorted(glob.glob(d + '/bench_*.json'))
	if not js:
		continue
	r = json.load(open(js[-1]))
	ts = r.get('timing_samples', [])[:25]
	dt_avg = sum(s['avg'] for s in ts) / len(ts) if ts else 0
	dt_p99 = max((s['p99'] for s in ts), default=0)
	hc = sorted(r.get('hitch_causes', {}).items(), key=lambda kv: -kv[1][1])[:3]
	causes = ', '.join('%s %d/%.0fms' % (k, v[0], v[1]) for k, v in hc)
	print('| %s | %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %.1f | %.1f | %s |' % (
		os.path.basename(d), r.get('frames', 0), r.get('fps_avg'), r.get('frame_ms_p50'), r.get('frame_ms_p95'), r.get('frame_ms_p99'),
		r.get('frame_ms_max'), r.get('hitches_33ms'), r.get('hitches_50ms'), r.get('hitches_100ms'), r.get('render_scale_end'),
		r.get('max_draw_calls'), dt_avg, dt_p99, causes))

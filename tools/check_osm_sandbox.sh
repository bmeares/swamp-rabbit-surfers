#!/bin/sh
# b36: run tools/osm/osm_to_world.py on a scratch copy of its inputs and report what it WOULD change.
# The shipped game/data/*.json and *.bin carry hand and compaction passes the raw OSM rebuild does not reproduce
# (b35's check_all run regenerated them in place and clobbered 2.14.0's data), so this never writes to the repo.
# Exit 0 when the script runs cleanly (diffs are reported, not failures: shipped data is the reference);
# exit 1 when the regeneration itself fails. Opt-in from check_all.sh with SRS_CHECK_OSM=1.
# (osm_to_world.py is write-gated, tools/srs_write_gate.py; tools/dry_run_build.sh grants the gate inside the copy.)
exec sh "$(dirname "$0")/dry_run_build.sh" tools/osm/osm_to_world.py "$@"

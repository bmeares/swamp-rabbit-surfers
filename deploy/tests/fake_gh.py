#!/usr/bin/env python3
"""A gh CLI stand-in for the calls tools/release_hosting.GitHub makes. State lives in FAKE_GH_STATE,
uploaded assets in FAKE_GH_STORE/<tag>/<name>, and every invocation is appended to FAKE_GH_LOG.
Anything else (delete, --clobber, edits of other fields) exits non-zero so tests catch it."""
import hashlib
import json
import os
from pathlib import Path
import sys

state_path = Path(os.environ['FAKE_GH_STATE'])
store = Path(os.environ['FAKE_GH_STORE'])
args = sys.argv[1:]
with open(os.environ['FAKE_GH_LOG'], 'a') as log:
    log.write(json.dumps(args) + '\n')
state = json.loads(state_path.read_text()) if state_path.is_file() else {'next': 1, 'releases': {}}
fail = os.environ.get('FAKE_GH_FAIL_UPLOAD', '')


def save():
    state_path.write_text(json.dumps(state, indent=1))


def die(message, code=1):
    print(message, file=sys.stderr)
    sys.exit(code)


def option(name):
    return args[args.index(name) + 1] if name in args else None


if args[:2] == ['api', '--paginate'] and args[2].endswith('/releases?per_page=100'):
    for release in state['releases'].values():
        print(json.dumps({key: release[key] for key in ('id', 'tag_name', 'draft', 'prerelease', 'immutable')}
                         | {'assets': [{k: a[k] for k in ('id', 'name', 'size', 'state', 'digest')}
                                       for a in release['assets']]}))
elif args[:3] == ['api', '--method', 'PATCH']:
    release_id = int(args[3].rsplit('/', 1)[1])
    fields = args[4:]
    if sorted(fields[i] for i in range(0, len(fields), 2)) != ['-F', '-f'] or 'draft=false' not in fields:
        die(f'unexpected PATCH {fields}', 3)
    release = next(r for r in state['releases'].values() if r['id'] == release_id)
    release['draft'] = False
    release['make_latest'] = next(f.split('=', 1)[1] for f in fields if f.startswith('make_latest='))
    save()
elif args[:2] == ['release', 'create']:
    tag = args[2]
    if '--draft' not in args or tag in state['releases']:
        die('create must be a new draft', 3)
    state['releases'][tag] = {'id': state['next'], 'tag_name': tag, 'draft': True, 'prerelease': False,
                              'immutable': False, 'title': option('--title'), 'notes': option('--notes'),
                              'assets': []}
    state['next'] += 1
    save()
elif args[:2] == ['release', 'upload'] and '--clobber' not in args:
    tag, source = args[2], Path(args[3])
    release = state['releases'][tag]
    if any(a['name'] == source.name for a in release['assets']):
        die(f'asset under the same name already exists: {source.name}')
    (store/tag).mkdir(parents=True, exist_ok=True)
    data = source.read_bytes()
    state_name = 'uploaded'
    if source.name == fail:
        data, state_name = data[: len(data) // 2], 'starter'
    (store/tag/source.name).write_bytes(data)
    release['assets'].append({'id': state['next'], 'name': source.name, 'size': len(data), 'state': state_name,
                              'digest': 'sha256:' + hashlib.sha256(data).hexdigest()})
    state['next'] += 1
    save()
    if state_name != 'uploaded':
        die('upload interrupted')
else:
    die(f'fake gh refuses: {args}', 3)

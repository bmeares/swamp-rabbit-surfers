#!/usr/bin/env python3
"""Publish Swamp Rabbit Surfers releases: big files to GitHub releases, small files to hsna.

    plan        what goes where (offline)
    github      create/upload/publish GitHub releases update-<version> (installers-<revision>)
    verify      archive, GitHub API digests and anonymous GitHub downloads (read-only)
    promote     channels, manifests, SHA256SUMS and small patches to hsna, after verify
    check-live  every channel and artifact URL on https://swamprabbitsurfers.com/update/ (read-only)
    trail       a completed Three.js trail build to /new/

github, promote and trail only print what they would do unless given --execute together with
--notified-bennett '<when and how Bennett was told>'. Nothing here deletes or prunes remote files,
rsyncs the release archive or writes it. See deploy/RELEASES.md for the runbook.
"""
import argparse
import datetime
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys

import landing_page
from release_hosting import (MiB, ORIGIN, REPO, GitHub, HashCache, ReleaseError, asset_problems,
                             check_github_public, check_public, environment_network,
                             inventory, local_files, plan, release_notes, tag_for)

ROOT = Path(__file__).resolve().parents[1]
REMOTE = '/srv/swamp-rabbit-surfers'
WORK = ROOT/'build/hsna-release'
GiB = 1 << 30


def say(*parts):
    print(*parts, flush=True)


def version_key(tag):
    name = tag.split('-', 1)[1]
    return tuple(int(p) if p.isdigit() else 0 for p in name.replace('-', '.').split('.'))


class Target:
    """The hsna web root over ssh, or a local directory when host is empty (offline tests)."""

    def __init__(self, host, root):
        self.host, self.root = host, root.rstrip('/')

    def dest(self, relative=''):
        path = f'{self.root}/{relative}'
        return f'{self.host}:{path}' if self.host else path

    def run(self, script):
        command = ['ssh', '-o', 'BatchMode=yes', self.host, script] if self.host else ['sh', '-c', script]
        result = subprocess.run(command, capture_output=True, text=True)
        if result.returncode:
            raise ReleaseError(f'{self.host or "local"}: {result.stderr.strip()[:400]}')
        return result.stdout

    def rsync(self, *args):
        command = ['rsync', *args]
        say('+', shlex.join(command))
        subprocess.run(command, check=True)


def gate(args, action):
    """Refuse a remote change unless --execute and a pre-publication notification are given."""
    if not args.execute:
        say(f'DRY RUN: {action} not performed. Re-run with --execute --notified-bennett "<when/how>".')
        return False
    note = (args.notified_bennett or '').strip()
    if len(note) < 8:
        raise SystemExit('Refusing: tell Bennett before publishing, then pass --notified-bennett '
                         '"<when and how he was told>".')
    args.work.mkdir(parents=True, exist_ok=True)
    with (args.work/'audit.log').open('a') as log:
        log.write(json.dumps({'at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
                              'action': action, 'argv': sys.argv[1:], 'notified_bennett': note}) + '\n')
    say(f'EXECUTE: {action} (Bennett notified: {note})')
    return True


def load(args, verify_archive=True):
    cache = HashCache(args.cache)
    say(f'Reading channels and hashing release directories under {args.root} (cached in {args.cache})')
    return inventory(args.root, args.key, cache, args.public_key, verify_archive)


def selected_tags(args, inv):
    tags = sorted(inv.tags, key=version_key)
    if args.tag:
        unknown = set(args.tag) - set(tags)
        if unknown:
            raise SystemExit(f'Not referenced by any channel: {sorted(unknown)}')
        tags = [t for t in tags if t in args.tag]
    return tags


def cmd_plan(args):
    inv = load(args, verify_archive=not args.fast)
    result = plan(inv, args.small_max, args.budget)
    out = args.out or args.work/'plan.json'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(result, indent=1) + '\n')
    for name, channel in result['channels'].items():
        say(f'channel {name}: {channel["version"]} (abi {channel["abi"]})')
    for tag, item in sorted(result['github_releases'].items(), key=lambda kv: version_key(kv[0])):
        say(f'github {tag}: {item["assets"]} assets, {item["bytes"] / GiB:.2f} GiB from {item["directory"]}/')
    say(f'{result["referenced_artifacts"]} referenced URLs, {result["referenced_bytes"] / GiB:.2f} GiB')
    say(f'hsna keeps {len(result["hsna_local_files"])} files, {result["hsna_local_bytes"] / MiB:.1f} MiB '
        f'(files <= {args.small_max / MiB:g} MiB, budget {args.budget / MiB:g} MiB); '
        f'{len(result["served_from_github"])} referenced URLs stream from GitHub when not on hsna')
    say(f'wrote {out}')


def github_state(args, gh, inv, tags):
    releases = gh.releases()
    problems = {}
    for tag in tags:
        release = releases.get(tag)
        found = asset_problems(release, inv.tags[tag])
        problems[tag] = found
    return releases, problems


def cmd_github(args):
    inv = load(args)
    gh, net = GitHub(args.repo, args.gh), environment_network()
    tags = selected_tags(args, inv)
    releases = gh.releases()
    work = []
    for tag in tags:
        files, release = inv.tags[tag], releases.get(tag)
        assets = {a['name']: a for a in (release or {}).get('assets', [])}
        blocking = [p for p in asset_problems(release, files) if not p.endswith(': missing')
                    and p != 'release does not exist']
        if blocking:
            raise SystemExit(f'{tag}: existing release does not match the archive; it is never overwritten '
                             f'or deleted automatically. Review by hand:\n  ' + '\n  '.join(blocking))
        missing = sorted((n for n in files if n not in assets), key=lambda n: files[n][0])
        if release and release.get('immutable') and missing:
            raise SystemExit(f'{tag}: immutable release is missing {missing}')
        size = sum(files[n][0] for n in missing)
        state = 'missing' if release is None else ('draft' if release['draft'] else 'published')
        say(f'{tag}: release {state}; {len(files) - len(missing)}/{len(files)} assets present; '
            f'{len(missing)} to upload ({size / GiB:.2f} GiB)')
        work.append((tag, missing))
    if not any(missing or releases.get(tag) is None or releases[tag]['draft'] for tag, missing in work):
        say('All selected releases are published and complete.')
    elif not gate(args, f'GitHub releases {", ".join(t for t, _ in work)} on {args.repo}'):
        return
    else:
        for tag, missing in work:
            if releases.get(tag) is None:
                gh.create_draft(tag, tag, release_notes(tag, inv.tags[tag]))
                say(f'{tag}: draft created')
            directory = inv.directory(tag)
            for name in missing:
                say(f'{tag}: uploading {name} ({inv.tags[tag][name][0]} bytes)')
                gh.upload(tag, directory/name)
            release = gh.releases().get(tag)
            problems = asset_problems(release, inv.tags[tag])
            if problems:
                raise SystemExit(f'{tag}: uploaded assets do not match; release left as is:\n  '
                                 + '\n  '.join(problems))
            if release['draft']:
                gh.publish(release['id'], latest=(tag == args.latest))
                say(f'{tag}: published')
    failures = verify_github(args, inv, gh, net, [t for t, _ in work])
    if failures:
        raise SystemExit(1)


def verify_github(args, inv, gh, net, tags):
    releases, problems = github_state(args, gh, inv, tags)
    failures = 0
    for tag in tags:
        release = releases.get(tag)
        found = list(problems[tag])
        if release and release['draft']:
            found.append('release is still a draft (not publicly downloadable)')
        if not found:
            found = check_github_public(inv, tag, net, args.full, args.repo)
        if found:
            failures += 1
            say(f'FAIL {tag}:\n  ' + '\n  '.join(found[:40]) + (f'\n  ... {len(found) - 40} more' if len(found) > 40 else ''))
        else:
            say(f'OK {tag}: {len(inv.tags[tag])} assets match by name, size and sha256 digest; anonymous '
                f'HEAD and Range{" and full sha256" if args.full else ""} succeed through GitHub\'s redirect')
    return failures


def cmd_verify(args):
    inv = load(args)
    say(f'Archive OK: {len(inv.channels)} channels verify, {len(inv.artifacts)} referenced files match '
        f'their signed sizes/hashes and SHA256SUMS')
    if verify_github(args, inv, GitHub(args.repo, args.gh), environment_network(), selected_tags(args, inv)):
        raise SystemExit(1)


def cmd_check_live(args):
    inv = load(args)
    problems = check_public(inv, args.base, environment_network(), channels=inv.channels, full=args.full)
    for problem in problems:
        say('FAIL', problem)
    if problems:
        raise SystemExit(1)
    say(f'OK {args.base}: {len(inv.channels)} channels byte-identical to the archive and verified; '
        f'{len(inv.artifacts)} artifacts answer HEAD 200 and Range 206 with the signed length, no redirects')


def stage(args, inv, local):
    """Generated files for hsna in build/hsna-release/stage-*: channels, abi metadata, landing page."""
    label = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
    root = args.work/f'stage-{label}'
    (root/'update').mkdir(parents=True)
    for name, text in inv.channels.items():
        (root/'update'/name).write_text(text)
    for name in inv.metadata:
        shutil.copyfile(inv.archive/name, root/'update'/name)
    landing_page.write(root/'update', root/'site')
    (root/'artifacts.list').write_text(''.join(f'{p}\n' for p in local))
    # Nothing but these shapes may reach hsna: no legacy channel trees, no release payloads.
    for path in root.rglob('*'):
        relative = path.relative_to(root).as_posix()
        if path.is_dir() or relative == 'artifacts.list' or relative.startswith('site/'):
            continue
        name = relative.removeprefix('update/')
        if '/' in name or not (name.startswith(('stable', 'abi')) and name.endswith('.json')
                               or name == 'index.html'):
            raise ReleaseError(f'unexpected staged file {relative}')
    for relative, size in local.items():
        tag, name = tag_for(relative)
        if size > args.small_max and name not in ('manifest.json', 'SHA256SUMS', 'revision.json'):
            raise ReleaseError(f'{relative} is too large for hsna')
    return root


def cmd_promote(args):
    inv = load(args)
    gh, net = GitHub(args.repo, args.gh), environment_network()
    target = Target(args.host, args.remote_root)
    if verify_github(args, inv, gh, net, sorted(inv.tags, key=version_key)):
        if args.execute:
            raise SystemExit('Refusing to promote: GitHub releases are incomplete or unverified.')
        say('DRY RUN continues to show the rest; with --execute promotion would stop here.')
    local = local_files(inv, args.small_max, args.budget)
    root = stage(args, inv, local)
    say(f'Staged {root}: {len(inv.channels)} channels, {len(local)} small release files '
        f'({sum(local.values()) / MiB:.1f} MiB)')
    available = int(target.run(f'df -PB1 {shlex.quote(target.root)} | awk \'NR==2 {{print $4}}\'').strip())
    needed = sum(local.values()) + sum(p.stat().st_size for p in root.rglob('*') if p.is_file())
    say(f'{args.host or "local"}: {available / GiB:.1f} GiB free; this promotion adds at most '
        f'{needed / MiB:.1f} MiB')
    if available - needed < args.min_free:
        raise SystemExit(f'Refusing: fewer than {args.min_free / GiB:g} GiB would remain free.')
    target.run(f'test -d {shlex.quote(target.root + "/update")}')
    common = ['-rt', '--chmod=D755,F644']
    # Generated files are compared by content and left alone (mtime and ETag too) when unchanged.
    by_content = ['-rc', '--chmod=D755,F644']
    artifact_sync = [*common, '--ignore-existing', f'--files-from={root/"artifacts.list"}',
                     f'{inv.archive}/', target.dest('update/')]
    channels = sorted(inv.channels)
    others = [n for n in sorted(os.listdir(root/'update')) if n not in channels]
    if not args.execute:
        target.rsync('--dry-run', '--itemize-changes', *artifact_sync)
        target.rsync('--dry-run', '--itemize-changes', *by_content,
                     *[str(root/'update'/n) for n in others + channels], target.dest('update/'))
        target.rsync('--dry-run', '--itemize-changes', *by_content, f'{root/"site"}/', target.dest('site/'))
    if not gate(args, f'promote {len(channels)} channels and {len(local)} files to {target.dest()}'):
        problems = check_public(inv, args.base, net, channels=None)
        say('Current public serving of the staged artifacts: '
            + ('OK' if not problems else f'{len(problems)} problems'))
        for problem in problems:
            say('  ', problem)
        shutil.rmtree(root)
        return
    # 1. Small release files; existing files are never replaced, then must hash as staged.
    target.rsync(*artifact_sync)
    listing = ' '.join(shlex.quote(p) for p in local)
    remote = {}
    for line in target.run(f'cd {shlex.quote(target.root + "/update")} && sha256sum -- {listing}').splitlines():
        value, name = line.split(maxsplit=1)
        remote[name.lstrip('*')] = value
    wrong = [p for p in local if remote.get(p) != inv.tags[tag_for(p)[0]][tag_for(p)[1]][1]]
    if wrong:
        raise SystemExit('Refusing to switch channels: these hsna files differ from the archive and '
                         'were left untouched:\n  ' + '\n  '.join(wrong))
    # 2. Every URL the new channels name must already work publicly, before any channel changes.
    problems = check_public(inv, args.base, net, channels=None)
    if problems:
        raise SystemExit('Refusing to switch channels; public URLs fail:\n  ' + '\n  '.join(problems))
    # 3. Keep the channels being replaced (a few KiB) for rollback, then metadata and the landing
    #    pointer, then the channels, each renamed into place.
    backup = f'{target.root}/release-meta/channels-{root.name.removeprefix("stage-")}'
    target.run(f'set -e; mkdir -p {shlex.quote(backup)}; cd {shlex.quote(target.root + "/update")}; '
               f'for f in stable*.json; do [ -e "$f" ] && cp -p -- "$f" {shlex.quote(backup)}/; done; true')
    say(f'Previous channels saved in {backup} (rollback: deploy/RELEASES.md)')
    target.rsync('--delay-updates', *by_content, *[str(root/'update'/n) for n in others], target.dest('update/'))
    target.rsync('--delay-updates', *by_content, *[str(root/'update'/n) for n in channels], target.dest('update/'))
    target.rsync('--delay-updates', *by_content, f'{root/"site"}/', target.dest('site/'))
    problems = check_public(inv, args.base, net, channels=inv.channels, artifacts=False)
    if problems:
        raise SystemExit('Channels were promoted but do not verify publicly:\n  ' + '\n  '.join(problems)
                         + '\nRoll back with the previous channel files (deploy/RELEASES.md).')
    say(f'Promoted {len(channels)} channels; all {len(inv.artifacts)} URLs verified at {args.base}')
    shutil.rmtree(root)


def cmd_trail(args):
    build = args.web_build.resolve()
    for name in ('index.html', 'ride/cyclist.glb', 'ride/bike.glb', 'ride/forest.hdr', 'ride/CREDITS.txt',
                 'ride/city/atlas.bin', 'ride/city/search.bin', 'ride/falls/ground.bin',
                 'ride/falls/park.glb', 'ride/downtown/city.json', 'ride/grove/grove.json',
                 'ride/sights/srt_truss_bridge_30m.glb', 'ride/hd/rock-color.webp', 'ride/hd/sky.webp',
                 'ride/photos/falls.webp'):
        if not (build/name).is_file():
            raise ReleaseError(f'Missing {build/name}')
    if not any((build/'assets').glob('view-*.js')) or not any((build/'assets').glob('index-*.js')):
        raise ReleaseError('Missing bundled Three.js or menu code')
    target = Target(args.host, args.remote_root)
    label = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%S.%fZ')
    release = f'trail-releases/{label}'
    say(f'Trail release {build} -> {target.dest(release)}. Only site/new will switch.')
    if not gate(args, f'trail release {label}'):
        return
    # Stage outside the web root. Never replace an unrelated file or a real directory.
    root = shlex.quote(target.root)
    check = ('test -d site && { test ! -e site/new || test -L site/new; } || '
             '{ echo "Expected site/ and an unused /new or a release link" >&2; exit 1; }')
    target.run(f'set -e; cd {root}; {check}; mkdir -p trail-releases; mkdir {release}')
    target.rsync('-rt', '--chmod=D755,F644', '--include=/index.html', '--include=/assets/***',
                 '--include=/ride/***', '--exclude=*', f'{build}/', target.dest(release + '/'))
    target.run(f'set -e; cd {root}; {check}; test -s {release}/index.html; '
               f'ln -s ../{release} trail-releases/{label}.next; '
               f'mv -Tf trail-releases/{label}.next site/new')
    say(f'Published {args.base.removesuffix("update/")}new/ ({label})')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument('--root', type=Path, default=Path('/mnt/data_pool/greenville/update'),
                        help='release archive (read only)')
    common.add_argument('--key', type=Path, default=Path.home()/'.config/swamp-rabbit-surfers/update-signing.pem',
                        help='re-signs historical channels that name the old origin')
    common.add_argument('--public-key', type=Path, default=ROOT/'game/update/public.pem')
    common.add_argument('--work', type=Path, default=WORK, help='plans, staging and the audit log')
    common.add_argument('--cache', type=Path, default=WORK/'hash-cache.json')
    common.add_argument('--repo', default=REPO)
    common.add_argument('--gh', default='gh')
    common.add_argument('--small-max', type=int, default=16*MiB, help='largest file hsna keeps (bytes)')
    common.add_argument('--budget', type=int, default=256*MiB, help='total small release files on hsna (bytes)')
    common.add_argument('--full', action='store_true', help='also download every file and compare sha256')
    common.add_argument('--host', default='bmeares@hsna', help='ssh destination; empty for a local directory')
    common.add_argument('--remote-root', default=REMOTE)
    common.add_argument('--base', default=ORIGIN, help='public /update/ URL checked before and after')
    common.add_argument('--min-free', type=int, default=2*GiB)
    common.add_argument('--execute', action='store_true', help='perform remote changes (default: dry run)')
    common.add_argument('--notified-bennett', metavar='NOTE', help='when and how Bennett was told; required')
    commands = parser.add_subparsers(dest='command', required=True, metavar='command')
    sub = commands.add_parser('plan', parents=[common], help='what goes where (offline)')
    sub.add_argument('--out', type=Path)
    sub.add_argument('--fast', action='store_true', help='skip hashing the archive')
    sub.set_defaults(run=cmd_plan)
    sub = commands.add_parser('github', parents=[common], help='create, upload and publish GitHub releases')
    sub.add_argument('--tag', action='append', help='update-<version> or installers-<revision>; default all active')
    sub.add_argument('--latest', help='mark this tag as the repository\'s latest release (default: none)')
    sub.set_defaults(run=cmd_github)
    sub = commands.add_parser('verify', parents=[common], help='archive, GitHub digests and downloads (read only)')
    sub.add_argument('--tag', action='append')
    sub.set_defaults(run=cmd_verify)
    sub = commands.add_parser('promote', parents=[common], help='small files and channels to hsna')
    sub.set_defaults(run=cmd_promote)
    sub = commands.add_parser('check-live', parents=[common], help='every public URL (read only)')
    sub.set_defaults(run=cmd_check_live)
    sub = commands.add_parser('trail', parents=[common], help='a Three.js trail build to /new/')
    sub.add_argument('--web-build', type=Path, default=ROOT/'build/trail-web')
    sub.set_defaults(run=cmd_trail)
    args = parser.parse_args()
    try:
        args.run(args)
    except ReleaseError as error:
        raise SystemExit(f'Refusing: {error}')


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Offline installer rehearsal: real signatures, mock SSH/SCP/HTTPS, disposable userdata."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASE = 'https://swamprabbitsurfers.com/update/'
ABI = int(re.search(r'^const ABI := (\d+)$', (ROOT / 'game/update/updater.gd').read_text(), re.M)[1])
CHANNEL = f'stable-abi{ABI}.json'


def run(command, **kwargs):
    return subprocess.run(command, check=True, capture_output=True, text=True, **kwargs)


def main():
    with tempfile.TemporaryDirectory(prefix='srs-deck-install-check-') as directory:
        work = Path(directory)
        repo = work / 'repo'
        for sub in ['tools', 'game/update', 'assets-src/steam/ingame']:
            (repo / sub).mkdir(parents=True)
        installer = repo / 'tools/deck_install.sh'
        shutil.copy2(ROOT / 'tools/deck_install.sh', installer)
        shutil.copy2(ROOT / 'tools/deck_steam.py', repo / 'tools/deck_steam.py')
        shutil.copy2(ROOT / 'game/update/updater.gd', repo / 'game/update/updater.gd')
        shutil.copy2(ROOT / '.godot-version', repo / '.godot-version')
        # Probe the same Engine.get_version_info().string used by publication,
        # rather than reproducing the installer's formatting in its own fixture.
        probe = work / 'engine-string.gd'
        probe.write_text('extends SceneTree\nfunc _initialize():\n print("ENGINE ", Engine.get_version_info().string)\n quit()\n')
        info = run(['godot', '--headless', '--path', str(work), '--script', str(probe)], env=dict(os.environ, XDG_DATA_HOME=str(work / 'engine-userdata')))
        engine_string = next(line[7:] for line in info.stdout.splitlines() if line.startswith('ENGINE '))
        (repo / 'game/icon.png').write_bytes(b'fixture icon')
        for name in ['portrait', 'wide', 'hero', 'logo', 'icon']:
            (repo / f'assets-src/steam/ingame/{name}.png').write_bytes(name.encode())
        (repo / 'assets-src/steam/ingame/logo-position.json').write_text('{"version":1,"logoPosition":{"pinnedPosition":"CenterCenter","nWidthPct":"50","nHeightPct":"50"}}')
        private = work / 'fixture-private.pem'
        run(['openssl', 'genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:2048', '-out', str(private)])
        run(['openssl', 'pkey', '-in', str(private), '-pubout', '-out', str(repo / 'game/update/public.pem')])
        transport = work / 'transport'
        transport.mkdir()
        log = work / 'transport.log'
        mapping = work / 'downloads.json'
        for name, source in {
            'ssh': '''import os,subprocess,sys
assert sys.argv[1]=='fixture-deck'
with open(os.environ['SRS_TRANSPORT_LOG'],'a') as f:f.write('ssh\\n')
sys.exit(subprocess.call(['/bin/bash','-c',sys.argv[2]]))
''',
            'scp': '''import os,pathlib,shutil,sys
with open(os.environ['SRS_TRANSPORT_LOG'],'a') as f:f.write('scp\\n')
args=[a for a in sys.argv[1:] if a!='-q']
args=[a.removeprefix('fixture-deck:') for a in args]
destination=pathlib.Path(args[-1])
for name in args[:-1]:
 source=pathlib.Path(name)
 shutil.copy2(source,destination/source.name if destination.is_dir() else destination)
''',
            'curl': '''import json,os,shutil,sys
args=sys.argv[1:];destination=args[args.index('-o')+1];url=args[-1]
with open(os.environ['SRS_TRANSPORT_LOG'],'a') as f:f.write('curl '+url+'\\n')
downloads=json.load(open(os.environ['SRS_DOWNLOADS']))
if url not in downloads:raise SystemExit('fixture refuses unconfigured network URL '+url)
shutil.copyfile(downloads[url],destination)
''',
        }.items():
            path = transport / name
            path.write_text('#!/usr/bin/env python3\n' + source)
            path.chmod(0o755)
        environment = dict(os.environ, PATH=str(transport) + os.pathsep + os.environ['PATH'], DECK='fixture-deck',
                           SRS_TRANSPORT_LOG=str(log), SRS_DOWNLOADS=str(mapping), SRS_DECK_BACKUP_DIR=str(work / 'local backups'))
        # Quoting must survive both the local shell and SSH's remote command shell.
        target = work / "deck root 'quoted' $(touch GOTCHA)"
        game = target / 'Games/SwampRabbitSurfers'
        user = target / 'userdata/Swamp Rabbit Surfers'
        game.mkdir(parents=True)
        user.mkdir(parents=True)
        preserved = {'slot_1.json': b'{"rabbit_bucks":400}', 'settings.json': b'{"quality":"Ultra"}',
                     'cache/tiles/valid.bin': b'valid tile cache', 'cache/build/valid.bin': b'valid build cache',
                     'shader_cache/valid.bin': b'valid shader cache', 'updates3/active.json': b'old ABI metadata'}
        for name, data in preserved.items():
            path = user / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        old_executable = game / 'swamp_rabbit_surfers.x86_64'
        shutil.copy2(shutil.which('sleep'), old_executable)
        other = work / 'unrelated/SwampRabbitSurfers/swamp_rabbit_surfers.x86_64'
        other.parent.mkdir(parents=True)
        shutil.copy2(shutil.which('sleep'), other)
        installed_process = subprocess.Popen([str(old_executable), '90'])
        unrelated_process = subprocess.Popen([str(other), '90'])
        try:
            release = work / 'release'
            bundle = release / 'SwampRabbitSurfers'
            bundle.mkdir(parents=True)
            for name in ['swamp_rabbit_surfers.x86_64', 'swamp_rabbit_surfers.pck', 'libterrain.linux.release.x86_64.so', 'launch.sh', 'README.txt']:
                (bundle / name).write_text('#!/bin/sh\nexit 0\n' if name.endswith(('x86_64', '.sh')) else 'fixture bundle')
                (bundle / name).chmod(0o755)
            archive = release / 'swamp_rabbit_surfers-9.1.0-linux.tar.gz'
            with tarfile.open(archive, 'w:gz') as output:
                output.add(bundle, arcname='SwampRabbitSurfers')
            checksums = release / 'SHA256SUMS'
            checksums.write_text(hashlib.sha256(archive.read_bytes()).hexdigest() + '  ' + archive.name + '\n')
            content = work / 'content.pck'
            content.write_bytes(b'verified fixture content')
            channel = work / CHANNEL

            def envelope(version='9.1.0', data=content.read_bytes(), installer_url=None, content_url=None, **changes):
                payload = {'schema': 1, 'abi': ABI, 'engine': engine_string, 'version': version,
                           'platforms': {'linux': {'url': BASE + f'releases/{version}/linux-content.pck',
                                                  'installer': BASE + f'releases/{version}/{archive.name}',
                                                  'sha256': hashlib.sha256(data).hexdigest(), 'bytes': len(data)}}}
                payload.update(changes)
                if installer_url is not None:
                    payload['platforms']['linux']['installer'] = installer_url
                if content_url is not None:
                    payload['platforms']['linux']['url'] = content_url
                raw = json.dumps(payload, separators=(',', ':'))
                signature = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', str(private)], input=raw.encode(), capture_output=True, check=True).stdout
                return json.dumps({'payload': raw, 'signature': base64.b64encode(signature).decode()})

            old_content = b'previous healthy pack'
            updates = user / f'updates{ABI}'
            updates.mkdir()
            old = envelope('9.0.0', old_content)
            (updates / 'active.json').write_text(old)
            (updates / (hashlib.sha256(old_content).hexdigest() + '.pck')).write_bytes(old_content)
            valid = envelope()
            channel.write_text(valid)
            urls = {BASE + CHANNEL: str(channel), BASE + f'releases/9.1.0/{archive.name}': str(archive),
                    BASE + 'releases/9.1.0/SHA256SUMS': str(checksums), BASE + 'releases/9.1.0/linux-content.pck': str(content)}
            mapping.write_text(json.dumps(urls))

            def install(*args, success=True):
                result = subprocess.run([str(installer), '--test-root', str(target), *args], env=environment, capture_output=True, text=True)
                if (result.returncode == 0) != success:
                    raise AssertionError(result.stdout + result.stderr)
                return result

            dry = install('--dry-run')
            assert f'ABI={ABI}' in dry.stdout and BASE + CHANNEL in dry.stdout and engine_string in dry.stdout and not log.exists()
            install()
            installed_process.wait(timeout=2)
            assert installed_process.returncode < 0 and unrelated_process.poll() is None
            assert (updates / 'active.json').read_text() == valid
            assert (updates / 'previous.json').read_text() == old
            assert list(game.parent.glob('SwampRabbitSurfers.prev-*'))
            for name, data in preserved.items():
                assert (user / name).read_bytes() == data, name
            backup = next((work / 'local backups').glob('*.tgz'))
            with tarfile.open(backup) as saved:
                assert 'Swamp Rabbit Surfers/settings.json' in saved.getnames()
                assert not any(name.endswith('.pck') or '/cache/' in name for name in saved.getnames())
            print(f'DECK_INSTALL_CHECK PASS signed ABI {ABI} install, exact-PID stop, backup, previous pack, untouched saves/settings/caches')

            # A good cached pack is reused without a network download; recovery history remains intact.
            del urls[BASE + 'releases/9.1.0/linux-content.pck']
            mapping.write_text(json.dumps(urls))
            install()
            assert (updates / 'previous.json').read_text() == old
            print('DECK_INSTALL_CHECK PASS verified pack reuse preserves previous healthy selection')

            revision = BASE + 'installers/9.1.0-steam1/'
            urls[revision + archive.name] = str(archive)
            urls[revision + 'SHA256SUMS'] = str(checksums)
            mapping.write_text(json.dumps(urls))
            channel.write_text(envelope(installer_url=revision + archive.name))
            install()
            selected = json.loads(json.loads((updates / 'active.json').read_text())['payload'])
            assert selected['platforms']['linux']['installer'] == revision + archive.name
            # Restore the ordinary envelope for all subsequent rejection guards.
            channel.write_text(valid)
            install()
            print('DECK_INSTALL_CHECK PASS signed artwork-revision installer under installers/ is accepted')

            def rejected(raw, label):
                channel.write_text(raw)
                before = sorted(p.name for p in game.parent.glob('SwampRabbitSurfers.prev-*'))
                install(success=False)
                assert (updates / 'active.json').read_text() == valid
                assert before == sorted(p.name for p in game.parent.glob('SwampRabbitSurfers.prev-*'))
                print('DECK_INSTALL_CHECK PASS rejects', label, 'before install/selection changes')

            outer = json.loads(valid)
            outer['payload'] = outer['payload'].replace('9.1.0', '9.1.1')
            rejected(json.dumps(outer), 'tampered signature')
            rejected(envelope(abi=3), 'wrong ABI')
            rejected(envelope(engine='4.7-stable (official)'), 'wrong engine')
            rejected(envelope(content_url='https://bmeares.com/greenville/update/releases/9.1.0/linux-content.pck'), 'legacy content host')
            rejected(envelope(content_url=revision + 'linux-content.pck'), 'content URL under installers/')
            urls[BASE + 'releases/9.1.0/linux-content.pck'] = str(content)
            mapping.write_text(json.dumps(urls))
            # Signed metadata can still refer to an incomplete or corrupted download.
            rejected(envelope(data=b'wrong byte length'), 'wrong byte length')
            rejected(envelope(data=b'x' * len(content.read_bytes())), 'wrong SHA256 with correct byte length')
            channel.write_text(valid)
            install('--info')
            install('--art-only')
            assert all((game / f'Steam/{name}.png').is_file() for name in ['portrait', 'wide', 'hero', 'logo', 'icon'])
            assert (game / 'Steam/logo-position.json').is_file() and (game / 'icon.png').read_bytes() == b'icon'
            del urls[BASE + CHANNEL]
            mapping.write_text(json.dumps(urls))
            install('--src', str(release), '--no-preseed')
            assert (updates / 'active.json').read_text() == valid
            print('DECK_INSTALL_CHECK PASS info, isolated art-only, and offline local release without preseed')
            assert not (Path.cwd() / 'GOTCHA').exists()
            print('DECK_INSTALL_CHECK PASS quoted paths never execute shell substitutions; no real network or Steam actions')

            # Exercise the real Steam lifecycle functions with a fake Upholds=
            # service. Its client immediately relaunches unless runtime-masked.
            state_file = work / 'steam-state.json'
            daemon = '''import json,os,pathlib,re,sys,time
path=pathlib.Path(os.environ['SRS_STEAM_STATE']);state=json.loads(path.read_text())
name=pathlib.Path(sys.argv[0]).name;args=sys.argv[1:];code=0
if name=='pgrep':
 code=0 if (state['gaming'] and re.fullmatch(args[-1],state['comm']) if '-x' in args else state['running']) else 1
elif name=='steam':
 state['running']=False;state['active']=False
 if state['gaming'] and not state['masked']:state['running']=True;state['active']=True
elif name=='systemd-run':state['desktop_starts']+=1;state['running']=True
elif name=='sleep':time.sleep(0.001)
elif name=='systemctl':
 args=[arg for arg in args if arg not in ['--user','--runtime','--quiet']]
 action=args[0];unit=args[-1]
 if action=='is-active':code=0 if (state['gaming'] if unit=='gamescope-session.target' else state['active']) else 3
 elif action=='is-enabled':print('masked-runtime' if state['masked'] else 'static')
 elif action in ['mask','unmask','start','stop']:
  if unit!='steam-launcher.service':raise SystemExit('fixture refuses session/target mutation')
  if action=='mask':state['mask_calls']+=1;state['masked']=True
  elif action=='unmask':state['unmask_calls']+=1;state['masked']=False
  elif action=='start':state['active']=True;state['running']=True
  elif action=='stop':state['active']=False;state['running']=False
 else:raise SystemExit('unexpected systemctl action '+action)
if name not in ['pgrep','sleep'] and not (name=='systemctl' and args[0] in ['is-active','is-enabled']):
 temporary=path.with_name(path.name+'.'+str(os.getpid()));temporary.write_text(json.dumps(state));os.replace(temporary,path)
sys.exit(code)
'''
            for name in ['pgrep', 'steam', 'systemd-run', 'systemctl', 'sleep']:
                mock = transport / name
                mock.write_text('#!/usr/bin/env python3\n' + daemon)
                mock.chmod(0o755)
            source = installer.read_text()
            remote_function = source[source.index('remote() {'):source.index('if [[ $MODE == dry ]]')]
            steam_functions = source[source.index('# Restore only a runtime mask'):source.index('install_art() {')]
            shell = work / 'steam-lifecycle.sh'
            shell.write_text('set -euo pipefail\nDECK=fixture-deck\nRD=$1\nRESTART=$2\nsay() { echo "$*"; }\n' + remote_function + steam_functions + '''
stop_steam
if [[ $RESTART == 1 ]]; then
 python3 -c 'import json,os;s=json.load(open(os.environ["SRS_STEAM_STATE"]));assert s["masked"] and not s["running"]'
fi
[[ $3 != fail ]] || exit 7
start_steam
''')
            baseline = {'gaming': True, 'comm': 'gamescope-wl', 'running': True, 'active': True, 'masked': False,
                        'mask_calls': 0, 'unmask_calls': 0, 'desktop_starts': 0}
            for label, restart, masked, expected_status in [('normal', '1', False, 0), ('fail', '1', False, 7), ('masked', '1', True, 1), ('bypass', '0', False, 0)]:
                initial = dict(baseline, masked=masked)
                state_file.write_text(json.dumps(initial))
                stage = work / ('steam-' + label)
                stage.mkdir()
                result = subprocess.run(['bash', str(shell), str(stage), restart, label], env=dict(environment, SRS_STEAM_STATE=str(state_file)), capture_output=True, text=True)
                assert result.returncode == expected_status, result.stdout + result.stderr
                final = json.loads(state_file.read_text())
                assert final['running'] and final['masked'] == masked and final['desktop_starts'] == 0, final
                assert final['mask_calls'] == final['unmask_calls'] == (1 if label in ['normal', 'fail'] else 0), final
            print('DECK_INSTALL_CHECK PASS gamescope-wl managed restart blocks Upholds race, restores owned mask on failure, preserves preexisting mask, and bypasses with no-restart')
        finally:
            for process in [installed_process, unrelated_process]:
                if process.poll() is None:
                    process.terminate()
                process.wait(timeout=3)


if __name__ == '__main__':
    main()

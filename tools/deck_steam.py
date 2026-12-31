#!/usr/bin/env python3
"""Install the game shortcut and library artwork in a local Steam library (stdlib only).

  python3 -I deck_steam.py info  [--name "Swamp Rabbit Surfers"]
  python3 -I deck_steam.py ensure --exe /path/launch.sh --start-dir /path/ --icon /path/icon.png [--name ...]
  python3 -I deck_steam.py art --src <dir with portrait.png wide.png hero.png logo.png> [--name ...]
  python3 -I Steam/add_to_steam.py install [--game-dir <game folder>] [--steam-dir <Steam folder>]

The shortcut is found by name, then by game launcher. Custom --name targets only that name. Its appid is READ from
shortcuts.vdf (Steam has stored a random appid there since 2023; the classic crc32(exe + name) | 0x80000000 is only
used when this script has to add a new shortcut, and is printed for reference). Grid art is named after that appid:
  portrait.png -> <appid>p.png   wide.png -> <appid>.png   hero.png -> <appid>_hero.png   logo.png -> <appid>_logo.png
Any other file or symlink for the same slot (.jpg / .webp, a stale symlink) is removed so Steam can't pick the old one.
All writes refuse to run while Steam runs (Steam rewrites its configuration on exit).
Every write keeps a timestamped backup next to the original.
"""
import argparse, filecmp, glob, json, os, plistlib, shutil, struct, subprocess, sys, time, zlib
from pathlib import Path

STEAM = os.path.expanduser('~/.local/share/Steam')
NAME = 'Swamp Rabbit Surfers'
ART = {'portrait.png': '{a}p.png', 'wide.png': '{a}.png', 'hero.png': '{a}_hero.png', 'logo.png': '{a}_logo.png'}


def parse(d, i=0):
	out = {}
	while True:
		t = d[i]; i += 1
		if t == 8:
			return out, i
		j = d.index(b'\0', i); k = d[i:j].decode('utf-8', 'surrogateescape'); i = j + 1
		if t == 0:
			v, i = parse(d, i)
		elif t == 1:
			j = d.index(b'\0', i); v = d[i:j].decode('utf-8', 'surrogateescape'); i = j + 1
		elif t == 2:
			v = struct.unpack('<I', d[i:i + 4])[0]; i += 4
		else:
			raise SystemExit('unsupported vdf type %d' % t)
		out[k] = v


def dump(o):
	b = bytearray()
	for k, v in o.items():
		kb = k.encode('utf-8', 'surrogateescape') + b'\0'
		if isinstance(v, dict):
			b += b'\0' + kb + dump(v)
		elif isinstance(v, int):
			b += b'\2' + kb + struct.pack('<I', v & 0xFFFFFFFF)
		else:
			b += b'\1' + kb + v.encode('utf-8', 'surrogateescape') + b'\0'
	return bytes(b + b'\x08')


def steam_roots(explicit=None):
	if explicit:
		return [Path(explicit).expanduser().resolve()]
	home = Path.home()
	if sys.platform == 'darwin':
		paths = [home / 'Library/Application Support/Steam']
	elif sys.platform == 'win32':
		paths = []
		try:
			import winreg
			with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r'Software\Valve\Steam') as key:
				paths.append(Path(winreg.QueryValueEx(key, 'SteamPath')[0]))
		except (ImportError, OSError):
			pass
		paths.extend(Path(os.environ.get(k, fallback)) / 'Steam' for k, fallback in
			[('PROGRAMFILES(X86)', r'C:\Program Files (x86)'), ('PROGRAMFILES', r'C:\Program Files')])
	else:
		paths = [Path(STEAM), Path(os.environ.get('XDG_DATA_HOME', home / '.local/share')) / 'Steam',
			home / '.steam/steam', home / '.steam/root',
			home / '.var/app/com.valvesoftware.Steam/.local/share/Steam']
	return list(dict.fromkeys(p.expanduser().resolve() for p in paths))


def users(steam_dir=None):
	# Keep distinct native and Flatpak installs, but never edit the same symlinked install twice.
	us = sorted({str(p.resolve()) for root in steam_roots(steam_dir)
		for p in (root / 'userdata').glob('*') if p.is_dir() and p.name.isdigit() and p.name != '0'})
	return us


def load(user):
	p = user + '/config/shortcuts.vdf'
	if not os.path.exists(p):
		return p, {'shortcuts': {}}
	d = open(p, 'rb').read()
	try:
		root, _ = parse(d)
	except (IndexError, ValueError, struct.error) as error:
		raise SystemExit('Could not read shortcuts.vdf. Check your Non-Steam games in Steam before trying again.') from error
	if dump(root) != d:
		raise SystemExit('shortcuts.vdf does not round-trip; not touching it')
	return p, root


def fields(entry):
	# Steam and other shortcut tools use both AppName/Exe and appname/exe.
	return {key.lower(): value for key, value in entry.items()}


def find(root, name, exe=None):
	current = legacy = None
	for k, s in root['shortcuts'].items():
		values = fields(s)
		if values.get('appname') == name:
			return k, s
		if name != NAME:
			continue
		# Recognize a manually added launcher, even if Steam called it "launch.sh".
		# Never claim other shortcuts just because a parent folder contains the game name.
		target = values.get('exe', '').strip('"')
		if exe and target == exe:
			current = k, s
		elif target.replace('\\', '/').endswith(('/SwampRabbitSurfers/launch.sh',
				'/SwampRabbitSurfers/swamp_rabbit_surfers.x86_64', '/SwampRabbitSurfers/swamp_rabbit_surfers.exe')):
			legacy = k, s
	return current or legacy or (None, None)


def classic_appid(exe, name):
	return zlib.crc32((exe + name).encode()) | 0x80000000


def steam_running():
	if sys.platform == 'win32':
		result = subprocess.run(['tasklist', '/FI', 'IMAGENAME eq steam.exe', '/FO', 'CSV', '/NH'], capture_output=True, text=True)
		if result.returncode:
			raise SystemExit('Could not check whether Steam is running; close Steam and try again.')
		return any(line.lower().startswith('"steam.exe",') for line in result.stdout.splitlines())
	try:
		result = subprocess.run(['pgrep', '-x', 'steam|steam.exe|steam_osx|Steam'], capture_output=True)
	except FileNotFoundError:
		raise SystemExit('Cannot check Steam processes: pgrep is required. No files were changed.')
	if result.returncode not in (0, 1):
		raise SystemExit('Could not check whether Steam is running. No files were changed.')
	return result.returncode == 0


def require_steam_closed():
	if steam_running():
		raise SystemExit('Steam is running. Exit Steam completely, run this helper again, then reopen Steam.')


def launch_target(directory):
	directory = Path(directory).expanduser().resolve()
	if sys.platform == 'darwin':
		app = directory / 'Swamp Rabbit Surfers.app'
		with (app / 'Contents/Info.plist').open('rb') as f:
			binary = plistlib.load(f)['CFBundleExecutable']
		candidates = [app / 'Contents/MacOS' / binary]
	elif sys.platform == 'win32':
		candidates = [directory / 'swamp_rabbit_surfers.exe', directory / 'game.exe']
	else:
		candidates = [directory / 'launch.sh']
	for candidate in candidates:
		if candidate.is_file():
			return str(candidate), str(directory)
	raise SystemExit('No game launcher found in %s' % directory)


def write_atomic(path, data):
	path = Path(path)
	path.parent.mkdir(parents=True, exist_ok=True)
	tmp = path.with_name(path.name + '.tmp.srs-' + str(os.getpid()))
	try:
		with tmp.open('wb') as f:
			f.write(data)
		os.replace(tmp, path)
	finally:
		tmp.unlink(missing_ok=True)


def logo_position(source):
	path = Path(source) / 'logo-position.json'
	if not path.exists():
		return None  # Older art-only folders leave the player's position untouched.
	data = json.loads(path.read_text())
	position = data['logoPosition']
	if data.get('nVersion') != 1 or position.get('pinnedPosition') not in (
		'BottomLeft', 'UpperLeft', 'CenterCenter', 'UpperCenter', 'BottomCenter'):
		raise SystemExit('Unsupported Steam logo position in %s' % path)
	if any(not isinstance(position.get(k), (int, float)) or not 0 < position[k] <= 100 for k in ('nWidthPct', 'nHeightPct')):
		raise SystemExit('Invalid Steam logo size in %s' % path)
	return data


def main(argv=None):
	ap = argparse.ArgumentParser()
	ap.add_argument('cmd', choices=['info', 'ensure', 'art', 'install'])
	ap.add_argument('--name', default=NAME)
	ap.add_argument('--exe'); ap.add_argument('--start-dir'); ap.add_argument('--icon')
	ap.add_argument('--src'); ap.add_argument('--game-dir'); ap.add_argument('--steam-dir')
	a = ap.parse_args(argv)
	if a.cmd == 'install':
		game_dir = a.game_dir or str(Path(__file__).resolve().parent.parent)
		a.exe, a.start_dir = launch_target(game_dir)
		a.src = a.src or str(Path(__file__).resolve().parent)
		a.icon = str(Path(a.src).resolve() / 'icon.png')
	if a.cmd in ('ensure', 'install') and (not a.exe or not a.start_dir):
		ap.error('ensure requires --exe and --start-dir')
	if a.cmd in ('art', 'install') and not a.src:
		ap.error('art requires --src')
	if a.cmd == 'install':
		for name in [*ART, 'icon.png']:
			if not (Path(a.src) / name).is_file():
				raise SystemExit('Missing bundled artwork: %s' % (Path(a.src) / name))
	position = logo_position(a.src) if a.cmd in ('art', 'install') else None
	us = users(a.steam_dir)
	if not us:
		raise SystemExit('No Steam user profile found. Sign in to Steam once, exit it, then run this helper again.')
	if a.cmd != 'info':
		require_steam_closed()
	stamp = time.strftime('%Y%m%dT%H%M%S') + '-' + str(time.time_ns() % 1000000000)
	for user in us:
		p, root = load(user)
		k, s = find(root, a.name, a.exe)
		values = fields(s or {})
		appid = values.get('appid')
		can_assign_id = appid is None and a.cmd in ('install', 'ensure')
		if s is not None and not isinstance(appid, int) and not can_assign_id:
			raise SystemExit('Invalid Steam shortcut ID. Check the game shortcut in Steam before trying again.')
		uid = os.path.basename(user)
		if a.cmd == 'info':
			if s is None:
				print('SHORTCUT user=%s none' % uid); continue
			print('SHORTCUT user=%s idx=%s appid=%d classic_crc_appid=%d exe=%s start=%s icon=%s' % (
				uid, k, appid, classic_appid(values.get('exe', ''), values.get('appname', '')),
				values.get('exe'), values.get('startdir'), values.get('icon')))
			for f in sorted(glob.glob('%s/config/grid/%d*' % (glob.escape(user), appid))):
				print('  GRID %s %s' % (os.path.basename(f), ('-> ' + os.readlink(f)) if os.path.islink(f) else os.path.getsize(f)))
		if a.cmd in ('ensure', 'install'):
			exe = '"%s"' % a.exe
			if appid is None:
				appid = classic_appid(exe, a.name)
				if any(fields(other).get('appid') == appid for other in root['shortcuts'].values()):
					raise SystemExit('Another Steam shortcut uses this ID. Choose a different game folder and try again.')
			want = {'appid': appid, 'appname': a.name, 'exe': exe, 'StartDir': a.start_dir, 'icon': a.icon or ''}
			if s is None:
				k = str(max([int(x) for x in root['shortcuts']] + [-1]) + 1)
				s = {**want,
					'ShortcutPath': '', 'LaunchOptions': '', 'IsHidden': 0, 'AllowDesktopConfig': 1, 'AllowOverlay': 1, 'OpenVR': 0,
					'Devkit': 0, 'DevkitGameID': '', 'DevkitOverrideAppID': 0, 'LastPlayTime': 0, 'FlatpakAppID': '', 'sortas': '', 'tags': {}}
				root['shortcuts'][k] = s
				changed = ['new']
			else:
				spelling = {f.lower(): f for f in s}
				want = {spelling.get(f.lower(), f): v for f, v in want.items()}
				changed = [f for f, v in want.items() if s.get(f) != v]
				for f in changed:
					s[f] = want[f]
			if not changed:
				print('SHORTCUT user=%s appid=%d UNCHANGED' % (uid, appid))
			else:
				require_steam_closed()
				if os.path.exists(p):
					shutil.copy2(p, p + '.bak.deck-' + stamp)
				write_atomic(p, dump(root))
				print('SHORTCUT user=%s appid=%d CHANGED %s' % (uid, appid, changed))
		if a.cmd in ('art', 'install'):
			if s is None:
				print('ART user=%s: no shortcut, skipped' % uid); continue
			grid = user + '/config/grid'
			position_path = Path(grid) / ('%d.json' % appid)
			current_position = json.loads(position_path.read_text()) if position and position_path.exists() else {}
			updated_position = dict(current_position, **position) if position else None
			os.makedirs(grid, exist_ok=True)
			bak = grid + '/.srs-art-bak-' + stamp
			for src, pat in ART.items():
				sp = os.path.join(a.src, src)
				if not os.path.exists(sp):
					print('ART missing %s, slot kept' % sp); continue
				base = pat.format(a=appid)
				stem = base[:-4]
				require_steam_closed()
				unchanged = False
				for old in glob.glob(glob.escape(grid) + '/' + stem + '.*'):
					if os.path.splitext(old)[0] != grid + '/' + stem:
						continue
					if Path(old).suffix.lower() not in ('.png', '.jpg', '.jpeg', '.webp', '.gif', '.tga'):
						continue  # appid.json stores logo placement, not a stale wide image.
					if os.path.basename(old) == base and not os.path.islink(old) and filecmp.cmp(old, sp, shallow=False):
						unchanged = True
						continue  # already this art (re-run): nothing to back up
					os.makedirs(bak, exist_ok=True)
					shutil.move(old, bak + '/' + os.path.basename(old))
				if not unchanged:
					write_atomic(grid + '/' + base, Path(sp).read_bytes())
				print('ART %s -> %s (%d bytes)%s' % (src, base, os.path.getsize(grid + '/' + base), ' UNCHANGED' if unchanged else ''))
			if position and updated_position != current_position:
				require_steam_closed()
				if position_path.exists() or position_path.is_symlink():
					os.makedirs(bak, exist_ok=True)
					shutil.copy2(position_path, Path(bak) / position_path.name, follow_symlinks=False)
				write_atomic(position_path, (json.dumps(updated_position, indent=2) + '\n').encode())
				print('ART logo centered -> %s' % position_path.name)
			if os.path.isdir(bak):
				print('ART previous files in %s' % bak)


if __name__ == '__main__':
	main()

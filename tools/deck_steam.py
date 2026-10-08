#!/usr/bin/env python3
"""b40 DECK: Steam non-Steam-shortcut helper. Runs ON the Steam Deck (stdlib only; tools/deck_install.sh copies it over).

  python3 -I deck_steam.py info  [--name "Swamp Rabbit Surfers"]
  python3 -I deck_steam.py ensure --exe /path/launch.sh --start-dir /path/ --icon /path/icon.png [--name ...]
  python3 -I deck_steam.py art --src <dir with portrait.png wide.png hero.png logo.png> [--name ...]

The shortcut is found by name (appname) or by an exe containing "SwampRabbitSurfers". Its appid is READ from
shortcuts.vdf (Steam has stored a random appid there since 2023; the classic crc32(exe + name) | 0x80000000 is only
used when this script has to add a new shortcut, and is printed for reference). Grid art is named after that appid:
  portrait.png -> <appid>p.png   wide.png -> <appid>.png   hero.png -> <appid>_hero.png   logo.png -> <appid>_logo.png
Any other file or symlink for the same slot (.jpg / .webp, a stale symlink) is removed so Steam can't pick the old one.
`ensure` refuses to write shortcuts.vdf while Steam runs (Steam rewrites it on exit), unless --force.
Every write keeps a timestamped backup next to the original.
"""
import argparse, filecmp, glob, os, shutil, struct, subprocess, sys, time, zlib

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


def users():
	us = sorted(p for p in glob.glob(STEAM + '/userdata/*') if os.path.basename(p).isdigit() and os.path.basename(p) != '0')
	return [u for u in us if os.path.exists(u + '/config/shortcuts.vdf')] or us


def load(user):
	p = user + '/config/shortcuts.vdf'
	if not os.path.exists(p):
		return p, {'shortcuts': {}}
	d = open(p, 'rb').read()
	root, _ = parse(d)
	if dump(root) != d:
		raise SystemExit('shortcuts.vdf does not round-trip; not touching it')
	return p, root


def find(root, name):
	for k, s in root['shortcuts'].items():
		if s.get('appname') == name or 'SwampRabbitSurfers' in s.get('exe', ''):
			return k, s
	return None, None


def classic_appid(exe, name):
	return zlib.crc32((exe + name).encode()) | 0x80000000


def steam_running():
	return subprocess.run(['pgrep', '-f', 'ubuntu12_32/steam( |$)'], capture_output=True).returncode == 0


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument('cmd', choices=['info', 'ensure', 'art'])
	ap.add_argument('--name', default=NAME)
	ap.add_argument('--exe'); ap.add_argument('--start-dir'); ap.add_argument('--icon')
	ap.add_argument('--src'); ap.add_argument('--force', action='store_true')
	a = ap.parse_args()
	us = users()
	if not us:
		raise SystemExit('no Steam userdata')
	stamp = time.strftime('%Y%m%dT%H%M%S')
	for user in us:
		p, root = load(user)
		k, s = find(root, a.name)
		uid = os.path.basename(user)
		if a.cmd == 'info':
			if s is None:
				print('SHORTCUT user=%s none' % uid); continue
			print('SHORTCUT user=%s idx=%s appid=%d classic_crc_appid=%d exe=%s start=%s icon=%s' % (
				uid, k, s['appid'], classic_appid(s.get('exe', ''), s.get('appname', '')), s.get('exe'), s.get('StartDir'), s.get('icon')))
			for f in sorted(glob.glob('%s/config/grid/%d*' % (user, s['appid']))):
				print('  GRID %s %s' % (os.path.basename(f), ('-> ' + os.readlink(f)) if os.path.islink(f) else os.path.getsize(f)))
		elif a.cmd == 'ensure':
			exe = '"%s"' % a.exe
			want = {'appname': a.name, 'exe': exe, 'StartDir': a.start_dir, 'icon': a.icon or ''}
			if s is None:
				k = str(max([int(x) for x in root['shortcuts']] + [-1]) + 1)
				s = {'appid': classic_appid(exe, a.name), 'appname': a.name, 'exe': exe, 'StartDir': a.start_dir, 'icon': a.icon or '',
					'ShortcutPath': '', 'LaunchOptions': '', 'IsHidden': 0, 'AllowDesktopConfig': 1, 'AllowOverlay': 1, 'OpenVR': 0,
					'Devkit': 0, 'DevkitGameID': '', 'DevkitOverrideAppID': 0, 'LastPlayTime': 0, 'FlatpakAppID': '', 'sortas': '', 'tags': {}}
				root['shortcuts'][k] = s
				changed = ['new']
			else:
				changed = [f for f, v in want.items() if s.get(f) != v]
				for f in changed:
					s[f] = want[f]
			if not changed:
				print('SHORTCUT user=%s appid=%d UNCHANGED' % (uid, s['appid'])); continue
			if steam_running() and not a.force:
				raise SystemExit('SHORTCUT user=%s needs %s but Steam is running; stop Steam first' % (uid, changed))
			if os.path.exists(p):
				shutil.copy2(p, p + '.bak.deck-' + stamp)
			tmp = p + '.tmp'
			open(tmp, 'wb').write(dump(root))
			os.replace(tmp, p)
			print('SHORTCUT user=%s appid=%d CHANGED %s' % (uid, s['appid'], changed))
		elif a.cmd == 'art':
			if s is None:
				print('ART user=%s: no shortcut, skipped' % uid); continue
			grid = user + '/config/grid'
			os.makedirs(grid, exist_ok=True)
			bak = grid + '/.srs-art-bak-' + stamp
			for src, pat in ART.items():
				sp = os.path.join(a.src, src)
				if not os.path.exists(sp):
					print('ART missing %s, slot kept' % sp); continue
				base = pat.format(a=s['appid'])
				stem = base[:-4]
				for old in glob.glob(grid + '/' + stem + '.*'):
					if os.path.splitext(old)[0] != grid + '/' + stem:
						continue
					if os.path.basename(old) == base and not os.path.islink(old) and filecmp.cmp(old, sp, shallow=False):
						continue  # already this art (re-run): nothing to back up
					os.makedirs(bak, exist_ok=True)
					shutil.move(old, bak + '/' + os.path.basename(old))
				shutil.copyfile(sp, grid + '/' + base)
				print('ART %s -> %s (%d bytes)' % (src, base, os.path.getsize(grid + '/' + base)))
			if os.path.isdir(bak):
				print('ART previous files in %s' % bak)


if __name__ == '__main__':
	main()

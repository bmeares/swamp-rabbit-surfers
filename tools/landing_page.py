#!/usr/bin/env python3
"""The public download page at https://swamprabbitsurfers.com/ (b47; /greenville/update/ redirects here).
publish_updates.py calls write() after every release; run by hand to rebuild the page from the live channel:
    python tools/landing_page.py [--update-root /mnt/data_pool/greenville/update] [--site /mnt/data_pool/greenville/site]
The page is plain UTF-8 HTML with screenshots from tools/landing/shots/ copied to <site>/shots/.
Deployment: python3 tools/deploy_hsna.py (see deploy/README.md).
"""
import argparse,html,json,shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SHOTS=ROOT/'tools/landing/shots'
CAPTIONS={'b40_falls':'Falls Park on the Reedy','b40_liberty':'Liberty Bridge at night','b40_main':'Main Street at dusk','b40_unity':'Unity Park'}
# label, size hint and a short install note per platform, in page order
PLATFORMS=[('windows','Windows','64-bit, full download','Unzip the whole folder and run swamp_rabbit_surfers.exe. Unsigned; Windows does not update in-game, so get new versions here.'),
           ('macos','macOS','small launcher','Unzip and open the app. It is ad-hoc signed, not notarized: the first time, right-click the app and choose Open.'),
           ('linux','Linux and Steam Deck','small launcher','Extract the whole archive and run launch.sh.'),
           ('android','Android','small launcher','Install the APK (allow installs from your browser if asked). Install over an older version to keep your saves.')]

def render(version,notes,installers,steam_artwork=None):
    e=html.escape
    rows=''.join(f'<li><a class="dl" href="{e(installers[k])}">{e(label)}</a> <span class="hint">{e(hint)}</span><p>{e(note)}</p></li>'
                 for k,label,hint,note in PLATFORMS if installers.get(k))
    shots=''.join(f'<figure><img src="shots/{p.name}" alt="{e(CAPTIONS.get(p.stem,"Screenshot"))}" loading="lazy" width="1600" height="900"><figcaption>{e(CAPTIONS.get(p.stem,""))}</figcaption></figure>'
                  for p in sorted(SHOTS.glob('*.jpg')))
    steam = '<p class="small">Steam artwork and setup helpers are included in desktop downloads. Close Steam, then run the helper in the Steam folder to add the game and its artwork together.</p>'
    if steam_artwork:
        steam += f'<p class="small"><a href="{e(steam_artwork["url"])}">Download Steam artwork and setup helpers</a> for an existing installation. Extract the Steam folder into the game folder.</p>'
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Swamp Rabbit Surfers</title>
<link rel="icon" type="image/png" href="shots/icon.png">
<meta name="description" content="A relaxed open-world ride through Greenville, South Carolina.">
<style>
:root{{--bg:#14251f;--fg:#fff3d8;--muted:#cdbf9f;--link:#ffd38b;--card:#1c3129}}
*{{box-sizing:border-box}}
body{{margin:0;background:var(--bg);color:var(--fg);font:18px/1.55 system-ui,-apple-system,"Segoe UI",sans-serif}}
main{{max-width:52rem;margin:0 auto;padding:2.5rem 16px 4rem}}
h1{{font-size:2rem;margin:0 0 .25rem}}
h2{{font-size:1.25rem;margin:2.5rem 0 .75rem}}
.version{{color:var(--muted);margin:0 0 1.25rem}}
a{{color:var(--link)}}
ul{{list-style:none;padding:0;margin:0}}
li{{background:var(--card);border-radius:10px;padding:.9rem 1.1rem;margin:.6rem 0}}
li p{{margin:.3rem 0 0;color:var(--muted);font-size:.95rem}}
.dl{{font-weight:650;font-size:1.1rem}}
.hint{{color:var(--muted);font-size:.9rem;margin-left:.4rem}}
.shots{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,22rem),1fr));gap:12px}}
figure{{margin:0}}
img{{display:block;width:100%;height:auto;border-radius:8px}}
figcaption{{color:var(--muted);font-size:.85rem;margin-top:.3rem}}
.small{{color:var(--muted);font-size:.9rem}}
</style>
</head>
<body>
<main>
<h1>Swamp Rabbit Surfers</h1>
<p class="version">Version {e(version)}</p>
<p>A relaxed open-world ride through Greenville, South Carolina. Bike, skate and scoot the Swamp Rabbit Trail, Main Street and Falls Park, help out around town, and watch the days and seasons go by.</p>
<h2>Download</h2>
<ul>{rows}</ul>
<p class="small">macOS, Linux, Steam Deck and Android install a small launcher that downloads the game data on first launch. After that the game works offline, and updates are offered in Settings &gt; Game updates or from the pause menu. Saves are kept across updates.</p>
{steam}
<h2>Play in your browser</h2>
<p><a class="dl" href="/play/">Play the Godot browser edition</a></p>
<p class="small">Play without installing. A desktop browser with WebGL 2 and S3TC texture support is recommended. The initial download is large and loading may take a minute. Browser saves stay in this browser; downloads offer native graphics and offline installation.</p>
<h2>Screenshots</h2>
<div class="shots">{shots}</div>
<h2>What's new in {e(version)}</h2>
<p>{e(notes)}</p>
</main>
</body>
</html>
'''

def write(update_root,site,version=None,notes=None,installers=None,steam_artwork=None):
    update_root,site=Path(update_root),Path(site)
    if version is None:
        channels=[json.loads(json.loads(path.read_text())['payload']) for path in update_root.glob('stable*.json')]
        payload=max(channels,key=lambda item:tuple(map(int,item['version'].split('.'))))
        version,notes,installers=payload['version'],payload.get('notes',''),payload.get('installers',{})
        steam_artwork=payload.get('steam_artwork')
    (site/'shots').mkdir(parents=True,exist_ok=True)
    shutil.copy2(ROOT/'game/icon.png',site/'shots/icon.png')
    for p in SHOTS.glob('*.jpg'):shutil.copy2(p,site/'shots'/p.name)
    (site/'index.html.next').write_text(render(version,notes or '',installers,steam_artwork),encoding='utf-8')
    (site/'index.html.next').replace(site/'index.html')
    # the old update page: a plain pointer for anything that bypasses nginx's redirect
    (update_root/'index.html.next').write_text('<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=/"><title>Swamp Rabbit Surfers</title><a href="/">Swamp Rabbit Surfers downloads</a>\n',encoding='utf-8')
    (update_root/'index.html.next').replace(update_root/'index.html')

if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--update-root',default='/mnt/data_pool/greenville/update')
    ap.add_argument('--site',default='/mnt/data_pool/greenville/site')
    a=ap.parse_args()
    write(a.update_root,a.site)
    print('wrote',Path(a.site)/'index.html')

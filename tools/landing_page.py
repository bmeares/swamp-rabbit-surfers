#!/usr/bin/env python3
"""The public download page at https://swamprabbitsurfers.com/ (b47; /greenville/update/ redirects here).
publish_updates.py calls write() after every release; run by hand to rebuild the page from the live channel:
    python tools/landing_page.py [--update-root /mnt/data_pool/greenville/update] [--site /mnt/data_pool/greenville/site]
The page is plain UTF-8 HTML. Godot captures from tools/landing/shots/ go to <site>/shots/ and the two web fonts
from tools/landing/fonts/ (subsets of game/ui/fonts/, OFL) go to <site>/fonts/.
From 2.71, the page also includes two short original recordings in listen/.
Keep the older template for rollbacks so a restored channel describes the game it serves.
Deployment: python3 tools/deploy_hsna.py promote (see deploy/RELEASES.md).
"""
import argparse,html,json,shutil
from pathlib import Path
if __package__:
    from .landing import greenville
else:
    from landing import greenville
ROOT=Path(__file__).resolve().parents[1]
SHOTS=ROOT/'tools/landing/shots'
FONTS=ROOT/'tools/landing/fonts'
SITE_URL='https://swamprabbitsurfers.com/'
SUNDAY=(2,66,0)   # first release with Sunday Rides, the Pinckney cottage and Godot 4.8 stable (ABI 7)
DECEMBER=(2,67,0) # Falls Park and downtown rebuilt, Christmas, fishing, front doors, two on one sofa
TOGETHER=(2,69,0) # Local story roles and split-screen maps
PARTY=(2,68,0)    # Party Mode made new
OLDER=None        # gallery marker for pictures that stand in for 2.66 content on older pages
FRESH=(2,66,0)    # installs older than this need one fresh install (new engine and launcher boundary)
FLOWERS=(2,71,0)  # Pressed flowers, new cottage records and rooftop routes

# key, label, size hint and short install notes per platform, in page order
PLATFORMS=[('windows','Windows','Full download',
            ('Unzip the whole folder and run swamp_rabbit_surfers.exe.','The app is unsigned. New versions for Windows come from this page.')),
           ('macos','macOS','Small launcher',
            ('Unzip the app and move it to Applications.','The app is ad hoc signed and has no Apple notarization.')),
           ('linux','Linux and Steam Deck','Small launcher',
            ('Extract the whole archive and run launch.sh.','On Steam Deck, do this in Desktop Mode.')),
           ('android','Android','Small launcher',
            ('Install the APK and allow installs from your browser if asked.','Install over an older version to keep your saves.'))]

# Godot captures of the integrated game (build/poinsett), 1280x800 with a 720 wide copy; heroes 1920x1200 with a 960 copy.
HERO={'december':('hero-bridge','Two riders with flower baskets cross the Liberty Bridge above the Reedy River falls in fall'),
      'new':('hero-sunday','A rider with a flower basket crosses a suspension bridge above the Reedy River falls in Sunday Rides'),
      'old':('hero-party','Two riders on yellow bikes wait at a checkered start line on a brick street under bunting')}
FEATURES=[  # since, shot, kicker, title, text, alt
    (SUNDAY,'sunday-cafe','Windows, macOS, Linux and Steam Deck','Sunday Rides',
     'Start above the Reedy, turn around for Main Street, or follow the trail past Unity Park to the café. '
     'There’s no clock to beat. Coast along the bends, ring the bell for low daisies and hop for the high ones. '
     'Every neighbor has their own response to a bouquet.',
     'A rider coasts down a sunny path toward the Swamp Rabbit Café and Grocery'),
    (SUNDAY,'along-the-reedy','Free Play','Along the Reedy',
     'Meet Mary at the Bike Valet under South Main Street and ride upstream to The Commons together. '
     'Hold forward and your bike follows the trail. Stop anywhere and she waits. '
     'A picture at the end unlocks a green postcard border with a bicycle postmark.',
     'A green Along the Reedy postcard of two riders with flower baskets on the Swamp Rabbit Trail'),
    (SUNDAY,'cottage-evening','Hampton-Pinckney','A little place on Pinckney Street',
     'Rock on the porch, then step inside to decorate with the Cottage Catalog. '
     'Pin favorite postcards by the door and play records on Steve’s console. '
     'The Long Way Home is a guitar and piano duet written for this room.',
     'The cottage living room at night with a fire, a blue sofa, a quilted bed and string lights'),
    (SUNDAY,'music-garden','Unity Park','A Little Music',
     'Ride the eight colored keys in the music garden near the splash pad to play the bells. '
     'Take a different line on the way back to change the tune.',
     'A rider pedals across rainbow-colored pavement keys beside a row of tall chime bells'),
    (SUNDAY,'time-trial','South Hudson Street','The little clock',
     'Look for a clock above a flower box. Ride straight past, or slow down and press X on Deck or F on a keyboard. '
     'Follow the gold arrows past The Commons to the finish. The clock keeps your fastest time.',
     'A rider on the trail approaches a small clock stand above a flower box near a wooden bridge'),
    ((0,),'party-mode','Party Mode','Ride together',
     'Race, play minigames or win a cup. Bring friends or race the computer.',
     'Two riders on yellow bikes at a checkered start line on a brick street'),
]
GALLERY=[  # since, shot, caption, alt (OLDER pictures show only before 2.66, so each grid holds six)
    ((0,),'river-trail','Unity Park','A rider follows the Swamp Rabbit Trail beside the Reedy River in Unity Park'),
    (SUNDAY,'cottage-porch','The cottage porch','A cream cottage with green shutters, a rocking chair porch and flower beds'),
    (SUNDAY,'record-player','The record console','The record player menu with five tracks and The Long Way Home playing'),
    (SUNDAY,'gingerbread','Linky Stone Park','A gingerbread house behind a white picket fence under the Academy Street bridge'),
    (SUNDAY,'sunday-bridge','Over the falls','A rider crosses a white suspension bridge above blue water in Sunday Rides'),
    (SUNDAY,'sunday-main','Main Street on a Sunday','A rider pedals down Main Street between striped awnings and flower planters'),
    (OLDER,'main-street','Downtown','A brick plaza on Main Street lined with trees and a street clock'),
]
# From 2.67 on: what is new first, then the older ones that stay on the page.
DECEMBER_FEATURES=[  # shot, kicker, title, text, alt
    ('falls-park','Falls Park','The falls and the bridge, rebuilt',
     'Falls Park, the Liberty Bridge and the fronts on Main Street have been built again. '
     'Ride over the curve of the bridge, then take the path below and look back at the falls.',
     'The Liberty Bridge curves around the falls of the Reedy River between fall trees, seen from above'),
    ('christmas-porch','December 24 to January 1','A present at your door',
     'Each day a new present stands at your cottage door. Pull the ribbon, lift the lid and read the letter that came with it. '
     'If your town is in another season, the game asks once whether winter should come.',
     'A neighbor in a red bobble hat kneels on a porch with string lights and opens a red present'),
    ('fishing','Unity Park, Falls Park and Furman Lake','Cast a line',
     'Borrow a rod from the fence by the water and wait for the float to go under. '
     'Who bites depends on the place, the hour, the season and the rain. The fish go back into the water.',
     'A neighbor by the river holds a largemouth bass in both hands'),
    ('flower-beds','Hampton-Pinckney','Flowers and front doors',
     'Plant the beds beside your porch and cut a bunch for a neighbor. Front doors answer now, too. '
     'Knock, and now and then somebody opens with a cookie for you or a small favor to ask.',
     'A neighbor with red hair holds a bunch of flowers beside garden beds and a cream cottage'),
    ('two-riders','Two players, one screen','Two on one sofa',
     'A second controller joins with Start. Ride side by side, fish from the same bank, '
     'help at the Bike Valet or hop into the seat of a trishaw.',
     'Two riders with flower baskets pedal along a trail under red and gold trees'),
]
DECEMBER_KEEPS=('sunday-cafe','cottage-evening','along-the-reedy','party-mode')
DECEMBER_GALLERY=[  # shot, caption, alt
    ('santa-ride','A ride with Santa','A rider beside Santa’s sleigh on a brick street lined with neighbors at dusk'),
    ('december-lights','Main Street in December','A rider on Main Street between lamp posts, lighted trees and small Christmas trees'),
    ('music-garden','The music garden','A rider pedals across rainbow-colored pavement keys beside a row of tall chime bells'),
]
DECEMBER_PICTURES=('record-player','gingerbread','cottage-porch')
PARTY_FEATURE=('party-karts','Up to twelve players','Party Mode, all new',
     'Six short games, a Greenville Cup with three tracks, and one Golden Carrot for the winner. '
     'Everyone on the sofa picks up a controller, and friends join online with a room code. The Cup stays on the sofa.',
     'Two riders race side by side in a crate kart full of peaches and a blue kart, on a city street at dusk')
TOGETHER_FEATURE=('ride-together','Two controllers, one story','Pass the pizza',
     'Ride up beside your partner and press X to take the pizza. Each rider has a map and an arrow pointing to the other. '
     'Meet up at the door, play the concert together or take on the computer as teammates in Party Mode.',
     'Split-screen riders on Main Street with separate maps and directions for the pizza delivery')
PARTY_GALLERY=[  # shot, caption, alt
    ('party-ducks','Duck Derby','Riders on big yellow ducks race down a river past rocks and a golden ring'),
    ('party-ball','Big Ball','Two players run after a beach ball as tall as they are, in front of cheering neighbors'),
]
CONTROLS=[('Move, steer, coast and brake','Left stick','W/A/S/D, release W to coast'),('Use or talk','X','F'),('Hop','A','Space'),
          ('Map','LB','M'),('Switch ride','Y','Tab'),('Camera','RB','P'),('Save a postcard','RT','Enter'),('Pause','Start','Esc')]

def version_key(version):
    return tuple(int(part) if part.isdigit() else 0 for part in str(version).split('.'))

def shown(since,key):
    return key<SUNDAY if since is OLDER else key>=since

def hero(key):
    return HERO['december' if key>=DECEMBER else 'new' if key>=SUNDAY else 'old']

def features(key):
    """(shot, kicker, title, text, alt) for each large picture, in page order."""
    if key>=PARTY:
        rows=[PARTY_FEATURE]+DECEMBER_FEATURES+[row[1:] for row in FEATURES if row[1] in DECEMBER_KEEPS and row[1]!='party-mode']
        if key>=TOGETHER: return [TOGETHER_FEATURE]+[row for row in rows if row[0]!='two-riders']
        return rows
    if key>=DECEMBER: return DECEMBER_FEATURES+[row[1:] for row in FEATURES if row[1] in DECEMBER_KEEPS]
    return [row[1:] for row in FEATURES if key>=row[0]]

def gallery_pictures(key):
    """(shot, caption, alt) for each small picture."""
    if key>=PARTY: return PARTY_GALLERY+DECEMBER_GALLERY+[row[1:] for row in GALLERY if row[1]=='cottage-porch']
    if key>=DECEMBER: return DECEMBER_GALLERY+[row[1:] for row in GALLERY if row[1] in DECEMBER_PICTURES]
    return [row[1:] for row in GALLERY if shown(row[0],key)]

def shot_files(version):
    """Every image the page for this version uses, srcset copies included."""
    key=version_key(version)
    if key >= FLOWERS:
        names = greenville.shots()
    else:
        names=[hero(key)[0]]+[row[0] for row in features(key)]+[row[0] for row in gallery_pictures(key)]
    files=[]
    for name in names:
        for candidate in (f'{name}.jpg',f'{name}-720.jpg',f'{name}-960.jpg'):
            if (SHOTS/candidate).exists() and candidate not in files: files.append(candidate)
    return files

CSS='''
@font-face{font-family:"Fraunces Display";src:url(fonts/fraunces-display.woff2) format("woff2");font-weight:730;font-display:swap}
@font-face{font-family:"Page Sans";src:url(fonts/page-sans.woff2) format("woff2");font-weight:400 700;font-display:swap}
:root{--ink:#251811;--walnut:#3b281e;--leather:#563b2c;--edge:#876442;--paper:#fff1d6;--oat:#e9d2ac;--honey:#f5bf66;--gold:#ffdf9e;--moss:#546439;--rust:#9a4a24;
--display:"Fraunces Display",Georgia,"Times New Roman",serif;--sans:"Page Sans","Source Sans 3",system-ui,-apple-system,"Segoe UI",sans-serif}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%;text-size-adjust:100%;scroll-padding-top:1rem}
@media (prefers-reduced-motion:no-preference){html{scroll-behavior:smooth}}
body{margin:0;background:var(--paper);color:var(--ink);font:480 1.125rem/1.6 var(--sans)}
img{display:block;max-width:100%;height:auto}
a{color:var(--rust);text-underline-offset:.18em}
a:focus-visible,.btn:focus-visible{outline:3px solid var(--honey);outline-offset:3px;border-radius:12px}
h1,h2,h3{font-family:var(--display);font-weight:730;line-height:1.08;letter-spacing:-.01em;margin:0}
.caps{font-weight:680;font-size:.78rem;letter-spacing:.14em;text-transform:uppercase}
.wrap{max-width:72rem;margin:0 auto;padding:0 clamp(1rem,4vw,2.5rem)}
.skip{position:absolute;left:-999px;top:.5rem;background:var(--honey);color:var(--ink);padding:.5rem 1rem;border-radius:10px;z-index:9}
.skip:focus{left:.5rem}
/* hero: the in-game title, a walnut card over a Godot still */
.hero{position:relative;background:var(--walnut);color:var(--paper);padding-bottom:.5rem}
.hero img{width:100%;aspect-ratio:4/3;object-fit:cover;object-position:72% 50%}
@media (min-width:40rem){.hero img{aspect-ratio:16/10}}
.cover{position:relative;margin:-2.5rem clamp(.75rem,4vw,2.5rem) 0;background:var(--walnut);border:3px solid var(--paper);border-radius:24px;
padding:1.5rem 1.4rem 1.4rem;box-shadow:0 6px 18px rgba(37,24,17,.35)}
.cover .caps{color:var(--honey);margin:0 0 .5rem}
.cover h1{font-size:clamp(2.5rem,9vw,4.4rem);color:var(--paper)}
.lede{margin:.8rem 0 1.2rem;color:var(--oat);max-width:34rem}
.actions{display:flex;flex-wrap:wrap;gap:.6rem}
.btn{display:inline-flex;align-items:center;justify-content:center;gap:.5rem;min-height:3rem;padding:.6rem 1.25rem;border-radius:14px;
font:680 1.05rem/1.2 var(--sans);text-decoration:none;border:2px solid var(--paper);color:var(--paper);background:transparent}
.btn:hover{background:var(--leather)}
.btn.primary{background:var(--honey);border-color:var(--gold);color:var(--ink)}
.btn.primary:hover{background:var(--gold)}
.meta{margin:1rem 0 0;color:var(--oat);font-size:.95rem}
.jump{display:flex;flex-wrap:wrap;gap:.2rem 1.1rem;margin:1.1rem 0 0;padding:.9rem 0 0;border-top:1px solid var(--leather);font-weight:620;font-size:.95rem}
.jump a{color:var(--gold);text-decoration:none}
.jump a:hover{text-decoration:underline}
@media (min-width:60rem){
 .hero{min-height:min(46rem,92vh);display:flex;align-items:center;padding:0}
 .hero picture{position:absolute;inset:0}
 .hero picture img{height:100%;aspect-ratio:auto}
 .hero::after{content:"";position:absolute;inset:0;background:linear-gradient(90deg,rgba(37,24,17,.55),rgba(37,24,17,0) 55%);pointer-events:none}
 .hero .wrap{position:relative;z-index:1;width:100%}
 .cover{margin:3rem 0;max-width:35rem;padding:2rem 2.2rem 1.6rem}
}
/* download band */
.band{background:var(--walnut);color:var(--paper);padding:clamp(2.5rem,6vw,4rem) 0}
.band h2,.section h2{font-size:clamp(1.9rem,4.5vw,2.6rem)}
.band .intro{color:var(--oat);margin:.6rem 0 1.6rem;max-width:42rem}
.notice{background:var(--paper);color:var(--ink);border-radius:16px;padding:1rem 1.2rem;margin:0 0 1.4rem;border-left:8px solid var(--honey)}
.notice strong{font-weight:700}
.platforms{list-style:none;padding:0;margin:0;display:grid;gap:1rem;grid-template-columns:1fr}
@media (min-width:40rem){.platforms{grid-template-columns:repeat(2,1fr)}}
@media (min-width:66rem){.platforms{grid-template-columns:repeat(4,1fr)}}
.platform{display:flex;flex-direction:column;background:var(--leather);border:2px solid var(--edge);border-radius:20px;padding:1.2rem 1.2rem 1.3rem}
.platform.suggested{border-color:var(--honey);box-shadow:0 0 0 2px var(--honey)}
.platform h3{font-size:1.45rem;color:var(--paper)}
.badge{display:none;align-self:flex-start;background:var(--honey);color:var(--ink);border-radius:999px;padding:.1rem .65rem;margin:0 0 .5rem;font-size:.72rem}
.suggested .badge{display:inline-block}
.hint{color:var(--gold);margin:.15rem 0 .8rem;font-size:.95rem;font-weight:620}
.platform .btn{margin-top:auto;width:100%}
.platform ul{margin:0 0 1rem;padding:0 0 0 1.1rem;color:var(--oat);font-size:.97rem}
.platform li{margin:.25rem 0}
.file{display:block;margin-top:.55rem;color:var(--oat);font-size:.78rem;opacity:.85;overflow-wrap:anywhere}
.facts{display:grid;gap:1rem 2rem;grid-template-columns:repeat(auto-fit,minmax(min(100%,19rem),1fr));margin:2rem 0 0;color:var(--oat)}
.facts h3{font-size:1.25rem;color:var(--paper);margin-bottom:.35rem}
.facts p{margin:.35rem 0}
.band a{color:var(--gold)}
.band .btn.primary{color:var(--ink)}
.play{display:flex;flex-wrap:wrap;gap:1rem 2rem;align-items:center;justify-content:space-between;margin:2.2rem 0 0;padding:1.4rem;
border:3px solid var(--paper);border-radius:24px}
.play h3{font-size:1.6rem}
.play p{margin:.4rem 0 0;color:var(--oat);max-width:40rem;font-size:.97rem}
.play .btn{flex:none}
/* features */
.section{padding:clamp(2.5rem,7vw,4.5rem) 0}
.section>.wrap>.caps{color:var(--moss);margin:0 0 .4rem}
.feature{display:grid;gap:1.2rem 3rem;align-items:center;margin:2.6rem 0 0}
.frame{margin:0;background:var(--paper);border:3px solid var(--walnut);border-radius:20px;overflow:hidden;box-shadow:0 8px 22px rgba(37,24,17,.22)}
.frame img{width:100%;aspect-ratio:16/10;object-fit:cover}
.feature .caps{color:var(--moss);margin:0 0 .35rem}
.feature h3{font-size:clamp(1.6rem,3.6vw,2.2rem)}
.feature p{margin:.7rem 0 0;max-width:34rem}
@media (min-width:52rem){.feature{grid-template-columns:7fr 5fr}.feature:nth-of-type(even){grid-template-columns:5fr 7fr}.feature:nth-of-type(even) .frame{order:2}}
.gallery{display:grid;gap:1.1rem;grid-template-columns:repeat(auto-fill,minmax(min(100%,19rem),1fr));margin:1.6rem 0 0}
.gallery figure{margin:0}
.gallery a{display:block;border:3px solid var(--walnut);border-radius:16px;overflow:hidden;background:var(--walnut)}
.gallery img{width:100%;aspect-ratio:16/10;object-fit:cover;transition:transform .3s ease}
@media (prefers-reduced-motion:no-preference){.gallery a:hover img{transform:scale(1.03)}}
.gallery figcaption{margin:.45rem .2rem 0;font-weight:620;font-size:.95rem}
/* controls and notes */
.cardset{display:grid;gap:1.4rem;grid-template-columns:repeat(auto-fit,minmax(min(100%,22rem),1fr));margin:1.6rem 0 0}
.panel{background:var(--walnut);color:var(--paper);border:3px solid var(--paper);outline:2px solid var(--walnut);border-radius:24px;padding:1.4rem}
.panel h3{font-size:1.5rem;margin-bottom:.8rem}
.panel p{color:var(--oat);margin:.8rem 0 0;font-size:.97rem}
table{width:100%;border-collapse:collapse;font-size:.98rem}
th,td{text-align:left;padding:.5rem .4rem;border-bottom:1px solid var(--leather);vertical-align:top}
thead th{color:var(--gold);font-size:.75rem;letter-spacing:.12em;text-transform:uppercase;font-weight:680}
tbody th{font-weight:560;color:var(--oat)}
td{font-weight:680}
.notes{white-space:pre-line}
footer{background:var(--ink);color:var(--oat);padding:2.2rem 0 2.6rem;font-size:.92rem}
footer p{margin:.35rem 0;max-width:48rem}
footer a{color:var(--gold)}
footer .name{font-family:var(--display);font-size:1.4rem;color:var(--paper);margin-bottom:.6rem}
'''

# Marks the visitor's platform and points the hero button at it. Without JavaScript every card stays as it is.
SCRIPT='''(function(){var u=navigator.userAgent,t=navigator.maxTouchPoints||0,p=null;
if(/Android/i.test(u))p='android';else if(/iPhone|iPad|iPod/.test(u)||(/Macintosh/.test(u)&&t>1))p=null;
else if(/Windows/.test(u))p='windows';else if(/Macintosh|Mac OS X/.test(u))p='macos';else if(/Linux|X11/.test(u)&&!/CrOS/.test(u))p='linux';
var c=p&&document.getElementById('dl-'+p);if(!c)return;c.classList.add('suggested');c.parentNode.insertBefore(c,c.parentNode.firstChild);
var b=document.getElementById('hero-download');if(b){b.textContent='Download for '+c.getAttribute('data-label');b.href='#dl-'+p;}})();'''

def picture(name,alt,sizes,width,height,small,eager=False):
    e=html.escape
    big=f'shots/{name}.jpg'
    srcset=f'shots/{name}-{small}.jpg {small}w, {big} {width}w' if (SHOTS/f'{name}-{small}.jpg').exists() else ''
    load='fetchpriority="high"' if eager else 'loading="lazy" decoding="async"'
    return (f'<img src="{big}"'+(f' srcset="{srcset}" sizes="{sizes}"' if srcset else '')+
            f' width="{width}" height="{height}" alt="{e(alt)}" {load}>')

# The Mac launchers of these versions embed a Tahoe-only terrain library. Their portable
# app carries the identical game pack with a broader native deployment target.
MAC_EDITIONS={'2.66.1':'2.66.1-mac1','2.67.0':'2.67.0-mac1','2.67.3':'2.67.3-mac1','2.68.0':'2.68.0-mac1',
              '2.69.0':'2.69.0-mac1','2.70.0':'2.70.0-mac1','2.71.0':'2.71.0-mac1','2.72.0':'2.72.0-mac1'}

def mac_download(version,launcher):
    edition=MAC_EDITIONS.get(version)
    if edition and launcher==SITE_URL+f'update/releases/{version}/swamp_rabbit_surfers-{version}-macos.zip':
        return SITE_URL+f'update/installers/{edition}/swamp_rabbit_surfers-{version}-macos-universal.zip'
    return launcher


def render(version,notes,installers,steam_artwork=None):
    e=html.escape
    key=version_key(version)
    if key >= FLOWERS:
        return greenville.render(version, notes, installers, steam_artwork, SITE_URL,
                                 PLATFORMS, mac_download, picture, CONTROLS)
    new=key>=SUNDAY
    december=key>=DECEMBER
    hero_name,hero_alt=hero(key)
    cards=[]
    for k,label,hint,steps in PLATFORMS:
        url=installers.get(k)
        if not url: continue
        alternate=''
        if k=='macos':
            full=mac_download(version,url)
            if full!=url:
                alternate=f'<p><a href="{e(url)}">Small launcher for macOS Tahoe or later</a></p>'
                hint='Full download · Intel and Apple silicon'
                url=full
        filename=url.rstrip('/').rsplit('/',1)[-1]
        cards.append(f'<li class="platform" id="dl-{k}" data-label="{e(label)}"><span class="badge caps">For this device</span>'
                     f'<h3>{e(label)}</h3><p class="hint">{e(hint)}</p><ul>'+''.join(f'<li>{e(s)}</li>' for s in steps)+'</ul>'
                     f'<a class="btn primary" href="{e(url)}" aria-label="Download for {e(label)}">Download</a><span class="file">{e(filename)}</span>{alternate}</li>')
    downloads=(f'<ul class="platforms">{"".join(cards)}</ul>' if cards else
               '<p class="intro">Downloads will be back shortly. You can play in your browser right now.</p>')
    systems=', '.join(label for k,label,*_ in PLATFORMS if installers.get(k))
    fresh=''
    if key>=FRESH:
        engine=e('.'.join(map(str,FRESH[:2])))
        fresh=('<p class="notice"><strong>Coming from an earlier version?</strong> '
               +(f'With {engine} the game moved to a new Godot engine, so installs from before {engine} need this download once. '
                 if december else f'Version {engine} moves to a new Godot engine, so earlier installs need this download once. ')
               +'Install it over your current copy and your slots are kept. Updates arrive in the game again after that.</p>')
    steam=('<p>Desktop downloads include Steam artwork and setup helpers. Close Steam, then run the helper in the Steam folder '
           'to add the game and its artwork together.</p>')
    if steam_artwork and steam_artwork.get('url'):
        steam+=(f'<p><a href="{e(steam_artwork["url"])}">Download Steam artwork and setup helpers</a> for an existing installation. '
                'Extract the Steam folder into the game folder.</p>')
    tour=''.join(
        f'<article class="feature"><figure class="frame">{picture(shot,alt,"(min-width: 52rem) 40rem, 100vw",1280,800,720)}</figure>'
        f'<div><p class="caps">{e(kicker)}</p><h3>{e(title)}</h3><p>{e(text)}</p></div></article>'
        for shot,kicker,title,text,alt in features(key))
    gallery=''.join(
        f'<figure><a href="shots/{shot}.jpg">{picture(shot,alt,"(min-width: 72rem) 22rem, (min-width: 40rem) 45vw, 100vw",1280,800,720)}</a>'
        f'<figcaption>{e(caption)}</figcaption></figure>'
        for shot,caption,alt in gallery_pictures(key))
    controls=''
    if new:
        rows=''.join(f'<tr><th scope="row">{e(a)}</th><td>{e(d)}</td><td>{e(k)}</td></tr>' for a,d,k in CONTROLS)
        controls=(f'<section class="section" id="controls" aria-labelledby="controls-title"><div class="wrap"><p class="caps">Steam Deck and keyboard</p>'
                  f'<h2 id="controls-title">Default controls</h2><div class="cardset">'
                  f'<div class="panel"><h3>In the city</h3><table><thead><tr><th scope="col">Action</th><th scope="col">Steam Deck</th>'
                  f'<th scope="col">Keyboard</th></tr></thead><tbody>{rows}</tbody></table>'
                  '<p>These are the defaults. Settings → Controls shows your current bindings.</p></div>'
                  '<div class="panel"><h3>On a Sunday ride</h3><table><thead><tr><th scope="col">Action</th><th scope="col">Steam Deck</th>'
                  '<th scope="col">Keyboard</th></tr></thead><tbody>'
                  '<tr><th scope="row">Pedal, steer, brake</th><td>Left stick</td><td>W, A/D, S</td></tr>'
                  '<tr><th scope="row">Hop</th><td>A</td><td>Space</td></tr>'
                  '<tr><th scope="row">Ring the bell or greet a neighbor</th><td>X</td><td>F</td></tr>'
                  '<tr><th scope="row">Turn around</th><td>Y</td><td>R</td></tr>'
                  '<tr><th scope="row">Open the ride book</th><td>Start</td><td>M</td></tr></tbody></table>'
                  '<p>To steer every turn in solo Free Play, switch off Settings → Comfort → Follow trail bends.</p></div>'
                  '</div></div></section>')
    whatsnew=(f'<section class="section" id="new" aria-labelledby="new-title" style="padding-top:0"><div class="wrap">'
              f'<p class="caps" style="color:var(--moss)">Release notes</p><h2 id="new-title">What’s new in {e(version)}</h2>'
              f'<p class="notes">{e(notes)}</p></div></section>') if notes else ''
    lede=('Bike, skate and scoot through Greenville, South Carolina. Ride the Swamp Rabbit Trail with neighbors, '
          'make a cottage your own and watch the seasons change.' if new else
          'Bike, skate and scoot the Swamp Rabbit Trail, Main Street and Falls Park, help out around town, and watch the days and seasons go by.')
    description='A relaxed open-world ride through Greenville, South Carolina.'
    og=SITE_URL+f'shots/{hero_name}.jpg'
    jump=('<a href="#download">Download</a><a href="#play">Play in a browser</a><a href="#tour">Tour</a>'
          +('<a href="#controls">Controls</a>' if controls else '')+('<a href="#new">What’s new</a>' if whatsnew else ''))
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Swamp Rabbit Surfers</title>
<meta name="description" content="{e(description)}">
<meta name="theme-color" content="#3b281e">
<link rel="canonical" href="{SITE_URL}">
<link rel="icon" type="image/png" href="shots/icon.png">
<link rel="preload" href="fonts/fraunces-display.woff2" as="font" type="font/woff2" crossorigin>
<meta property="og:type" content="website">
<meta property="og:site_name" content="Swamp Rabbit Surfers">
<meta property="og:title" content="Swamp Rabbit Surfers">
<meta property="og:description" content="{e(description)}">
<meta property="og:url" content="{SITE_URL}">
<meta property="og:image" content="{og}">
<meta property="og:image:width" content="1920">
<meta property="og:image:height" content="1200">
<meta property="og:image:alt" content="{e(hero_alt)}">
<meta name="twitter:card" content="summary_large_image">
<style>{CSS}</style>
</head>
<body>
<a class="skip" href="#download">Skip to downloads</a>
<header class="hero">
<picture>{picture(hero_name,hero_alt,"100vw",1920,1200,960,eager=True)}</picture>
<div class="wrap">
<div class="cover">
<p class="caps">Greenville, South Carolina</p>
<h1>Swamp Rabbit Surfers</h1>
<p class="lede">{e(lede)}</p>
<div class="actions"><a class="btn primary" id="hero-download" href="#download">Download</a><a class="btn" href="/play/">Play in your browser</a></div>
<p class="meta">Version {e(version)}{(' · '+e(systems)) if systems else ''}</p>
<nav class="jump" aria-label="On this page">{jump}</nav>
</div>
</div>
</header>
<main>
<section class="band" id="download" aria-labelledby="download-title"><div class="wrap">
<h2 id="download-title">Download</h2>
<p class="intro">Pick your device. Saves are kept across updates.</p>
{fresh}
{downloads}
<div class="facts">
<div><h3>Updates</h3><p>macOS, Linux, Steam Deck and Android install a small launcher that downloads the game data on first launch. After that the game works offline. Find updates in Settings → Game updates or the pause menu.</p></div>
<div><h3>Steam</h3>{steam}</div>
</div>
<div class="play" id="play"><div><h3>Play in your browser</h3>
<p>Play the Godot browser edition without installing. A desktop browser with WebGL 2 and S3TC texture support works best. The first download is large and loading may take a minute. Browser saves stay in that browser.{' The browser edition is older, so what is new here is only in the downloads.' if december else ''}</p></div>
<a class="btn primary" href="/play/">Play the browser edition</a></div>
</div></section>
<section class="section" id="tour" aria-labelledby="tour-title"><div class="wrap">
<p class="caps">A tour of Greenville</p>
<h2 id="tour-title">{'Ride together through Greenville' if key>=TOGETHER else 'A new Party Mode, Falls Park and a porch of your own' if key>=PARTY else 'Falls Park, fishing and a porch of your own' if december else 'Sunday Rides and a home of your own' if new else 'A relaxed ride through town'}</h2>
{tour}
<div class="gallery">{gallery}</div>
</div></section>
{controls}
{whatsnew}
</main>
<footer><div class="wrap">
<p class="name">Swamp Rabbit Surfers</p>
<p>Captured in the game. Places use the game’s Greenville data and are stylized for play. Conversations and meeting places are fictional.</p>
<p>Map data © <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>, available under the Open Database License. Made with the <a href="https://godotengine.org/">Godot Engine</a>.</p>
</div></footer>
<script>{SCRIPT}</script>
</body>
</html>
'''

def _copy(src,dest):
    """Copy beside the destination, then rename into place, so a live site never serves half a file."""
    tmp=dest.with_name('.'+dest.name+'.next')
    shutil.copyfile(src,tmp)
    tmp.chmod(0o644)
    tmp.replace(dest)

def desktop_shortcut(version,url,platform):
    if platform=='macos':
        name='Mac'
        url=mac_download(version,url)
        instructions='Unzip the app and move it to <strong>Applications</strong>. This download is ad hoc signed and has no Apple notarization.'
    elif platform=='windows':
        name='Windows'
        instructions='Choose <strong>Extract All</strong>, then open <strong>swamp_rabbit_surfers.exe</strong> in the extracted folder. Keep the other files beside it.'
    else:
        raise ValueError(platform)
    # The address people type on a second computer must follow the same channel as the page.
    # Never leave a stale redirect after a release without a Windows build.
    if not url or not url.startswith(SITE_URL+'update/') or not url.endswith('.zip'):
        return '<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=/"><a href="/">All downloads</a>'
    target=html.escape(url)
    return f'''<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><base href="/">
<title>Swamp Rabbit Surfers for {name}</title>
<meta http-equiv="refresh" content="0;url={target}">
<style>{CSS}</style></head>
<body><main class="wrap" style="max-width:38rem;padding-block:clamp(2rem,10vh,6rem)">
<img src="shots/icon.png" width="72" height="72" alt="">
<p class="caps">{name} · {html.escape(version)}</p>
<h1>Swamp Rabbit Surfers</h1>
<p>If the download hasn’t started, use the button below.</p>
<a class="btn primary" href="{target}" download>Download the {name} ZIP</a>
<p>{instructions}</p>
<p><a href="/">All downloads and installation help</a></p>
</main></body></html>
'''

def write(update_root,site,version=None,notes=None,installers=None,steam_artwork=None):
    update_root,site=Path(update_root),Path(site)
    if version is None:
        channels=[json.loads(json.loads(path.read_text())['payload']) for path in update_root.glob('stable*.json')]
        payload=max(channels,key=lambda item:version_key(item['version']))
        version,notes,installers=payload['version'],payload.get('notes',''),payload.get('installers',{})
        steam_artwork=payload.get('steam_artwork')
    installers=installers or {}
    (site/'shots').mkdir(parents=True,exist_ok=True)
    (site/'fonts').mkdir(parents=True,exist_ok=True)
    _copy(ROOT/'game/icon.png',site/'shots/icon.png')
    for name in shot_files(version):_copy(SHOTS/name,site/'shots'/name)
    if version_key(version) >= FLOWERS:
        for src, relative in greenville.assets():
            (site/relative).parent.mkdir(parents=True, exist_ok=True)
            _copy(src, site/relative)
    for p in sorted(FONTS.iterdir()):
        if p.suffix in ('.woff2','.txt'):_copy(p,site/'fonts'/p.name)
    (site/'index.html.next').write_text(render(version,notes or '',installers,steam_artwork),encoding='utf-8')
    (site/'index.html.next').replace(site/'index.html')
    for short,platform in [('win','windows'),('mac','macos'),('mac15','macos')]:
        folder=site/short
        folder.mkdir(exist_ok=True)
        page=desktop_shortcut(version,installers.get(platform),platform)
        (folder/'index.html.next').write_text(page,encoding='utf-8')
        (folder/'index.html.next').replace(folder/'index.html')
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

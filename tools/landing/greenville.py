"""The home page for the Godot game from 2.71 onward.

Generate ordinary links, details and native audio controls first. The small
script adds the photo viewer, record player and device suggestion in place.
"""
from html import escape
from pathlib import Path

HERE = Path(__file__).resolve().parent
TRACKS = (
    ('five_flowers', 'Five Flowers for You', 'garden', 'A waltz for the trail'),
    ('river_windows', 'Windows on the Reedy', 'rooftop', 'A rainy evening'),
)
# The first photo is the background on initial load. Keep the next views
# out of the page until the visitor actually asks for another one.
VIEWS = (
    ('hero-bridge', 'Liberty Bridge', 'Two friends cycle across Liberty Bridge with baskets full of flowers. The Reedy River falls away to their right.'),
    ('fishing', 'By the river', 'A rider holds a fish beside a yellow bicycle on the riverbank.'),
    ('hero-party', 'Party Mode', 'Two riders at a checkered starting line under strings of pennants.'),
    ('two-riders', 'On the trail', 'Two friends pedal through the fall colors.'),
)
PLAZAS = (
    ('one-city', 'ONE City Plaza', 'Two neighbors sit beside the long fountain opposite blue café chairs under the canopy.'),
    ('poinsett', 'Poinsett Plaza', 'Water streams from the bronze boar’s polished snout into the basin under the trees.'),
    ('camperdown', 'Camperdown Plaza', 'White sails stretch above a cluster of colorful textile spools in the plaza.'),
)


def views(key):
    if key < (2, 73, 0):
        return VIEWS
    # Alternate city stops and rides, with Liberty Bridge first on every release.
    return (VIEWS[0], PLAZAS[0], VIEWS[1], PLAZAS[1], VIEWS[2], PLAZAS[2], VIEWS[3])


FEATURES = (
    ('bouquet', 'Pressed flowers', 'Pick five bunches along the trail. They’ll frame your postcards, even after you give the bouquet to a friend.',
     'A postcard from Unity Park, framed with the five flowers picked on the ride.'),
    ('decorate', 'A place of your own', 'Try a chair by the window. See the walls and floors together. Undo a change or keep the room just as it is.',
     'The cottage with the decorating drawer open and a preview of a rocking chair.'),
    ('hotel-jump', 'Over the rooftops', 'Take the blue ramp to clear the Poinsett Hotel or race underneath it. All three Greenville Cup tracks have a choice like this.',
     'A yellow kart launches toward two little bronze mice and the rooftop sign of the Poinsett Hotel.'),
)
MODES = (
    ('river-trail', 'Free Play', 'Start in Unity Park with every ride unlocked. Follow the river, cast a line or head home to decorate. Stop beside the trail with flowers on your bike and a butterfly might join you.',
     'A cyclist follows the Swamp Rabbit Trail beside the river in Unity Park.'),
    ('ride-together', 'Story Mode', 'Deliver a pizza for Mike and get to know the people along Main Street. With a second controller, a friend can ride up beside you and take the pizza the rest of the way.',
     'Two players on Main Street in split screen, each with a map and a direction to the next stop.'),
    ('party-ducks', 'Party Mode', 'Race giant ducks down the river or chase a beach ball across the sand. Bring friends online with a room code. The three races of the Greenville Cup are for local play.',
     'Racers steer giant yellow ducks between rocks on the river.'),
    ('sunday-cafe', 'Sunday Rides', 'On desktop, take a short ride through miniature Greenville. Ring your bell for the low daisies, hop for the high ones and find a neighbor to give them to.',
     'A rider coasts toward the Swamp Rabbit Café and Grocery in warm light under the trees.'),
)
SUNDAY_KEYS = (
    ('Pedal, steer, brake', 'Left stick', 'W, A/D, S'),
    ('Hop', 'A', 'Space'),
    ('Ring the bell or say hello', 'X', 'F'),
    ('Turn around', 'Y', 'R'),
    ('Open the ride book', 'Start', 'M'),
)

def shots(key):
    return [r[0] for r in views(key) + FEATURES + MODES]


def assets():
    for key, _title, art, _desc in TRACKS:
        yield HERE / 'listen' / f'{key}.mp3', f'listen/{key}.mp3'
        yield HERE.parents[1] / 'game/home/prints' / f'{art}.webp', f'listen/{art}.webp'


def icon(key):
    return f'<svg class="i" aria-hidden="true" width="24" height="24" viewBox="0 0 24 24"><use href="#i-{key}"/></svg>'


def symbols():
    paths = {
        'go': 'M4 12h16m-7-7 7 7-7 7',
        'left': 'M20 12H4m7-7-7 7 7 7',
        'next': 'M9 5l7 7-7 7',
        'back': 'M15 5l-7 7 7 7',
        'close': 'M5 5l14 14M19 5 5 19',
        'down': 'M12 3v12m-5-5 5 5 5-5M4 15v4a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-4',
        'zoom': 'M4 10V4h6m4 0h6v6m0 4v6h-6m-4 0H4v-6',
        'pin': 'M20 10c0 5-8 12-8 12S4 15 4 10a8 8 0 1 1 16 0M15 10a3 3 0 1 1-6 0 3 3 0 1 1 6 0',
        'note': 'M9 17V5l12-2v12M9 8l12-2M9 17a3.6 2.9-25 1 1-7 2 3.6 2.9-25 1 1 7-2M21 15a3.6 2.9-25 1 1-7 2 3.6 2.9-25 1 1 7-2',
        'menu': 'M3 6h18M3 12h18M3 18h18',
        'plus': 'M4 12h16M12 4v16',
        'screen': 'M4 3h16q2 0 2 2v10q0 2-2 2H4q-2 0-2-2V5q0-2 2-2M12 17v4M8 21h8',
        'android': 'M8 2h8q2 0 2 2v16q0 2-2 2H8q-2 0-2-2V4q0-2 2-2M11 18h2',
        'ride': 'M10 16a4.5 4.5 0 1 1-9 0 4.5 4.5 0 1 1 9 0M23 16a4.5 4.5 0 1 1-9 0 4.5 4.5 0 1 1 9 0M5.5 16l4-8h6l-4 8h-6m6 0L8 5H6m12.5 11L14 3h4',
    }
    items = ''.join(f'<symbol id="i-{k}" viewBox="0 0 24 24"><path d="{d}"/></symbol>' for k, d in paths.items())
    return ('<svg xmlns="http://www.w3.org/2000/svg" class="symbols" aria-hidden="true"><defs>' + items +
            '<symbol id="i-play" viewBox="0 0 24 24"><path fill="currentColor" d="M6 4q0-2 2-1l13 8q1.4 1 0 2L8 21q-2 1-2-1Z"/></symbol>'
            '<symbol id="i-pause" viewBox="0 0 24 24"><path stroke-width="4.5" d="M7.5 5v14m9-14v14"/></symbol>'
            '</defs></svg>')


def audio():
    pieces = []
    for ident, title, art, subtitle in TRACKS:
        pieces.append(f"""
        <div class="track" data-art="listen/{art}.webp">
          <button hidden type="button" class="toggle" aria-label="Play {title}">{icon('play')}{icon('pause')}</button>
          <div><h3>{title}</h3><p>{subtitle}</p></div>
          <span class="duration" aria-hidden="true">0:30</span>
          <audio preload="none" src="listen/{ident}.mp3" controls aria-label="{title} preview">
            <a href="listen/{ident}.mp3">Listen to {title}</a>
          </audio>
        </div>""")
    return ''.join(pieces)


def controls(title, keys, note):
    rows = ''.join(f'<tr><th scope="row">{move}</th><td>{pad}</td><td>{key}</td></tr>' for move, pad, key in keys)
    return f"""<details><summary>{title}{icon('plus')}</summary>
    <table><thead><tr><th scope="col">Action</th><th scope="col">Controller</th><th scope="col">Keyboard</th></tr></thead>
    <tbody>{rows}</tbody></table><p>{note}</p></details>"""


def render(version, notes, installers, artwork, site_url, platforms, mac_download, picture, keys, version_key):
    v = escape(version)
    scenes = views(version_key)
    hero, location, alt = scenes[0]
    first = picture(hero, alt, '(min-width: 52rem) 68vw, 100vw', 1920, 1200, 960, True)
    slides = ''.join(f'<span data-file="{name}" data-description="{text}">{label}</span>' for name, label, text in scenes)
    gallery = ''.join(f"""
    <article><a class="print" href="shots/{shot}.jpg" aria-label="Enlarge {title.lower()}">
        {picture(shot, text,'(min-width: 65rem) 25rem, (min-width: 45rem) 33vw, 100vw',1280,800,720)}
        <span class="expand">{icon('zoom')}</span></a>
        <h3>{title}</h3><p>{body}</p></article>""" for shot, title, body, text in FEATURES)
    tour = ''.join(f"""
    <details name="modes"{' open' if i == 0 else ''}>
      <summary>{label}{icon('next')}</summary>
      <p>{body}</p>
      <a class="print" href="shots/{shot}.jpg" aria-label="Enlarge {label} picture">
        {picture(shot, text,'(min-width: 65rem) 42rem, (min-width: 50rem) 52vw, 100vw',1280,800,720)}
        <span class="expand">{icon('zoom')}</span></a>
    </details>""" for i, (shot, label, body, text) in enumerate(MODES))
    # The original 2.74.0 tarball and older releases predate the Desktop Mode installer.
    deck_installer = version_key > (2, 74, 0) or (
        version_key == (2, 74, 0) and '/update/installers/' in (installers.get('linux') or ''))
    downloads = []
    for system, label, size, help_text in platforms:
        link = installers.get(system)
        if not link:
            continue
        extra = ''
        if system == 'linux':
            help_text = (
                'On Deck, switch to Desktop Mode. Extract the whole folder and move it to Home → Games.',
                'Double-click the Install Swamp Rabbit Surfers icon.' if deck_installer else
                'In Steam, add launch.sh as a Non-Steam Game.',
                'Outside Steam, run launch.sh.')
            extra = '<a href="#steam-setup">Steam Deck setup steps</a>'
        if system == 'macos' and mac_download(version, link) != link:
            size = 'Full download · Intel and Apple silicon'
            extra = f'<a class="alternate" href="{escape(link)}">Small launcher for macOS Tahoe or later</a>'
            link = mac_download(version, link)
        instructions = ' '.join(escape(s) for s in help_text)
        downloads.append(f"""
        <li id="dl-{system}" data-label="{escape(label)}">
        <div class="platform"><span class="device">{icon('android' if system=='android' else 'screen')}</span>
          <div><h3>{escape(label)}</h3><p>{escape(size)}</p></div></div>
        <div class="steps">{instructions}{extra}</div>
        <a class="button small" href="{escape(link)}" aria-label="Download for {escape(label)}">{icon('down')}Download</a>
        </li>""")
    systems = ''.join(downloads) or '<li>Downloads are being updated. Please check back soon.</li>'
    if deck_installer:
        deck_steps = (
            '<p>Double-click the <strong>Install Swamp Rabbit Surfers.desktop</strong> icon. '
            'The .desktop ending may be hidden. If you see a rename box, press Escape and double-click the picture above the name. '
            'If KDE asks whether to trust the file, choose Execute or Continue for a download you trust.</p>'
            '<p>Choose <strong>Add to Steam</strong> to install the game shortcut and artwork. '
            'If prompted, save any open games, choose Steam → Exit, wait for Steam to close and select Try Again.</p>')
    else:
        deck_steps = (
            '<p>In Steam, choose Games → Add a Non-Steam Game → Browse. Choose All Files, select '
            '<strong>launch.sh</strong> in the extracted folder and click Add Selected Programs. '
            'You can rename the shortcut from launch.sh to Swamp Rabbit Surfers in Properties.</p>')
    steam = ''
    if artwork and artwork.get('url'):
        steam = f'<p><a href="{escape(artwork["url"])}">Get Steam artwork and setup helpers</a> for an existing copy. Extract the Steam folder into the game folder.</p>'
    notes_html = (f'<details class="notes"><summary>What’s new in {v}{icon("plus")}</summary>'
                  f'<p>{escape(notes)}</p></details>') if notes else ''
    copy = 'A cozy cycling game set in Greenville, South Carolina. Explore the Swamp Rabbit Trail, decorate your cottage and race your friends.'
    city_keys = controls('Riding around town', keys, 'These are the defaults. Open Settings → Controls in the game to see your own bindings.')
    sunday_keys = controls('Sunday Rides', SUNDAY_KEYS, 'Choose Sunday Rides from Play on a desktop computer or a Steam Deck.')
    return (HERE / 'greenville.html').read_text(encoding='utf-8').format(
        css=(HERE / 'greenville.css').read_text(encoding='utf-8'),
        js=(HERE / 'greenville.js').read_text(encoding='utf-8'), symbols=symbols(), v=v, description=copy,
        site_url=site_url, og=f'{site_url}shots/{hero}.jpg', first=first, location=location, slides=slides,
        gallery=gallery, tour=tour, downloads=systems, notes=notes_html, audio=audio(), city_keys=city_keys,
        sunday_keys=sunday_keys, steam=steam, deck_steps=deck_steps,
        **{name: icon(name) for name in ('menu', 'ride', 'down', 'left', 'pin', 'next', 'back', 'go', 'close', 'note', 'plus')})

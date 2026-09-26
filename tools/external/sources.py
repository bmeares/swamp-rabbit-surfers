"""assets-src/external/SOURCES.json: per pack its title, author, URL, licence evidence (licence file + sha256, or the
pack page that states CC0), the download date, and sha256 of every source file a job in tools/external/jobs.json uses
(plus the Kenney zips as downloaded)."""
import json, hashlib, glob, os
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]; E = ROOT / 'assets-src/external'
h = lambda p: hashlib.sha256(Path(p).read_bytes()).hexdigest()
P = {
 'quaternius_ultimate_stylized_nature': ('Ultimate Stylized Nature Pack', 'Quaternius', 'https://quaternius.com/packs/ultimatestylizednature.html (Google Drive folder 1IV3bXHzkNvuNWFHPi4KPx-G4ghuxIuT-)', 'License.txt'),
 'quaternius_ultimate_nature': ('Ultimate Nature Pack', 'Quaternius', 'https://quaternius.com/packs/ultimatenature.html (Drive 1-Kl0L_Jg8awbh0S5T-z3zxh4mVlnxTpa)', 'License.txt'),
 'quaternius_ultimate_animated_animals': ('Ultimate Animated Animals', 'Quaternius', 'https://quaternius.com/packs/ultimateanimatedanimals.html (Drive 1uJ3N5HfB7jKTseJUNQr3N4YaN0UuEtHk)', 'License.txt'),
 'quaternius_cars': ('Cars', 'Quaternius', 'https://quaternius.com/packs/cars.html (Drive 1fKlbDry77iY8KlEoxzUxIAZQL_XhzWlA)', 'License.txt'),
 'quaternius_public_transport': ('Public Transport', 'Quaternius', 'https://quaternius.com/packs/publictransport.html (Drive 1GUIE138uPVNraiQEf33dIx9wENhttZ15)', '../quaternius_page_publictransport.html'),
 'quaternius_modular_streets': ('Modular Streets (Street Pack)', 'Quaternius', 'https://quaternius.com/packs/modularstreets.html (Drive 1-YvMpLDYBIy-0Ms7ZlFmUpChTbHku8IJ)', 'License.txt'),
 'polypizza_quaternius': ('Quaternius models via Poly Pizza (Dog, Raccoon, Bunny, Bird)', 'Quaternius', 'https://poly.pizza/m/2kUk0QqpCg https://poly.pizza/m/xMmx6VQP3r https://poly.pizza/m/irZjWFARyl https://poly.pizza/m/gYYC0gYMnw', 'Dog_page.html'),
 'kenney_nature-kit': ('Nature Kit', 'Kenney', 'https://kenney.nl/assets/nature-kit', 'License.txt'),
 'kenney_car-kit': ('Car Kit', 'Kenney', 'https://kenney.nl/assets/car-kit', 'License.txt'),
 'kenney_city-kit-roads': ('City Kit (Roads)', 'Kenney', 'https://kenney.nl/assets/city-kit-roads', 'License.txt'),
 'kenney_city-kit-suburban_20': ('City Kit (Suburban) 2.0', 'Kenney', 'https://kenney.nl/assets/city-kit-suburban', 'License.txt'),
 'kaykit_city_builder_bits': ('KayKit City Builder Bits 1.0', 'Kay Lousberg (KayKit)', 'https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0', 'LICENSE.txt'),
}
jobs = json.loads((ROOT / 'tools/external/jobs.json').read_text())
out = {}
for k, (title, author, url, lic) in P.items():
    d = E / k; lp = (d / lic).resolve()
    files = sorted({j['src'] for j in jobs if j['pack'] == k})
    ent = {'title': title, 'author': author, 'url': url, 'licence': 'CC0 1.0 Universal (https://creativecommons.org/publicdomain/zero/1.0/)',
           'licence_evidence': str(lp.relative_to(ROOT)), 'licence_evidence_sha256': h(lp), 'downloaded': '2026-09-26',
           'files': {f: h(ROOT / f) for f in files}}
    for z in glob.glob(str(d / '*.zip')):
        ent['archive'] = {os.path.basename(z): h(z)}
    out[k] = ent
(E / 'SOURCES.json').write_text(json.dumps(out, indent=1) + '\n'); print(len(out), 'packs')

#!/usr/bin/env python3
"""Sign a Linux content pack for one Deck only (nothing public): try_private.py PACK VERSION NOTES
Writes active.json and sha beside the pack. The version must be higher than every one that Deck has had."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import publish_updates as pu
pack, version, notes = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
p = pu.read_payload(Path('/mnt/data_pool/greenville/update/stable-abi7.json'))
assert pu.re.fullmatch(r'\d+\.\d+\.\d+', version) and tuple(map(int, version.split('.'))) > tuple(map(int, p['version'].split('.')))
linux = p['platforms']['linux']
linux.update(bytes=pack.stat().st_size, sha256=pu.digest(pack), url=linux['url'].replace(p['version'], version))
p.update(platforms={'linux': linux}, version=version, notes=notes[:240]); p.pop('message', None)
envelope = pu.sign(p, Path.home() / '.config/swamp-rabbit-surfers/update-signing.pem'); pu.verify(envelope)
(pack.parent / 'active.json').write_text(envelope); (pack.parent / 'sha').write_text(linux['sha256'])
print(version, linux['sha256'], linux['bytes'])

#!/bin/sh
# CC0 field recordings for the water and wind beds and the people layer (murmur, laughter, talk, dog barks): download the freesound.org HQ previews (CC0 1.0, no login
# needed) into assets-src/audio/field/ (gitignored binaries), verify SHA256SUMS.txt, then build the beds with
# tools/audio/import_field.py (which writes the OGG, its manifest.json entry and the docs/ATTRIBUTION.md row).
# A bed Bennett has replaced with his own recording is left alone unless FORCE=1.
cd "$(dirname "$0")/../.." || exit 1
D=assets-src/audio/field
mkdir -p "$D"
get() { [ -s "$D/fs$1.mp3" ] || curl -sSfL --retry 3 -o "$D/fs$1.mp3" "https://cdn.freesound.org/previews/$(echo "$1" | cut -c1-3)/$1_$2-hq.mp3" || { echo "download failed: $1"; exit 1; }; }
get 321886 252156    # "Waterfall", nsmusic (Ostrova, Estonia; Zoom H1)
get 458711 2841496   # "Waterfall", Fabrizio84
get 165108 1402427   # "waterfall", LXX.70 (Fairmount Park, Philadelphia)
get 446019 7241289   # "Gentle Stream Natural Stream Sound", BurghRecords (Scottish Borders)
get 523389 2010973   # "Forest, close up of trees rustling in the wind", Anya_Media
get 403051 338690    # "wind_forest_08_strong_l_01", teadrinker (Rosendal, Nerikes Kil, Sweden)
get 482990 8972317   # "People talking at cafe ambience", priesjensen (outdoor cafe, Copenhagen; Zoom H6 X/Y)
get 160494 341440    # "small crowd outdoors", Bansemer
get 76693 43834      # "crowd_laugh", moxobna
get 324894 2104797   # "Crowd laugh", deleted_user_2104797
get 242244 1492908   # "ShortStockLaughter2", ehohnke
get 635877 12197619  # "Small dog barking", Wax_vibe (distant; Zoom H1n)
get 54545 21830      # "distant_dog", Heigh-hoo (Olympus LS-10)
(cd "$D" && sha256sum --quiet -c SHA256SUMS.txt) || { echo "checksum mismatch"; exit 1; }
own() { python3 -c "import json,sys; m=json.load(open('game/assets/v2/audio/manifest.json')); sys.exit(0 if m.get('$1',{}).get('author','').startswith('Bennett') else 1)" 2>/dev/null; }
imp() {
	bed=$1; shift
	if [ -z "$FORCE" ] && own "$bed"; then echo "keep $bed (Bennett's recording)"; return; fi
	python3 tools/audio/import_field.py "$@" --as "$bed" --license "CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/)" || exit 1
}
FS=https://freesound.org/people
imp river_falls_near $D/fs321886.mp3 $D/fs458711.mp3 $D/fs165108.mp3 --start 0,131,2 --lowpass 9000 \
	--author "nsmusic; Fabrizio84; LXX.70 (freesound.org)" --url "$FS/nsmusic/sounds/321886/ $FS/Fabrizio84/sounds/458711/ $FS/LXX.70/sounds/165108/"
imp river_falls_far $D/fs458711.mp3 $D/fs165108.mp3 --start 250,2 --lowpass 1100 --highpass 30 \
	--author "Fabrizio84; LXX.70 (freesound.org)" --url "$FS/Fabrizio84/sounds/458711/ $FS/LXX.70/sounds/165108/"
imp river_reach $D/fs446019.mp3 --secs 55 --lowpass 10000 --highpass 60 \
	--author "BurghRecords (freesound.org)" --url "$FS/BurghRecords/sounds/446019/"
imp wind_light $D/fs523389.mp3 $D/fs403051.mp3 --start 71,16 --lowpass 9000 --highpass 120 \
	--author "Anya_Media; teadrinker (freesound.org)" --url "$FS/Anya_Media/sounds/523389/ $FS/teadrinker/sounds/403051/"
# the people layer (audio.gd "trail life"): muted murmur loop and one-shots, all low-passed so talk is never intelligible
imp people_murmur $D/fs482990.mp3 $D/fs160494.mp3 --secs 28 --lowpass 1600 --highpass 120 \
	--author "priesjensen; Bansemer (freesound.org)" --url "$FS/priesjensen/sounds/482990/ $FS/Bansemer/sounds/160494/"
imp laugh $D/fs76693.mp3 $D/fs324894.mp3 $D/fs242244.mp3 --oneshots 6 --len 3 --minlen 0.9 --smooth 0.3 --lowpass 5000 --highpass 150 --trim 0.2 \
	--author "moxobna; deleted_user_2104797; ehohnke (freesound.org)" --url "$FS/moxobna/sounds/76693/ https://freesound.org/s/324894/ $FS/ehohnke/sounds/242244/"
imp chatter $D/fs482990.mp3 --oneshots 6 --len 3 --windows --lowpass 1800 --highpass 150 \
	--author "priesjensen (freesound.org)" --url "$FS/priesjensen/sounds/482990/"
imp dog_bark $D/fs635877.mp3 $D/fs54545.mp3 --oneshots 4 --len 1.5 --lowpass 3500 --highpass 200 --trim 0.2 \
	--author "Wax_vibe; Heigh-hoo (freesound.org)" --url "$FS/Wax_vibe/sounds/635877/ $FS/Heigh-hoo/sounds/54545/"

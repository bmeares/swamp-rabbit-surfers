#!/bin/sh
# Download the CC0 sample sets the music renderer plays (tools/audio/music_synth.py) into
# assets-src/audio/samples/ (gitignored binaries), verify them against SHA256SUMS.txt and unpack.
# Sources and licenses: assets-src/audio/samples/SOURCES.md. Needs curl, 7z, sha256sum.
cd "$(dirname "$0")/../../assets-src/audio/samples" || exit 1
VCSL=https://raw.githubusercontent.com/sgossner/VCSL/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e
mkdir -p _dl guitar piano ukulele vcsl/glockenspiel vcsl/organ vcsl/vibes_bowed vcsl/cajon vcsl/shaker
get() { [ -s "$2" ] || curl -sSfL -o "$2" "$1" || { echo "download failed: $1"; exit 1; }; }
get https://freepats.zenvoid.org/Guitar/SpanishClassicalGuitar/SpanishClassicalGuitar-SFZ+FLAC-20190618.7z _dl/SpanishClassicalGuitar-SFZ+FLAC-20190618.7z
get https://freepats.zenvoid.org/Piano/UprightPianoKW/UprightPianoKW-SFZ+FLAC-20220221.7z _dl/UprightPianoKW-SFZ+FLAC-20220221.7z
get https://github.com/freepats/ukulele1/releases/download/2026-08-11/Ukulele-SFZ+FLAC-20260811.7z _dl/Ukulele-SFZ+FLAC-20260811.7z
get "$VCSL/LICENSE" vcsl/LICENSE
get "$VCSL/README.md" vcsl/README.md
# VCSL: one file per line of SHA256SUMS.txt under vcsl/<folder>/, fetched from its VCSL path
while read -r sum f; do
	case "$f" in vcsl/*) ;; *) continue ;; esac
	n=$(basename "$f")
	case "$f" in
		vcsl/glockenspiel/*) src="Idiophones/Struck%20Idiophones/Glockenspiel/$n" ;;
		vcsl/organ/*) src="Aerophones/Edge-blown%20Aerophones/Pipe%20Organ/Quiet/$n" ;;
		vcsl/vibes_bowed/*) src="Idiophones/Struck%20Idiophones/Vibraphone/Bowed/$n" ;;
		vcsl/cajon/*) src="Idiophones/Struck%20Idiophones/Cajon/$n" ;;
		vcsl/shaker/*) src="Idiophones/Struck%20Idiophones/Shaker,%20Small/$n" ;;
	esac
	get "$VCSL/$(echo "$src" | sed 's/#/%23/g')" "$f"
done < SHA256SUMS.txt
sed 's#  \([^v]\)#  _dl/\1#' SHA256SUMS.txt | sha256sum --quiet -c - || { echo "checksum mismatch"; exit 1; }
[ -d guitar/SpanishClassicalGuitar-SFZ+FLAC-20190618 ] || 7z x -y -oguitar _dl/SpanishClassicalGuitar-SFZ+FLAC-20190618.7z >/dev/null
[ -d piano/UprightPianoKW-SFZ+FLAC-20220221 ] || 7z x -y -opiano _dl/UprightPianoKW-SFZ+FLAC-20220221.7z >/dev/null
[ -d "ukulele/Ukulele SFZ+FLAC-20260811" ] || 7z x -y -oukulele _dl/Ukulele-SFZ+FLAC-20260811.7z >/dev/null
echo "samples ok: $(find guitar piano ukulele vcsl -name '*.flac' -o -name '*.wav' | wc -l) files"

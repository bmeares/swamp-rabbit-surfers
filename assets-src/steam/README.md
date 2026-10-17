# Steam library artwork

Desktop downloads use `ingame/`, built from the original b40 Mac Ultra captures of
Falls Park and Liberty Bridge. The wide capture is the same source visible in the
test Deck's `steam_art_desktop2.png`; see `docs/CHECKPOINT-b40-deck.md`, section 5.
The finished b40 compositions were no longer present in the checkout, so the
October 17 packaging correction recomposes the saved captures with native
Fraunces title text. The icon is a crop of the gameplay render. No AI artwork is
used in the new Steam folder, including the logo and icon.

Run `python3 assets-src/steam/build_ingame.py` with Pillow installed to rebuild.
`ingame/manifest.json` records original capture paths, capture checksums and final
image checksums. The packager checks those final checksums before staging artwork
and fails if an image is missing or changed. It never falls back to the old
`swamp_rabbit_surfers_*.png` AI artwork alongside this directory.

PNG assets follow the repository's source-only policy and are not committed.
Canonical capture copies live in `ingame/raw/`; the original scratch captures
remain at the paths recorded in the manifest. A complete backup of this artwork
and the capture copies is retained in `/mnt/data_pool/srs-archive/steam-ingame/`.

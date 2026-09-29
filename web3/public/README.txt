Swamp Rabbit Surfers - web build b4 (Three.js)
=================================================

A static site: no server code, no special headers (no COOP/COEP, no SharedArrayBuffer), no build step on the host.
Copy this folder anywhere that can serve files over HTTP(S) and open index.html. Works from a sub-path (all URLs are relative).
Requires a browser with WebGL2 (Chrome / Edge / Firefox / Safari 16.4+), desktop or phone.

Serve locally
  cd build/b4-web-three
  python3 -m http.server 8080          # then open http://localhost:8080/
Any static host works: GitHub Pages, Cloudflare Pages, Netlify, S3 + CDN, nginx, Apache.
Enable gzip / brotli for .js, .css, .json, .tile, .bin if the host does not do it already (the download drops to about a third).
(file:// does not work: the game fetches its data files with fetch().)

Size: 7.9 MB on disk in 222 files (about 5.7 MB over the wire with gzip; the .tile files are already gzip data).

URL switches (all optional, combine with &)
  ?notitle            skip the title screen and start playing (tests / demos; vehicles stay unlocked)
  ?title=1            force the title screen
  ?at=x,z,deg         start at a game-frame position and heading (metres, degrees), e.g. ?at=111,-360,180 (Main St)
  ?mode=walk|bike|ebike|skates|trishaw|jetpack   start in a travel mode
  ?hour=12            freeze the clock at an hour (0-24); without it a day lasts 20 minutes
  ?season=spring|summer|fall|winter   ?weather=clear|rain|storm|fog|snow   ?day=N
  ?free=1             free play (every ride unlocked, unlimited sprint and fuel)   ?unlock=1  keep every ride open in story mode
  ?gate=1             enforce story-mode ride unlocks even with ?notitle
  ?touch=1            force the phone controls on a desktop browser
  ?pr=0.75            render pixel ratio   ?shadows=0  ?aa=0   override the Low / High quality setting
  ?radius=520         tile streaming radius in metres
  ?event=<id>         force a festival (e.g. fall_for_greenville)   ?ride=<id>  force a group ride
  ?nocrowd ?nocars ?noevents ?nostory ?noareas ?nointeract ?notraffic   switch a layer off
  ?bench=1[&secs=120] run the scripted route benchmark, result in window.__benchResult (story / events off for a clean number; ?bench=1&story=1 keeps story on)
  ?shot               keep the drawing buffer (screenshots)
Keyboard on desktop: WASD / arrows move, mouse or Q/E look, Space jump, Shift sprint, Tab next ride (hold for the picker), F use / talk, M map, J journal, P photo mode,
B bell, H hammock, N time of day, Esc pause. Phones get an on-screen stick and buttons automatically.

The character wardrobe is in the pause menu (Game tab); the look is saved in localStorage with the rest of the save.
Known limits of this build are listed in docs/OVERNIGHT-2026-09-29.md (Release b4 - web3).

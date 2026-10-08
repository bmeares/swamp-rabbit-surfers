# b40 STORYTEXT checkpoint

Owner: STORYTEXT. Nothing committed.

## 1. "Community Opening" is now Fall for Greenville

I rewrote every player-facing line by hand. Each line uses its own wording; there was no blind sed. Internal ids are unchanged, so old saves still load.

- **Files:** game/data/content/{npcs,dialogue,quests,cutscenes,friends}.json, plus their byte-identical data/ twins (data/npc/{npcs,dialogue,friends}.json and data/activities/{quests,cutscenes}.json).
- **Opening letter and Cameron's lines:** "The city is getting ready for Fall for Greenville". Cameron says "getting downtown ready for Fall for Greenville: a hundred moving parts". In the opening scene he also calls it "Fall for Greenville, our big food festival on Main Street", which establishes the festival as a food festival.
- **Steve (music):** "Fall for Greenville has music stages all down Main Street, and a song about Greenville sounds best with...". This matches the real festival's music stages. The cutscene title is now "A song for the festival".
- **Tina (childcare):** "If families are going to enjoy Fall for Greenville, and every other weekend, they need childcare close to home and work."
- **Tina's Knox hand-off:** "one last plan before Fall for Greenville". The old "Before the opening, Mary..." is now "First, though, Mary...", which drops the timing claim (see mismatch 2).
- **Mary's post-parade line:** "...so more of them can come downtown for Fall for Greenville".
- **Gigs and world missions:** logistics, Greenlink visitors, rush parcels, the festival map, the garden stop, the audio postcard, bike repair, the print exchange, the Unity Park cleanup, the Springer St tunnel, the invitations ("Festival invitation handoff checked."), the group ride ("Our Fall for Greenville group ride") and the batting clinic. The clinic line now reads: "Fall for Greenville weekend brings lots of first-timers downtown, so there's a beginner batting clinic at Fluor Field". Fluor Field is outside the festival footprint, so the clinic is no longer part of the festival.
- **Source notes:** "Fall for Greenville is a real festival; Cleanville and the volunteer prep for it are fictional game content, not official city or festival programs." The tunnel and batting notes say the same thing.
- **Lena (jetpack/planes):** "once Fall for Greenville wraps up".
- **Mike (dialogue and quest intro):** "The neighbors are getting ready for Fall for Greenville."
- **Small "opening" fixes:** "carry the play kits downtown", "Shannon's bringing her visitors back for Fall for Greenville", "The festival now has a clean welcome route", "The tunnel is ready for the festival", and "Everybody knows where to find the festival".
- **Keepsakes (friends.json):**
  - Knox's special is now "Conference District ribbon", described as "A piece of the ribbon Knox cut at the Falls Park Conference District, framed." The finale's ribbon-cutting is the district, not the festival.
  - Cameron's keepsake is now "Fall for Greenville clipboard", and his banner is now "A Fall for Greenville street banner".
- **content.gd:** one string changed. The retired-NPC gift desc is now "A keepsake from your Fall for Greenville volunteering."
- **Generators:** I updated tools/content/patch_b33_missions.py and patch_b35_story.py so a re-run won't bring the old name back. Their Knox strings now say "the riverfront" and "our story", matching the shipped district finale.
  - assets-src/district/patch_knox_b36.py still has OLD-match strings with the old name. It is a historical one-shot generator, so I left it alone.
- **Guard:** tools/check_content.py now fails if "Community Opening" appears in any game/data/content/*.json or in content.gd.
- **Unchanged on purpose:** Knox's "The opening should sound like all of them" (his opening night) and Tina's "opening supplies" (the play yard). Neither refers to the festival.

### Mismatches with EVENTS / the finale (reported, not redesigned)
1. **The story climax is not the festival.** Knox's final chapter and finale are the Falls Park Conference District ribbon-cutting ("Greenville, the Falls Park Conference District is open!") plus the history tour. Nothing in the finale says Fall for Greenville is happening, and it does not set the events.gd festival closure. Nothing contradicts the festival either, but the setup builds toward a festival the story never shows. A possible later addition (not done): a closing line in post:q_knox_district such as "and Fall for Greenville starts this weekend", or holding the FfG closure during the finale.
2. **Mary's parade is the December Christmas parade** (Santa, evening, the real Poinsettia route), but it sits in a chain that builds toward an October festival. I removed every line that put the parade "before" the festival. The season mismatch is still there in spirit.
3. **Old saves keep old gift names.** A gift already stored in a save's home.gifts keeps the old "Community Opening ..." name until it is regenerated. New saves are fine.

## 2. Mission-complete readability ("I couldn't read it")

The cause was the victory card (game/ui/mission_complete.gd). It showed for only 2.8 s and could be skipped after 0.4 s, so jump or Use still being mashed at the end of a mission flicked it away. The thank-you line was 20 px at 92 % alpha.

- **Hold time:**
  - `hold_for(text)` gives 4 s + 0.2 s per word of everything on the card (title, chips, thanks, next), clamped to 5-14 s. That is about 300 words a minute and well above the brief's 4 s + 60 ms floor. Typical cards hold 9-12 s.
  - Confirm (A / Enter / Space / Use / click / tap) still dismisses the card, but only after `SKIP_AFTER` = 1.0 s.
  - The "Continue" prompt (device glyph: pad A, Enter key cap, or a finger) is dimmed until a press would take, then brightens.
- **Size:** title 40→42, thank-you line 20→24 at full opacity, Next line 20→22 in gold, prompt 18→20, card width 620→700. On a Deck these scale further with the Large UI size (1.2x), and on phones with scale.mobile 1.15.
- **Contrast:** the card was already near-opaque INK (0.97). The full-screen dim behind it used to fade to a quarter with the rays; it now holds at 0.55 for the whole read.
- **Fits on screen:** `_fit()` gives back the above-centre lift (up to 190 px) when the card is tall (photo cards, long thanks, Larger UI), so the top never leaves a 1280x800 screen.
- **Never covered:** `_covered()` checks for a lifestyle panel or chapter scene (layer 22) or a cutscene (layer 30) above the card (layer 9). While one is up, the card hides and its timer waits. Its input swallow is also off then, so it doesn't eat confirms meant for that panel.
  - The chapter scene (story_director.gd) also waits while the victory card is up.
  - The post-chapter cutscene, the finale and the reward panel already follow the card through its finished callback.
- **Chapter scene (story_director.gd):** this is the "<title> · Chapter complete" plus outro caption. It used a fixed 6 s; it now holds for max(6, hold_for(title + outro) + 1) s and keeps its "Continue ›" button. Its fonts went from 20/18 to 24/22 (dp-scaled on touch). Its mattes were already near-opaque.
- **Other end-of-mission paths I checked:**
  - Cutscene lines (post:, pre:) wait for confirm.
  - The finale tour subtitles hold for at least 9 s and at least 2 s + characters/22.
  - The credits hold for 6.5 s + characters/30 or until confirm.
  - The concert ("Encore!") and parade ("Parade star!") result panels and the final "The story is complete!" panel all stay until a button is pressed.
  - The concert and parade steps are not the last step (the mission ends when you talk to Steve or Mary), so the victory card comes later, over the conversation.
  - None of these needed a change.
- **Check:** smoke `story` has a new assertion: every quest's victory text holds for at least 4 s + 60 ms a word, a live card's `hold` matches its on-screen text, and SKIP_AFTER is at least 0.8 s. It passes.

## Verification
- `python3 tools/check_content.py`: ALL OK (including the new no-"Community Opening" guard and the SAME_BYTES twins).
- A headless load of main.tscn after each script save: no parse or script errors.
- `tools/smoke/run_smoke.sh --only=content,story,title_ui,ux`: SUITE PASS (content 14, title_ui 33, boot 2, ux 14, story 15 checks). Log: build/smoke/20261007-204130.
- `check_b35_story`: PASS. `check_b37_story`: 12/0.
- `check_b33_missions`: 61 assertions, 3 failures, none related to this work. The failures are stale pre-b39-cast assertions: after the pizza run, Mike's tag and talk prompt now offer his Rabbit Bucks gig instead of "mission complete", and his dialogue opens the gig. The victory card assertions in that check pass ("victory card is up", "confirm dismisses the card", "all 44 missions end with the victory card").
- I took no Mac stills (they were optional).

## Files
game/data/content/{npcs,dialogue,quests,cutscenes,friends}.json, data/npc/{npcs,dialogue,friends}.json, data/activities/{quests,cutscenes}.json, game/content/content.gd (1 string), game/ui/mission_complete.gd, game/content/story_director.gd, tools/content/{patch_b33_missions,patch_b35_story}.py, tools/check_content.py, tools/smoke/mod_story.gd.

**Rebake:** none needed. The launch caches don't hold these strings. If HERO's bake packs content JSON, the regular end-of-round rebake picks them up.

**Invented mechanics:** none. The festival prep stays as fictional volunteer work, flagged in the source notes. The reading-time hold and the cover-wait are UI timing only.

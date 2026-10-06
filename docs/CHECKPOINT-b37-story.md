# b37 STORY checkpoint

## Changes
1. **Jetpack after Knox.** `game/data/lifestyle.json`: new unlock rule `story_complete` (metric quest, `q_knox_district`, note "Available after the final chapter") and the jetpack store row now `requires` it. `content/progression.gd` `lock_reason` returns a rule's `note` when it has one (store, collection screen and the server-side purchase all use it). Owned jetpacks are never locked (old saves keep it). `q_jetpack_licence` was already a gig (every non-chapter quest waits for the final chapter via `content.gig_locked`), and the plane licence follows it, so quest, store and hints agree.
2. **No accept / complete dialogue.** `content.gd` `open_talk`: a mission with a pre scene plays the scene and then starts the quest directly; a final `talk_to` step with a post scene fires the completion directly (victory card, then scene); with no scene a one-line greeting (`_greet`) offers "Accept: <title>" or "Finish: <title>" plus "Not now". NPCs with nothing to accept or finish open the full tree (small talk, gifts, Catch up). Friendship (daily chat, mission points), ears and rewards still run (they live in `advance`/`friends`, not the tree).
3. **Camera framing.** New `game/content/framing.gd`: `check()` (min distance, ray camera to head, camera not inside or under geometry, head inside the frame with a margin) and `best()` (tries the old preferred spot, then rings of other angles, distances and heights). Used by `cutscenes._shot` (all pre/post/district scenes) and `ui/conversation.gd change_shot` (NPC chats). `cutscenes.framing_log` records every line's result.
4. **Conference start.** The groundbreaking's "ambience" in quests.json (both copies) is now `calm_morning.ogg`, no longer Steve's greeting song. `world_missions.gd` plays it through AUDIO's `Audio.music.play(id, {priority=50})` and stops with `stop_story`; it falls back to the district's own ambience player if the API is absent. Mary, Shannon and Knox are now framed at 2.5-4 m with the head in frame (stills below).
5. **Finale music.** `cutscenes.json` finale `music` is `res://assets/v3/audio/music/finale_rise.ogg`; `cutscenes.gd` plays it via `Audio.music.play("finale_rise", {priority=70, fade=4})`, stops via `Audio.music.stop`, and falls back to its own swell player if the API is missing. greenville.mp3 only remains as Steve's concert backing (lifestyle.gd, UI owns).

## Verification (Linux headless)
- tools/check_b35_story.gd: 84 passed, 0 failed
- tools/check_b33_missions.gd: 91 passed, 0 failed (one assertion updated: finishing Mike's mission now opens no dialogue, the tree is checked on the next visit)
- tools/check_b27_story_guidance.gd: exit 0
- game/district/tests/check_b36_district.gd: 129 passed, 0 failed
- NEW tools/check_b37_story.gd: 12 passed (jetpack lock/unlock/grandfathered, accept greeting, finish greeting, friendship, ordinary chat kept)
- NEW tools/check_b37_framing.gd: every world line of every pre/post/district scene passes the framing check (0 failing), and no finale tour camera (start or end of each shot) is under a bridge or roof. `--render --only=<ids,finale> --out=` takes Mac stills.

## Stills (Mac, build/b37-story/)
- post_q_tima_daycare_01_tima_belge.png (the ear line: Tina by the river, no underpass)
- district_groundbreaking_04_mary_mcgowan.png, district_plan_review_01_shannon_lavrine.png (heads in frame, no sign in the lens)
- finale_first_shot.png (the Falls; HUD visible only because the still script does not hide it)

## Needs a rebake
None.

## Open
- Music ids `calm_morning` and `finale_rise` are AUDIO's; until their files exist the fallbacks play nothing (the conference start is silent, the finale swell has no track).
- Tree canopy has no collider, so a camera under leaves (Mary's shot) is allowed.
- Dialogue-only side effects (set_flag / give_bucks inside accept nodes) no longer run for accepted gigs; none of the shipped accept nodes depended on them for gameplay.
- The check_b36_district run happened while DISTRICT was mid-edit (it passed).

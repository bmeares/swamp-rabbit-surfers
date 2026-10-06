# b27 activity and conversation redesign

This change removes all ten remaining authored question/answer service steps.
The same saved quest IDs and step counts now lead to movement, deliveries,
photography, printing, and spatial design activities. New tasks use the b24
instruction, progress, Help, save-and-close, and touch/controller UI systems.
The release is 2.8.0 / Android 20; this work does not change world geometry or
the native boundary.

## What the player does

| Project | New playable work |
| --- | --- |
| Shannon’s welcome tour | Walk three real Falls Park / West End stops, pause to regroup, arrange the bridge meeting terrace, and save a Main Street postcard. |
| Tina’s daycare | Arrange a play-space model with a clear pickup route and supervised play corner, then carry play kits to the downtown team. |
| Devon’s Unity Park welcome | Finish the existing cart and route work by arranging the map, shade, seating, and play table on a welcome-stop model. |
| Ellis’s Furman postcard | Finish the existing audio and walking activities by printing a bell-tower sleeve with the stencil puzzle. |
| Knox’s finale | Bring twelve finished neighborhood projects together: design the commons, deliver materials, test the opening route, and print its banner. |
| Nell’s new field assignment | Photograph an actual bird and rabbit at marked Cleveland Park stops, save a Unity Park view, then arrange the field-album exhibition and return to Nell. |

`mission_layout.gd` implements a spatial puzzle with several valid solutions.
Choose a named piece and a tile, move or swap pieces, preserve a visible IN–OUT
walking path, and satisfy the project’s adjacency and separation requirements.
The goal list and progress bar update after every placement; submission remains
disabled until every goal is met. The selected piece, existing placements, and
walking path have distinct labels/colors. Placement undo survives serialized
save/reload, and a completed or stale panel cannot advance a following step.

Five story layouts and two distinct bonus layouts use this system. A solver
verifies at least two legal arrangements for each. None asks the player to pick
a factual answer, and failed arrangements do not charge currency or reset work.

The Field Club pass opens a new quiet-observation-clearing layout at Nell’s
Cleveland Park notebook. The Commons pass opens a separate night-market layout
at the riverfront opening point. The World Missions district page describes
each destination and calls the host’s authorized travel API before opening the
workshop there. These are newly accessible activities at actual authored map
locations; they do not close previously open public streets. Both workshops are
also available in Free Play and never repeat story payouts.

## Conversations and progression

The twelve principal project contacts now have optional personal, neighborhood,
task, and follow-up branches. Choosing a slower afternoon or an experimental
approach is remembered in `dialogue_memory` and acknowledged on later visits.
These choices have no correct answer and grant no repeatable money or friendship.
Conversation memory is additive to the existing one-time project friendship.

Nell’s opening project choice changes directly to the wildlife assignment after
the pollinator project; while that assignment is active it becomes a Help choice.
Conditional choice variants preserve a maximum of three visible responses.
The older catch-up branch also keeps its field-assignment offer.

`content.quest_completed()` accepts either `done` or `story_completed`, including
old saves with an empty `story_completed` array. A shared prerequisite predicate
handles scalar `requires` and a frozen `requires_all` list. New Knox starts require
the other five original stories, all six original World Missions, and Nell’s
field assignment. Quest starts, map marks, mission text, log, board availability,
and Knox’s appearance use this predicate. An already active or completed Knox
save remains eligible without resetting its saved step.

Automatic story guidance excludes completed replayable quests, so finishing
Mike still points to Steve and later chapters. Mike’s conversation can offer
another delivery shift. The same automatic-guidance rule is used for mission
text, map marks, and Help; finishing every project produces the completion
message instead of another required-looking Mike marker.

Steve additionally awards the West End riding helmet and Mary the Falls Mist
helmet. Additive `reward_unlocks` are repaired from completion history without
repeating Rabbit Bucks; old completed Knox saves also receive Commons access.
The World Missions board and store opening both perform this entitlement repair.
Existing vehicle IDs and rewards remain intact.

## Wildlife capture contract

The new six-step quest is `q_world_reedy_field_notes`. Its two wildlife objectives
have `species_any`, `observation_species`, `place`, and `radius` metadata. The
currently guided wildlife task exposes its exact quest and step through
`world_missions.photo_target()`. `photo_subjects()` provides one nearby authored
bird or rabbit using the existing animated GLB assets. These are explicitly game
observation sessions, available at any hour; changing steps or tracking another
mission releases the encounter visual. Ambient wildlife can also satisfy the
matching capture requirement.

Root’s camera implementation records framed, unobstructed subjects and the
original `photo_target` on an actual saved postcard, then calls
`content.photo_captured(meta)`. The content handler requires the current exact
quest/step, the assigned area, and a matching subject. Ordinary `event("photo")`
ignores wildlife steps. A missing animal, wrong species, distant capture, or
replayed capture cannot advance the task. Generic landmark photos retain their
existing proximity-based capture rules.

The host-created story-content architecture is unchanged. Joining co-op clients
have no local story director; district destination lookup safely falls back to
the native JSON, and unsupported local workshop opening reports the host-session
requirement rather than dereferencing missing content.

## Sources and fictional framing

The activity models, wildlife session, dialogue, and field club are fictional
game scenarios. Geographic anchors and existing place notes retain the sources
documented in [the b23 research record](WORLD-MISSIONS-b23.md), including the
[City’s Cleveland Park pollinator garden information](https://connections.greenvillesc.gov/2475/Pollinator-Gardens)
and existing Unity Park / Furman material. The field quest reuses the relevant
official garden source; it does not present the staged encounter as a promise
about where a real animal can be found. No new building geometry or public-space
restrictions are implied by the tabletop models.

## Reproduction and evidence

All native probes use isolated user data under `build/b27-worldqa/`.

```sh
python tools/check_content.py
python tools/check_world_missions.py
python tools/check_b27_activity_data.py
XDG_DATA_HOME="$PWD/build/b27-worldqa/rules-data" \
XDG_CONFIG_HOME="$PWD/build/b27-worldqa/rules-config" \
  godot --headless --path game --script ../tools/check_b27_layout_rules.gd
XDG_DATA_HOME="$PWD/build/b27-worldqa/rules-data" \
XDG_CONFIG_HOME="$PWD/build/b27-worldqa/rules-config" \
  godot --headless --path game --script ../tools/check_b27_story_guidance.gd
XDG_DATA_HOME="$PWD/build/b27-worldqa/userdata" \
XDG_CONFIG_HOME="$PWD/build/b27-worldqa/config" \
  timeout 240s godot --headless --path game \
  --script ../tools/check_b27_missions.gd -- --touch
DISPLAY=:97 XDG_DATA_HOME="$PWD/build/b27-worldqa/render-data" \
XDG_CONFIG_HOME="$PWD/build/b27-worldqa/render-config" \
  timeout 240s godot --path game --rendering-method gl_compatibility \
  --script ../tools/render_b27_activities.gd -- --touch
```

The data checks pass for 39 quests, 59 NPCs, seven World Missions, all exact
source/native mirrors, zero remaining quiz steps, stable legacy step counts,
acyclic finale requirements, and multiple solutions for all seven spatial games.
The actual-host suite passes **113 assertions** covering placement, goal
validation, saved work and undo, exact-once progression, route movement and
guidance, finale gating and legacy saves, remembered conversations, wildlife
metadata, entitlement repair, and district / Free Play practice isolation.
Its log is `build/b27-worldqa/runtime.log`.

The rendered suite passes **151 assertions** at 720×1280 and 1280×720, including
real touch events selecting and placing pieces, readable fixed-river cells,
viewport and button bounds, both club board shapes, live rotation, and Nell’s
opening offer → acceptance → active Help flow. The final screenshots and
`render.log` are in the same directory. The 3D viewport is deliberately disabled
in this layout-only fixture.

Pure spatial checks pass **24 assertions**. They inject JSON floating-point
blocked/reserved cells beneath otherwise fully valid arrangements, and test a
barrier across the only IN–OUT path. These caught and guard the numeric-type
membership issue found during visual review. A separate content probe passes
**21 guidance assertions** using real quest/dialogue data with world loading
stubbed, covering the normal story sequence, optional replay, and finale.
Evidence is `layout-rules.log` and `guidance.log`.

Root separately exercised actual rendered bird and rabbit postcard captures,
including rejection of stale target metadata. The host fixture emits known
engine resource-cleanup warnings on teardown; no script errors or assertion
failures remain. These are native and simulated-touch checks, not claims of
physical Android or controller-device testing.

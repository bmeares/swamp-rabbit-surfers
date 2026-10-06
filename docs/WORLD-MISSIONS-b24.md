# b24 mission direction and activity refinement

This update develops the six b23 World Missions without changing their IDs,
characters, quest JSON, rewards, places, or geometry. It also supplies a shared
briefing helper for the main story. The design goal is to make the next action,
success condition, and reason for waiting visible to the player.

## Player experience

- **Mission guidance:** `mission_briefing.gd` gives concrete instructions for
  pickup versus handover, arrival, conversation, saved postcards, service tasks,
  distance riding, concert performance, and parade rehearsal. All action names
  come from the shared touch/controller/keyboard prompt adapter. Help includes
  a checklist with completed, current, and future steps. It works for the main
  story when no World Mission is selected.
- **Routes:** guidance distinguishes traveling, wrong travel mode, returning
  after fast travel, slowing down, and holding inside a checkpoint. The progress
  bar counts completed stops plus the current hold fraction. Checkpoints remain
  ordered and require actual travel, the allowed mode, movement below 2 m/s,
  and the authored dwell time. Leaving a marker or speeding up resets that
  stop's hold; earlier stops remain complete.
- **Planning:** the header shows space used, needs met, and the exact remaining
  needs or over-budget amount. A hint suggests one useful addition or removal
  and explains its contribution. The hint searches valid plans for the fewest
  changes from the player's current selection. It does not select supplies.
- **Stencil printing:** every pad shows its current ink/paper state and its own
  target. Matching pads have a check mark as well as color feedback. A visible
  count tracks all nine pads. Undo, reset, and a next-press hint make experiments
  recoverable while preserving the cross-flip puzzle.
- **Chime phrases:** the player explicitly starts each phrase. Watch and Your
  Turn phases prevent input while a phrase is demonstrated. Entered notes remain
  visible; retries reset only the current phrase. The written score and slower
  playback are optional, and the player's turn has no timer. Completed phrases
  and partial correct input survive closing the panel.
- **Mobile activity panels:** the goal status, progress bar, completion button,
  and Save & close remain outside the scroll area. The shared question panel
  handles viewport resizing; scrollable controls retain touch drag and standard
  controller focus navigation. Completion and Close share one row in landscape
  to leave more room for the activity, including when an open panel rotates.

The workshop changes use native controls and synthesized chimes. They require
no new external assets or factual claims about the real locations. The b23
research and fictional-story boundary remain documented in
`docs/WORLD-MISSIONS-b23.md`.

## Integration and saves

`game/content/mission_briefing.gd` exposes static
`instruction(main, quest_id) -> String` and `help(main, quest_id) -> String`.
It uses `game/ui/input_prompts.gd` for Use, Camera, Save photo, and Wheels.
The verified concert threshold is 55% of its chart; the parade has 48 cues and
requires `ceil(48 * .55) = 27`.

`world_missions.gd` retains the b23 interface and adds:

- `open_help(quest_id = "")`: explicit quest or currently guided story.
- `guidance_progress()`: `{visible, value, max, label}`; hidden unless an active
  selected route owns guidance. Values combine completed stops and hold progress.
- `route_status(quest_id)`: phase and current actionable instruction, used by
  both the mission card and Help.

Unfinished workshop work is stored under the existing active quest:

```text
quests[id].world_activity = {
  version: 1, step: current_step, type: plan | stencil | echo,
  ...activity-specific selection, cells/history, or phrase/input/preferences
}
```

Every meaningful change updates the live save dictionary. Closing a workshop
commits it once; normal autosaves include the live snapshot. Restoring checks the
version, activity type, and exact step, and normalizes JSON numeric arrays. A
successful submission removes the snapshot before advancing. Practice never
writes quest work or awards money, friendship, or keepsakes. Audio callbacks
validate both panel identity and a cancellation serial, so closing or replacing
an activity cannot mutate the next panel.

No native map boundary, spatial cache, world geometry, or ABI2 manifest change is
part of this work.

## Verification

Run tests from the repository root with dedicated data/config directories; do
not use a player's normal save directory.

```bash
XDG_DATA_HOME="$PWD/build/b24-worldqa/userdata" \
XDG_CONFIG_HOME="$PWD/build/b24-worldqa/config" \
godot --headless --path game \
  --script ../tools/check_b24_world_missions.gd -- --touch

DISPLAY=:97 \
XDG_DATA_HOME="$PWD/build/b24-worldqa/render-userdata" \
XDG_CONFIG_HOME="$PWD/build/b24-worldqa/render-config" \
godot --path game --rendering-method gl_compatibility \
  --script ../tools/render_b24_world_missions.gd -- --touch
```

The actual-host gameplay suite passed **53 assertions**. It checks all possible
starting selections for hints in each of the five plans; exact main-story and
photo instructions; planner, stencil, and echo save/reload; undo/reset;
interrupted audio playback; route mode, movement, recovery and dwell feedback;
one-time rewards; and practice isolation. Evidence:
`build/b24-worldqa/runtime-final.log`.

The renderer passed **82 assertions**. It captures every activity at 720×1280
and 1280×720, both scroll top and bottom, plus the mission Help/checklist and
board. It checks actual viewport containment, pinned actions, scroll space,
touch drags that must not select items, and rotation of an already-open panel.
Evidence: `build/b24-worldqa/render-final.log` and matching PNGs. Injected touch
events use `Viewport.push_input(event, true)` because the portrait project's
logical viewport differs from physical window pixels.

The first visual run found a shared question-panel height retained after text
wrapping on landscape screens. The root agent corrected that shared layout;
the rerun verifies the fix rather than accepting the earlier screenshots.
Host shutdown reports existing renderer/ObjectDB leak diagnostics after the
tests complete; gameplay checks report no script errors.

The runs use the native desktop host with forced touch controls and software GL
rendering. They verify game behavior and phone layouts, not Android device
performance. Source was frozen after the passing visual run; the last gameplay
change was already covered by the 53-check suite, and the final footer layout
change was covered by the 82-check presentation suite.

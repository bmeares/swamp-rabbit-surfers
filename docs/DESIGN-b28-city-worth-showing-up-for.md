# b28 design: A City Worth Showing Up For

The player earns their place in Greenville by doing useful, playful things with
neighbors. The story's city opening should feel like the result of those
relationships. Existing saves retain their quest IDs and numeric steps; the new
projects are optional branches after Mike, not surprise new finale requirements.

## Three new playable projects

- **Make Greenville Cleanville:** June's park cleanup turns a visible messy area
  into a clean one. Three small, clearly marked clusters give short-term goals;
  each pickup changes the world and saved progress. The player finishes by
  returning to the organizer. Award 450 Rabbit Bucks and the existing Trail Flask
  stamina recovery upgrade. Dialogue emphasizes making room for neighbors rather
  than testing recycling trivia.
- **Fluor Field batting practice:** actual swings and hit trajectories, distinct
  from the existing fly-ball catching activity. Ten readable pitches, four
  contacts to pass, slower teaching pitches before variation. A single swing
  action works on keyboard, controller and touch. Early/late feedback, a timing
  zone and optional better scores teach timing without punishing failure. Award
  500 Rabbit Bucks and the Blue Ridge helmet. Preserve a clear stadium view and
  restore the prior player/camera state on every exit.
- **Reedy Relay:** a timed, marked trail course with a visible next checkpoint,
  clear start and finish, generous completion target, optional medals and saved
  personal best. Retry costs nothing. The route is measured against actual travel
  distance and avoids hazardous or inaccessible shortcuts. Award 500 Rabbit
  Bucks and BWG Smooth-Roll Bearings. The trip delivers something the community
  opening needs; speed is a playful bonus, not the only reason for the errand.

All three give a concise objective, controls appropriate to the current device,
progress feedback, and an explicit finish. Story rewards happen once. Replays
must not reset unrelated progress or duplicate currency. Mobile actions need
comfortable targets; score/progress information must leave the playfield clear.

## Story and presentation

Connect the existing projects through brief invitations and remembered personal
preferences. Each resident has a reason for participating in the opening. Keep
optional conversation branches, but advance the plot through action. Correct old
mission descriptions that no longer match the concert/parade rules. Existing
completed or active finales remain valid.

Use the established warm dark panels, cream type and gold focus/progress accents.
Keep teal for in-world activity accents where it aids recognition.
Keep critical actions visible on short landscape screens and mobile portrait;
scroll long dialogue in a bounded body with reachable choices. Avoid simultaneous
competing overlays. Inspect action cancellation, swimming/riding contact and
support surfaces rather than masking bad geometry with large invisible floors.

## Setting references

The fictional community activities draw on Greenville's real park volunteer
opportunities: [City parks volunteering](https://www.greenvillesc.gov/parks-volunteer-opportunities?contentId=7d2632a7-c065-4581-b321-eb7f3b8ff266).
The ballpark's recognizable left-field wall and scoreboard are informed by the
[official Fluor Field page](https://www.milb.com/greenville/ballpark).
These sources establish the setting, not an endorsement of the fictional events.

## Release gates

Sol 6.1 agents implement the activities and fixes. Root reviews the game design,
coordinates integration, and publishes only after mission, save migration,
geometry/contact, animation and responsive UI checks. Geometry findings must be
classified; passing targeted tests cannot certify every point of the city.
Regenerate launch caches if their inputs change. Build Linux, Android and macOS,
retain native updater ABI 2 when possible, verify signed public patches and a
real installed-launcher upgrade before reclaiming previous local builds.

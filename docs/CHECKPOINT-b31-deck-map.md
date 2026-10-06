# Steam Deck map and address search · 2.10.1 (b31)

On a controller, the map used to open with the search text box focused. That
needed the Deck's system keyboard (Steam + X), which the game never opened. The
D-pad stepped through every side-panel control, and there was no way to point at
a spot on the map. LB ("map") closed the map even though the hint said it zoomed:
`main.gd` polls the action and Godot 4.7 still counts a same-frame press as
"just pressed".

## Controller map (`game/ui/map_screen.gd`)

**Browse.** The map opens full screen with a reticle in the middle and a hint bar
along the bottom.

| Input | Action |
| --- | --- |
| Left stick / D-pad / right stick | Pan |
| LT / RT (analog), LB / RB | Zoom |
| A | Select the place under the reticle (gold highlight), or the spot. A again fast-travels. On a cluster, zoom in. |
| Y | Search addresses and places |
| X | Find me |
| B | Clear the pin, then close |

**Search (Y).** A built-in keyboard (digits, letters, `' . - &`, Space, Delete,
Clear) sits beside live results. **X** deletes, **Y** types a space, **LB/RB**
jump between the keys and the results, A chooses, and **B** goes back to the
map. A physical keyboard or the Steam keyboard also types into it. Choosing a
result flies to it and pins it; A then fast-travels. Address results now name
their area, e.g. "101 North Main Street · Green Valley" (Travelers Rest's Main
St). The same house number can exist on two Main Streets.

Mouse, keyboard and touch keep the old side panel. The layout switches back the
moment the mouse is used. While the controller map is open,
`ui/controller_ui.gd` sends input to `map.pad_input()` first and leaves focus to
the map (`manages_pad_focus()`). `main.gd` doesn't toggle the map on LB in that
state. The parks checklist and Bike Taxi button are in the side panel and aren't
reachable from the controller layout. The taxi still has its own button.

Known data gap: the OpenStreetMap address index has no downtown "101 North Main
Street" (the Canal Insurance building). That search finds only the Travelers
Rest address.

## Verification

- `tools/check_b31_map_pad.gd`: **23/23** with simulated Deck input. No text box
  grabs focus. Pan and zoom work. LB no longer closes the map. Y opens search, A
  types, X deletes, keyboard typing works, live address results, RB moves to the
  results and A pins one. Pin → fast-travel hint, B clears then leaves search,
  A + A travels, B closes, and the mouse layout is restored. Stills at 1280×800:
  `build/b31-qa/map-browse.png`, `map-search.png`, `map-pin.png`.
- `tools/check_map.gd` still reports two failures, `travel` and `bands`, in code
  this change doesn't touch. `travel`'s spot near KGMU lies outside the focus
  polygon, so no pin can be placed. `bands` has an unexpected `landmark` label in
  the wide band. Whether they failed before this change wasn't re-proven.
- No physical Steam Deck test (the Deck is off the LAN).

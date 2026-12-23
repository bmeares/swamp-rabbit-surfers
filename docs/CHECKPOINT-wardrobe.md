# Checkpoint: Wardrobe (player look)

Bennett: "the player needs to be able to choose from a male or female or white or black skin. Need more wardrobe
options." Built on the NPC agent's contract (life_catalog.json "wardrobe", docs/CHECKPOINT-npc.md "Wardrobe contract").
Status: done, not committed.

## What changed
- game/ui/wardrobe.gd (new): the Wardrobe screen in the menus theme. It has a Fraunces heading, Source Sans small-caps
  row labels with the current value, gold focus and rounded panels. Pickers:
  - Build (Masculine / Feminine chips)
  - Skin (7 round swatches, gold ring on the chosen one)
  - Hair (9, ‹ › stepper)
  - Hair colour (6 swatches)
  - Face (Classic, Round, Freckles; Beard for the masculine build)
  - Glasses, a tab of their own: 12 pairs or none, 9 frame colors. Look keys `glasses` (id, default "none") and
    `glasses_colour` (index); the old face "glasses" becomes the round pair on a classic face. One mesh beside the face
    (`game/sunday/cast/<build>_glasses_<id>.res`, baked by `tools/sunday_glasses.gd`), `tools/check_glasses.gd` checks it
  - Outfit (12, display names)
  It also has Randomise and Done. The live preview is a SubViewport with the build's glb, the idle clip and a
  0.35 rad/s turntable on a dark pad, warm key and cool rim light; changes apply in place, and the glb reloads only
  on a build change. Headless: no viewport. Esc / Back also closes it and keeps the edit. It hides the title or pause
  menu underneath while it is open.
- game/ui/menus.gd (hooks only): the title's Wardrobe button and a new pause-menu Wardrobe button (replacing the old
  three-outfit OptionButton, `_outfits()` removed) call `open_wardrobe()`. `commit_look()` writes the look to all of:
  - save["appearance"], plus the legacy save["outfit"]
  - the settings mirror (user://settings.json "appearance")
  - the local rider
  - the host's copy (net.gd)
- game/player/player.gd: `wardrobe()`, `ids()`, `normalize()` (defaults, validation, migration from the old "outfit";
  a face the build lacks falls back to Classic), `helmet()`, `wardrobe_rider(look, lod1)`, `apply_look()` (exactly
  one outfit / hair / face, hair_tucked under the cycling and skater helmets, npc_tint ShaderMaterial on every mesh
  with skin_tint / hair_tint), `saved_look(save)`.
  - The rider, its LOD1 (40 m swap kept), the plane pilot, all 16 clips and the jump-once rule come from the wardrobe
    glb.
  - `appearance` is the synced property (Sync ".:appearance", ON_CHANGE); `outfit` is now a view of
    appearance.outfit, so main.gd's `me().outfit = save.outfit`, the Cafe "Wear:" buttons and check_activities keep
    working. OUTFITS (3 legacy looks) stays for crowd.gd.
- game/net/net.gd (appearance sync only): `send_appearance()` -> `appearance_up` rpc to the host, which stores the look
  in `econ[id]` so a later set_save never brings back an old one. Peers see it through the rider's Sync.

## Checks (the check_all way, fresh XDG_DATA_HOME)
- check_ui PASS, with these steps:
  - new `wardrobe`: the screen, all pickers and display names, Feminine / Dark brown / Blond / Afro / Freckles /
    cycling, then Done -> save + disk + settings mirror.
  - new `look`: the rider shows exactly body, face_freckles, hair_tucked and outfit_cycling on LOD0 and LOD1; the
    npc_tint skin #4C2B1A and hair #D9B66E; 16 clips, jump once; the 40 m LOD swap.
  - new `wardrobe2`: the pause Wardrobe opens on the saved look; sundress shows at once with the afro back; save.json
    reloads it; the host copy is updated.
  - pause list now: Resume, Journal, Postcards, Sunrise, Noon, Sunset, Midnight, Wardrobe, Controls, Quit to title.
- check_rider PASS: new wardrobe block. Both builds x 12 outfits: the right parts on LOD0 and LOD1, npc_tint on
  every mesh, 16 clips, the helmet rule; male + freckles -> Classic; Sync has .:appearance.
- check_player, check_activities, check_net PASS.
- check_first_five FAILS at `night` only ("lamps lit nearby 0"), twice. This is not the wardrobe: the uncommitted
  world_builder.gd tree inventory / lamp-pool changes (other agents) put the hammock trees 375 m from the Cafe
  (122 m before) and out of lamp range. Every other step passes.

## Still
build/renders_wardrobe/wardrobe_mobile.png (Mac, Mobile renderer): render_stills.gd pose `wardrobe` over the title
vista (feminine build, deep brown skin, curls, black hair, glasses, flannel), mid-turntable. The pose closes the screen
with queue_free, not Done, so the still never writes the Mac's save.

## Hand-off (files I do not own)
- main.gd `begin(true)`: a New Game keeps only `outfit`. Carry `"appearance": save.get("appearance")` too.
  Meanwhile the settings mirror restores the look.
- main.gd `_hud()`: the Cafe "Wear: casual / cycling / furman" buttons are now redundant (all 12 outfits are free in
  the Wardrobe). Drop that loop and `wear()` when convenient; `set_outfit()` is unused by the menus now.
- The Mac sync for this still copied all game code (*.gd / *.gdshader / *.uid), game/assets/v2/rider/ and
  data/content/ (the wardrobe glbs were not on the Mac).

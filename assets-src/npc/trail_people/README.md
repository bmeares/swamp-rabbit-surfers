# Ty Houck and Calin Owens

Two Story residents built from the user's Road Guy Rob video, `~/Downloads/rgr.webm`, using the game's b40 stylized character kit. [references.json](references.json) records the source SHA256, timestamps and the limited professional facts used. The complete CPU transcription and reference sheets are QA artifacts under `build/b87-qa/ty`; proper-name ASR errors are corrected from the on-screen identification and the user's supplied names.

Ty's lower-third identifies him at 02:38–02:43. His slate-blue trail tee, green rabbit emblem, gray walking shorts and short salt-and-pepper curls are visible at 02:38–02:50. The new tee mark is original modeled geometry inspired by that outfit, not a sampled image. His friendly, expressive idle reflects the interview's hand gestures. His professional dialogue draws on the rail-to-trail project, practical partnerships, clear markings and everyday transportation.

Calin is identified by the narrator at 16:38–16:45. His sage short-sleeve button shirt, jeans and short swept dark hair are visible at 16:38–16:52. The modeled placket, buttons and pocket distinguish his shirt from Ty's. His attentive idle and dialogue about sidewalks, development-site links and a connected network follow the professional planning discussion. The user supplies his current Capital Projects Manager role; official City project/news listings also use that title.

All dialogue is original fiction, not an attributed quotation. Meeting places, all-day game schedules, a modest optional observation/photo gig and clothing-color approximations are authored game choices. They are not claims about either person's real daily location, private life or endorsement of the game. No private biographical facts are added. The two residents are created by Story content; they do not populate standalone Party Mode.

The optional **Read the Network** gig opens after Mike's first pizza shift when no chapter is active. It asks the player to observe the existing bridge approach, save a postcard of a nearby path connection, speak with Calin and return to Ty. It has no deliveries, litter collection, mandatory progression dependency or automatic acceptance. Both professional conversations are available before and after it.

## Rebuild

Run from the repository root:

```sh
blender -b --factory-startup -t 8 -P blender/characters/build_trail_people.py -- --write
```

Without `--write` the recipe reports its plan and changes no assets. It reads the accepted `game/assets/v2/npc/average_male.glb` rig and the existing `kit_parts.py`, `kit_geo.py` and `kit_anims.py`; it does not rebuild or alter any shared character library. It preserves the 18-bone rig and standard `idle`, `walk`, `talk`, `sit`, `wave` clips and adds the existing kit's personality clips.

Outputs are `game/assets/characters/npc/{ty_houck_male,calin_owens_male}{,_lod1}.glb` and their JSON sidecars. After Godot imports them, bake only those four `.arrays.bin` files using the same `char_kit.part_arrays`/zstd format as `tools/bake_kit_arrays.gd`. This prevents runtime GPU readback. Likeness `body_type` overrides select the named models through the existing kit lookup; no runtime selector or world geometry changes are needed. In the non-kit developer fallback, ordinary library-compatible NPC looks remain valid.

The game's automatic portrait renderer, `game/debug/npc_portraits.gd`, renders these same models. No photo texture or generated bitmap portrait is used. Materials, tint channels, LOD switching and the one-merged-mesh-per-LOD contract remain unchanged.

Follow the repository's b40 tracking convention: track recipes, provenance/sidecar JSON and `.glb.import` metadata; leave generated GLBs and `.arrays.bin` files ignored. Their delivered bytes are recorded in `manifest.json` and included in release artifacts. Do not bundle the reference video, its audio, or the extracted frames.

## Gameplay and conversation verification

`tools/check_b87_trail_people.gd` uses the real asynchronous Story launch, native Ultra Terrain3D, the live content registry and actual local co-op riders. It checks safe floor/contact capsules, dedicated skinned LODs, zero array readback, all-chapter and midnight/noon/late-night availability, split → shared conversation → split restoration, optional acceptance, visible arrival/photo guidance, the host controller's actual photo trigger, and a once-only base reward of 60 Rabbit Bucks (the Easy fixture). The optional gig never enters the chapter chain. Host-led shared Story lets everyone help with arrival objectives; the host takes the photo and leads the conversations, with that rule shown in shared guidance.

The new greetings have two choices each; all professional branches remain reachable. Conversation cards reserve visible space for the speaker, scroll long captions and choices, and compose the animated/skinned head above the actual panel. The camera keeps its collision-tested position. The same head centre handles children and scaled adults. Guest controllers can choose dialogue or leave, and both actual local views resume after a conversation.

Use isolated user data and Dummy audio, for example:

```sh
XDG_DATA_HOME=/tmp/srs-trail-qa godot --headless --path game --audio-driver Dummy \
  --script ../tools/check_b87_trail_people.gd -- --quality=Ultra --no-opening
XDG_DATA_HOME=/tmp/srs-conversation-qa godot --headless --path game --audio-driver Dummy \
  --script ../tools/check_b87_conversation.gd
XDG_DATA_HOME=/tmp/srs-conversation-touch-qa godot --headless --path game --audio-driver Dummy \
  --script ../tools/check_b87_conversation.gd -- --touch
```

The fixtures refuse ordinary player-data locations. `--render --out=DIR` on the trail fixture adds in-world dialogue captures and renders the same automatic 192×224 portraits used by game menus; a native renderer is required. `--touch` also checks a short landscape phone viewport. Source evidence and before/after captures are retained in `build/b87-qa/ty`.

Verified locally: all four GLBs preserve the 18-bone/five-clip/no-image contract, all four CPU array sidecars match, and a recipe dry run leaves all ten output files unchanged. The real Story/couch sequence passed 66 checks, including an actual guest arrival with grace and contribution credit, visible Leave controls, and modal announcement/status suppression; the controller/caption/framing matrix passed 227 desktop and 299 touch checks, including actual child and scaled-adult models. The initial native packaged-game review passed 40 checks and produced both portraits; it identified the covered-face issue that prompted the conversation improvements. The updated full packaged-game review passed 59 checks and confirmed uncovered faces, portraits and actual split-view return. The final full packaged-game review passed 69 checks, including restored split status, clear Leave controls, and suppressed seasonal/status overlays during dialogue.

None of these source/data/UI changes alters the 70 world-cache geometry inputs. The physical Greenville world, Terrain3D quality, saved chapter IDs and previous progress are preserved.

Co-op status pills and exploration announcements yield while a conversation or another modal screen owns the view. The announcement’s presentation resumes after closing; event mechanics continue. Entering Party Mode discards a pending Story announcement instead of reviving it later.

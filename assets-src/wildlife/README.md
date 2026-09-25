# Wildlife delivery

Original metre-scale meshes in `game/assets/v2/wildlife/`, front Godot -Z. `wildlife_catalog.json` records exact GLB and PNG hashes, sources, animation names, triangle counts and LOD partners. Shared `bird_atlas` has original feather, pigment, bark and fur patterns; butterfly cards have separate original alpha-cutout paintings. No reference photograph pixels are distributed.

| Asset | Clips | Placement |
|---|---|---|
| cardinal, mockingbird, blue_jay | perch, fly | Origin at feet; use perch on a branch or ground |
| mallard | float, idle, preen | Origin at feet; modeled waterline +0.085 m |
| great_blue_heron | stand, fish, takeoff | Origin at feet; takeoff is nonlooping with 0.4 m upward root motion |
| grey_squirrel | run, sit | In-place loop; engine supplies translation |
| dog | walk, sit, trot | In-place loops; leash_attach follows head/collar bone |
| butterfly_monarch, butterfly_swallowtail | flutter | Root at card centre; engine supplies flight path |
| turtle_on_log | static | Ground-based log; log-colonly collision |

Birds have body, articulated neck/head, two-part wings, feet and tail. Rest geometry has wings extended; select a resting clip for grounded placement. Folded poses shorten the wing's span through keyed bone scale. Small bird colours model a male cardinal, grey mockingbird and crested blue jay; mallard models the green-headed drake. Butterfly cards are two independently weighted wings, alpha mask and double-sided material. Their spans are 0.10 and 0.12 m. Animals use engine-owned avoidance/controller collision; the touchable log includes a low-poly closed collider.

Every asset above 3,000 visible triangles has a skinned LOD1 near 2,400 triangles. Clips and joint contracts persist at both levels. Use animation blending when switching clips and coordinate the nonlooping heron takeoff with the engine's movement controller. The models are authored approximations for ambient wildlife, not biological scans.

Build: `python3 assets-src/build_wildlife_textures.py`, then Blender `--python assets-src/build_wildlife.py -- <names>`. `check_wildlife.py` reimports every delivered GLB, audits weights, clip names, evaluated motion and looping endpoints; it also writes the catalog. Street-height preview builders use the actual GLBs at 1.75 m camera height. Evidence lives under `.claude/mailbox/game-v2-unreal/evidence/codex-wildlife-*`.

Field-mark references (read-only, no pixels copied): Cornell Lab [Northern Cardinal](https://www.allaboutbirds.org/guide/Northern_Cardinal/id), [Blue Jay](https://www.allaboutbirds.org/guide/Blue_Jay/id), and [Great Blue Heron](https://www.allaboutbirds.org/guide/Great_Blue_Heron/id). All geometry, texture drawings and animation curves are original.

## Dog revision b

Fable0089 accepted the other nine assets and requested a closer-view canine. `build_dog_b.py` and `build_dog_b_textures.py` now own the dog; rebuild those after the general wildlife builder if rebuilding the entire library. The dog has a continuous ribcage/waist/neck loft, hock and pastern contours, four toes per paw, a curved three-joint tail, swinging floppy ears, a blue collar, buckle and tag. All existing joint names and leash attachment persist; ear.L and ear.R are additive joints. The brown/white short-coat maps are independent of the frozen shared bird atlas. Base is5750triangles with a2400triangle skinnedLOD.

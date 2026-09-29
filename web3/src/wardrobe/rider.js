// Apply a wardrobe look to the procedural rider (kit/character_rig.js: hips / torso / head / legs / arms pivots with bendable knees and elbows). The look picks the build,
// skin tone, hair style + colour, face preset, outfit and helmet; the character kit rebuilds the body layers (skin, clothes, hair, helmet, shoes) only when the look changes.
// `look` is a normalised appearance, `wear` = { helmet: bool } (riding or a helmet outfit). Idempotent.
import { SKIN, HAIR_COLOURS, HELMET_COLOURS, outfitOf } from './catalog.js';
import { dressRider } from '../kit/character_rig.js';

export function applyLook(rider, look, wear = {}) {
  const U = rider.userData, sig = (wear.sig || JSON.stringify(look)) + (wear.helmet ? 'H' : '');
  if (U._look === sig) return false; U._look = sig;
  if (!U._base) U._base = { scale: rider.scale.x, hipsY: U.hips.position.y };
  const out = outfitOf(look.outfit), skin = SKIN[look.skin_tone][1], fem = look.build === 'female';
  rider.scale.setScalar(U._base.scale * (fem ? 0.955 : 1));
  dressRider(rider, look, { helmet: !!(wear.helmet || out.helmet) },
    { skin, hair: HAIR_COLOURS[look.hair_colour][1], helm: HELMET_COLOURS[look.helmet_colour][1], shirt: out.shirt, pants: out.pants });
  return true;
}

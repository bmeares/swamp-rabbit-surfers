// Wardrobe catalogue (game/assets/v2/rider/life_catalog.json "wardrobe" contract): builds, 12 outfits, 9 hair styles, faces per build, 7 skin tones, 6 hair colours; the web
// adds a helmet colour. Outfit colours / extras are the procedural stand-ins for the Godot outfit meshes (`helmet` outfits always wear one; wheels add a riding helmet).
export const BUILDS = [{ id: 'male', name: 'Masculine' }, { id: 'female', name: 'Feminine' }];
export const SKIN = [['Porcelain', '#F7D9C4'], ['Fair', '#EDC3A2'], ['Light tan', '#D9A377'], ['Tan', '#BC7F55'], ['Brown', '#94603D'], ['Deep brown', '#6E4128'], ['Dark brown', '#4C2B1A']];
export const HAIR_COLOURS = [['Black', '#1F1712'], ['Dark brown', '#3F2A1D'], ['Brown', '#6E4527'], ['Auburn', '#9C4E2B'], ['Blond', '#D9B66E'], ['Grey', '#BAB6B0']];
export const HELMET_COLOURS = [['White', '#F2EFE8'], ['Red', '#C9503F'], ['Teal', '#2F8F8C'], ['Yellow', '#E9B84A'], ['Navy', '#2B3C66'], ['Black', '#2A2C30']];
export const HAIR = [['crop', 'Short crop'], ['curls', 'Curls'], ['ponytail', 'Ponytail'], ['bob', 'Bob'], ['long', 'Long'], ['bald', 'Bald'], ['cap', 'Ball cap'], ['bun', 'Top bun'], ['afro', 'Afro']];
export const FACES = { male: [['oval', 'Classic'], ['round', 'Round'], ['glasses', 'Glasses'], ['beard', 'Beard']], female: [['oval', 'Classic'], ['round', 'Round'], ['glasses', 'Glasses'], ['freckles', 'Freckles']] };
export const OUTFITS = [
  { id: 'casual', name: 'Everyday tee and jeans', shirt: '#5B8FB9', pants: '#34456A' },
  { id: 'cycling', name: 'Swamp Rabbit cycling kit', shirt: '#2F8F8C', pants: '#26292F', helmet: true, extra: 'stripe' },
  { id: 'furman', name: 'Furman hoodie', shirt: '#4B2E6B', pants: '#5C5F66', extra: 'hood' },
  { id: 'jogger', name: 'Trail runner', shirt: '#E0563B', pants: '#26292F', extra: 'headband' },
  { id: 'skater', name: 'Skate jersey and pads', shirt: '#E8B64A', pants: '#2A2C30', helmet: true, extra: 'pads' },
  { id: 'sundress', name: 'Sundress', shirt: '#E9C25A', pants: 'skin', extra: 'dress' },
  { id: 'hoodie', name: 'Green hoodie', shirt: '#3F7A4A', pants: '#3A3F48', extra: 'hood' },
  { id: 'business', name: 'Downtown suit', shirt: '#2B2F3A', pants: '#2B2F3A', extra: 'tie' },
  { id: 'flannel', name: 'Flannel and jeans', shirt: '#A0392F', pants: '#3A5578', extra: 'checks' },
  { id: 'rainshell', name: 'Rain shell', shirt: '#E6C229', pants: '#2F3B52', extra: 'rainhood' },
  { id: 'volunteer', name: 'Trail volunteer vest', shirt: '#E8E2D0', pants: '#5A5140', extra: 'vest' },
  { id: 'wintercoat', name: 'Winter coat and scarf', shirt: '#5A4636', pants: '#2C3038', extra: 'coat' },
];
export const DEFAULT_LOOK = { build: 'male', outfit: 'casual', hair: 'crop', face: 'oval', skin_tone: 3, hair_colour: 1, helmet_colour: 0 };
export const outfitOf = id => OUTFITS.find(o => o.id === id) || OUTFITS[0];
// every key present and valid (player.gd normalize)
export function normalize(a = {}) {
  const b = BUILDS.some(x => x.id === a.build) ? a.build : DEFAULT_LOOK.build;
  return {
    build: b, outfit: OUTFITS.some(o => o.id === a.outfit) ? a.outfit : DEFAULT_LOOK.outfit,
    hair: HAIR.some(x => x[0] === a.hair) ? a.hair : DEFAULT_LOOK.hair,
    face: FACES[b].some(x => x[0] === a.face) ? a.face : 'oval',
    skin_tone: Math.max(0, Math.min(SKIN.length - 1, a.skin_tone | 0 || (a.skin_tone === 0 ? 0 : DEFAULT_LOOK.skin_tone))),
    hair_colour: Math.max(0, Math.min(HAIR_COLOURS.length - 1, a.hair_colour | 0 || (a.hair_colour === 0 ? 0 : DEFAULT_LOOK.hair_colour))),
    helmet_colour: Math.max(0, Math.min(HELMET_COLOURS.length - 1, a.helmet_colour | 0)),
  };
}
export function randomLook() {
  const pick = a => a[Math.floor(Math.random() * a.length)], b = pick(BUILDS).id;
  return normalize({ build: b, outfit: pick(OUTFITS).id, hair: pick(HAIR)[0], face: pick(FACES[b])[0], skin_tone: Math.floor(Math.random() * SKIN.length), hair_colour: Math.floor(Math.random() * HAIR_COLOURS.length), helmet_colour: Math.floor(Math.random() * HELMET_COLOURS.length) });
}

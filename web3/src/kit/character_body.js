// Character kit, body: torso, neck, arms, hands, legs, shoes and clothing layers as separate smooth shells (never coplanar: skin is only built where no garment covers it).
// One generator serves the rider rig and the instanced pedestrians. Frame: y up from the soles, +z forward, character-left at x < 0. Skeleton parts (people shader):
// 0 body / pelvis, 7 upper torso (rider only), 1 / 2 thigh L / R, 5 / 6 shin + shoe L / R, 3 / 4 arm L / R, 9 head. Hip pivot at y = H, shoulder at H + .5 U.
import { lerp, smooth, rows, loft, loftZ, ellipsoid, tube, place, mk } from './character_geo.js';

// body shapes (metres): hw hip half width, wa waist, sw shoulder (arm centre x), ar arm radius, lr thigh radius, zc chest depth, zw waist depth
export const SHAPES = {
  slim: { hw: .14, wa: .112, sw: .205, ar: .045, lr: .066, zc: .088, zw: .078, belly: 0, bust: 0, neck: .044 },
  average: { hw: .155, wa: .13, sw: .235, ar: .053, lr: .078, zc: .10, zw: .088, belly: 0, bust: 0, neck: .05 },
  athletic: { hw: .155, wa: .128, sw: .272, ar: .062, lr: .09, zc: .108, zw: .09, belly: 0, bust: 0, neck: .057 },
  sturdy: { hw: .19, wa: .18, sw: .285, ar: .066, lr: .10, zc: .125, zw: .112, belly: .03, bust: 0, neck: .058 },
  child: { hw: .13, wa: .118, sw: .19, ar: .046, lr: .066, zc: .09, zw: .082, belly: .01, bust: 0, neck: .043 },
  elder: { hw: .15, wa: .14, sw: .225, ar: .05, lr: .074, zc: .098, zw: .092, belly: .012, bust: 0, neck: .047 },
  male: { hw: .155, wa: .128, sw: .25, ar: .057, lr: .083, zc: .104, zw: .09, belly: 0, bust: 0, neck: .053 },
  female: { hw: .166, wa: .104, sw: .205, ar: .046, lr: .074, zc: .088, zw: .076, belly: 0, bust: .016, neck: .041 },
};

// shoe: rows along z [z, half width, half height, centre y]
function shoeRows(style, s) {
  if (style === 'dress') return [[-.075, .026 * s, .03 * s, .04 * s], [-.05, .036 * s, .046 * s, .052 * s], [.02, .04 * s, .05 * s, .05 * s], [.1, .04 * s, .036 * s, .038 * s], [.17, .03 * s, .026 * s, .028 * s], [.205, .014 * s, .016 * s, .02 * s]];
  if (style === 'boot') return [[-.08, .03 * s, .06 * s, .06 * s], [-.05, .043 * s, .085 * s, .085 * s], [.02, .046 * s, .085 * s, .08 * s], [.09, .046 * s, .05 * s, .055 * s], [.16, .037 * s, .038 * s, .04 * s], [.2, .02 * s, .024 * s, .028 * s]];
  return [[-.07, .034 * s, .05 * s, .052 * s], [-.04, .043 * s, .056 * s, .058 * s], [.02, .047 * s, .054 * s, .056 * s], [.09, .047 * s, .04 * s, .044 * s], [.15, .043 * s, .032 * s, .036 * s], [.185, .034 * s, .024 * s, .029 * s]];
}

export function bodyParts(spec) {
  const sh = SHAPES[spec.shape] || SHAPES.average, H = spec.H || 0.92, U = spec.U || 1, k = H / 0.92, q = spec.q || 'near', P = [], people = !!spec.people;
  const seg = q === 'rider' ? 9 : q === 'near' ? 7 : 4, fem = spec.shape === 'female' || !!spec.fem, far = q === 'far';
  const nearQ = q === 'near', O = spec.outfit || {}, top = O.top || 'tee', sleeve = O.sleeve || 'short', bot = O.bottom || 'jeans', splitTorso = q === 'rider';
  const Y = dy => H + dy * U, ch = sh.sw - sh.ar * 1.05;
  const add = (g, role, part, o) => { P.push(mk(g, role, part, o)); return g; };
  const sk = { tone: [0.9, 1.02] };
  // ---------------------------------------------------------------- profiles
  const TORSO = [[-.09, sh.hw * 1.02, sh.zw * 1.3, 0], [0, sh.hw * 1.06, sh.zw * 1.34 + sh.belly * .4, sh.belly * .3], [.14, sh.wa, sh.zw + sh.belly, sh.belly * .5], [.27, (sh.wa + ch) / 2, (sh.zw + sh.zc) / 2 + sh.belly * .4, sh.bust * .3 + sh.belly * .3],
    [.38, ch, sh.zc + sh.bust * .8, sh.bust * .6], [.45, ch * 1.0, sh.zc * .95, sh.bust * .2], [.5, ch * 1.0, sh.zc * .82, 0], [.535, ch * .72, sh.zc * .66, 0], [.565, sh.neck * 1.6, sh.neck * 1.5, 0]];
  // section keys: the table's own keys inside the range plus both ends (far LOD: ends + middle)
  const keys = (tab, d0, d1, sparse = false) => { if (Math.abs(d1 - d0) < 1e-4) return [d0]; const lo = Math.min(d0, d1), hi = Math.max(d0, d1); let k = tab.map(r => r[0]).filter(x => x > lo + 0.012 && x < hi - 0.012); if (far) k = k.filter((_, i) => i % 2 === 1); else if (sparse && nearQ) k = k.filter((_, i) => i % 2 === 0); const a = [lo, ...k, hi]; return d0 <= d1 ? a : a.reverse(); };
  // loose tops hang straight from the chest (men, pedestrians); fitted ones follow the waist (women, cycling kit)
  const torsoSecs = (d0, d1, infl = 0, loose = false) => keys(TORSO, d0, d1).map(dy => { const r = rows(TORSO, dy), l = loose && dy < .3 && dy > -.2; return { y: Y(dy), rx: (l ? Math.max(r[0], ch * .9) : r[0]) * U + infl, rz: (l ? Math.max(r[1], sh.zc * .86) * (1 + .2 * smooth(.1, -.03, dy)) : r[1]) * U + infl, cz: r[2] * U }; });
  const looseTop = !fem && !['jersey', 'tank', 'dress'].includes(top);
  const ar = sh.ar;
  const ARM = [[-.02, ar * .98, ar * .98, 0], [.05, ar * 1.0, ar * 1.0, 0], [.16, ar * .9, ar * .9, 0], [.27, ar * .84, ar * .86, .004], [.34, ar * .84, ar * .84, .012], [.46, ar * .66, ar * .66, .03], [.53, ar * .56, ar * .58, .042]];
  const shY = Y(.5), armX = sh.sw * U * .95;
  const armSecs = (d0, d1, infl = 0) => keys(ARM, d0, d1, true).map(d => { const r = rows(ARM, d); return { y: shY - d * U, rx: r[0] * U + infl, rz: r[1] * U + infl, cz: r[2] * U }; });
  const lr = sh.lr, legX = sh.hw * 0.52;
  const THIGH = [[-.42 * k, lr * .78, lr * .82, 0], [-.28 * k, lr * .92, lr * .95, 0], [-.1 * k, lr * 1.04, lr * 1.06, 0], [.03, lr * 1.02, lr * 1.04, 0]];
  const SHIN = [[-.83 * k, lr * .5, lr * .52, 0], [-.79 * k, lr * .52, lr * .54, 0], [-.65 * k, lr * .62, lr * .66, -.004], [-.50 * k, lr * .80, lr * .84, -.008], [-.40 * k, lr * .80, lr * .82, 0]];
  const legSecs = (tab, d0, d1, infl = 0) => keys(tab, d0, d1, true).map(d => { const r = rows(tab, d); return { y: H + d, rx: r[0] + infl, rz: r[1] + infl, cz: r[2] }; });
  const knee = -.42 * k, ankle = -.83 * k;
  const piv = { hipY: H, shoulderY: shY, headY: Y(.77), kneeY: H + knee, armX, legX, U, neckY: Y(.6) };

  // ---------------------------------------------------------------- torso
  const hems = { tee: -.03, tank: -.03, long: -.03, hoodie: -.05, jacket: -.07, suit: -.1, vest: -.03, jersey: -.03, shell: -.1, flannel: -.05, coat: -.3, dress: -.02 };
  const hemDy = hems[top] ?? -.07, topTop = top === 'tank' ? .47 : top === 'dress' ? .47 : .565;
  const torsoLayer = (role, d0, d1, inf, o = { tone: [0.86, 1.04] }, capBot = 0) => {
    if (d1 - d0 < .02) return;
    const cut = 0.02, lz = looseTop && role === 'top';
    if (splitTorso && d0 < cut && d1 > cut) {
      add(loft(torsoSecs(d0, cut, inf, lz), { seg }), role, 0, o);
      add(loft(torsoSecs(cut, d1, inf, lz), { seg, capTop: 0.008 }), role, 7, o);
    } else add(loft(torsoSecs(d0, d1, inf, lz), { seg, capTop: d1 > .5 ? 0.008 : 0, capBot }), role, splitTorso && d0 >= cut ? 7 : 0, o);
  };
  if (top === 'none') torsoLayer('skin', -.09, .565, 0, sk);
  else {
    torsoLayer('top', hemDy, topTop, 0.011);
    if (top === 'tank' || top === 'dress') torsoLayer('skin', topTop - .06, .565, 0, sk);
    if (hemDy > -.09 && top !== 'dress') torsoLayer(bot === 'skirt' || bot === 'none' ? 'skin' : 'bottom', -.09, hemDy + .012, 0.004, { tone: [0.84, 1.02] });
  }
  add(loft([{ y: Y(.5), rx: sh.neck * U, rz: sh.neck * 1.05 * U, cz: .004 }, { y: Y(.66), rx: sh.neck * .96 * U, rz: sh.neck * 1.02 * U, cz: .012 }], { seg: seg > 7 ? 8 : 5 }), 'skin', splitTorso ? 7 : 0, sk);
  if (O.collar && !far) add(loft([{ y: Y(.545), rx: sh.neck * 1.75 * U, rz: sh.neck * 1.65 * U, cz: 0 }, { y: Y(.605), rx: sh.neck * 1.5 * U, rz: sh.neck * 1.45 * U, cz: 0.006 }], { seg: seg > 6 ? 10 : 6 }), O.collar === 'white' ? 'fixed' : O.collar === 'accent' ? 'accent' : 'top', splitTorso ? 7 : 0, { hex: '#f4f1ea', tone: [0.9, 1.05] });

  // ---------------------------------------------------------------- arms + hands (rider: upper arm part 3 / 4, forearm + hand part 13 / 14 so the elbow can bend)
  const armPart = (s, d) => (splitTorso && d >= .26) ? (s < 0 ? 13 : 14) : (s < 0 ? 3 : 4);
  const armLayer = (s, role, d0, d1, infl, o, opt = {}) => {
    const ax = s * armX, at = (g) => place(g, { x: ax }), n = (a, b) => Math.max(2, Math.round((b - a) / .11) + 1);
    if (splitTorso && d0 < .27 && d1 > .3) {
      add(at(loft(armSecs(d0, .27, infl, n(d0, .27)), { seg, ...opt, capBot: 0 })), role, armPart(s, d0), o);
      add(at(loft(armSecs(.27, d1, infl, n(.27, d1)), { seg, capTop: 0 })), role, armPart(s, .3), o);
    } else add(at(loft(armSecs(d0, d1, infl, n(d0, d1)), { seg, ...opt })), role, armPart(s, d0 + .01), o);
  };
  for (const s of [-1, 1]) {
    const ax = s * armX, cap = ar * 1.1 * U;
    if (people) {
      add(place(loft(armSecs(-.02, .16, 0.007), { seg, capTop: cap }), { x: ax }), 'top', s < 0 ? 3 : 4, { tone: [0.86, 1.04] });
      add(place(loft(armSecs(.14, .53, 0.007), { seg }), { x: ax }), 'forearm', s < 0 ? 3 : 4, { tone: [0.9, 1.04] });
    } else {
      const end = sleeve === 'none' ? -1 : sleeve === 'long' ? .5 : .19;
      if (sleeve !== 'none') armLayer(s, 'top', -.02, end, 0.006, { tone: [0.86, 1.04] }, { capTop: cap });
      armLayer(s, 'skin', sleeve === 'none' ? -.02 : end - .03, .53, 0, sk, sleeve === 'none' ? { capTop: cap } : {});
      if (O.cuff && sleeve === 'long') armLayer(s, O.cuff === 'accent' ? 'accent' : 'top', .46, .52, 0.012, { tone: [0.78, 0.95] });
      if (sleeve === 'short' && O.hemAccent) armLayer(s, 'accent', .16, .19, 0.0105, { tone: [0.9, 1] });
    }
    if (far) continue;
    const hp = people ? (s < 0 ? 3 : 4) : (s < 0 ? 13 : 14);
    const hy = shY - .585 * U, hz = .048 * U, hr = O.glove ? 'accent' : 'skin', hs = ar / .053 * U, hseg = nearQ ? 5 : 6, hr_ = 3;
    add(place(ellipsoid(.031 * hs, .056 * hs, .024 * hs, { seg: hseg, rings: hr_ }), { x: ax, y: hy, z: hz }), hr, hp, sk);
    add(place(ellipsoid(.0125 * hs, .03 * hs, .013 * hs, { seg: nearQ ? 4 : 5, rings: nearQ ? 2 : 3 }), { x: ax - s * .024 * hs, y: hy + .016 * hs, z: hz + .022 * hs, rx: -.5, rz: -s * .35 }), hr, hp, sk);
    if (splitTorso) { const ex = shY - .27 * U; add(place(ellipsoid(ar * .9 * U + (sleeve === 'long' ? .009 : 0), ar * .9 * U, ar * .9 * U + (sleeve === 'long' ? .009 : 0), { seg: 6, rings: 3 }), { x: ax, y: ex, z: .004 * U }), sleeve === 'long' ? 'top' : 'skin', s < 0 ? 13 : 14, sk); }
  }

  // ---------------------------------------------------------------- legs
  const lseg = q === 'near' ? 6 : q === 'rider' ? 7 : 4;
  const shortsEnd = -.3 * k, skirty = top === 'dress' || bot === 'skirt';
  const pantsInfl = bot === 'joggers' ? 0.014 : bot === 'suit' ? 0.01 : 0.009;
  for (const s of [-1, 1]) {
    const lx = s * legX, at = (g) => place(g, { x: lx }), tp = s < 0 ? 1 : 2, sp = s < 0 ? 5 : 6;
    const thighEnd = knee - 0.02, isShort = bot === 'shorts' || bot === 'tights';
    if (people) {
      add(at(loft(legSecs(THIGH, 0, shortsEnd, pantsInfl, 3), { seg: lseg, capTop: lr * 0.95 })), 'bottom', tp, { tone: [0.84, 1.02] });
      add(at(loft(legSecs(THIGH, shortsEnd + .02 * k, thighEnd, 0.005, 3), { seg: lseg })), 'shin', tp, { tone: [0.86, 1.03] });
      add(at(loft(legSecs(SHIN, knee + .02, ankle, 0.005, far ? 4 : 5), { seg: lseg })), 'shin', sp, { tone: [0.86, 1.04] });
    } else {
      if (skirty || bot === 'none') {
        add(at(loft(legSecs(THIGH, 0, thighEnd, 0, 4), { seg: lseg, capTop: lr * 0.95 })), 'skin', tp, sk); add(at(loft(legSecs(SHIN, knee + .02, ankle, 0, 5), { seg: lseg })), 'skin', sp, sk);
      } else if (isShort) {
        add(at(loft(legSecs(THIGH, 0, shortsEnd, pantsInfl, 3), { seg: lseg, capTop: lr * 0.95 })), 'bottom', tp, { tone: [0.84, 1.02] });
        add(at(loft(legSecs(THIGH, shortsEnd + .03 * k, thighEnd, 0, 3), { seg: lseg })), 'skin', tp, sk);
        add(at(loft(legSecs(SHIN, knee + .02, ankle, 0, 5), { seg: lseg })), 'skin', sp, sk);
        if (O.socks && !far) add(at(loft(legSecs(SHIN, -.66 * k, ankle + .015, 0.0045, 3), { seg: lseg })), 'fixed', sp, { hex: '#f1efe8', tone: [0.9, 1.03] });
      } else {
        add(at(loft(legSecs(THIGH, 0, thighEnd, pantsInfl, 4), { seg: lseg, capTop: lr * 0.95 })), 'bottom', tp, { tone: [0.84, 1.02] });
        add(at(loft(legSecs(SHIN, knee + .02, ankle + .01 * k, pantsInfl * .8, 5), { seg: lseg })), 'bottom', sp, { tone: [0.86, 1.04] });
        if (bot === 'jeans' && !far) add(at(loft(legSecs(SHIN, ankle + .06 * k, ankle + .02 * k, pantsInfl * .8 + 0.006, 2), { seg: lseg })), 'bottom', sp, { tone: [0.7, 0.9] });   // turned-up cuff
      }
      if (O.pads && !far) {   // skate knee pads
        add(place(ellipsoid(lr * 1.05, lr * 1.0, lr * .75, { seg: 8, rings: 4 }), { x: lx, y: H + knee + .02, z: lr * .62 }), 'fixed', tp, { hex: '#2a2c30', tone: [0.9, 1.1] });
        add(place(ellipsoid(lr * .95, lr * .55, lr * .55, { seg: 7, rings: 3 }), { x: lx, y: H + knee + .02 + lr * .9, z: lr * .5 }), 'accent', tp, { tone: [0.9, 1.05] });
      }
    }
    const bare = isShort || skirty || bot === 'none';
    if (splitTorso || (people && !far)) add(place(ellipsoid(lr * .8 + (bare ? 0 : pantsInfl * .8), lr * .78, lr * .82 + (bare ? 0 : pantsInfl * .8), { seg: 6, rings: 3 }), { x: lx, y: H + knee, z: 0 }), bare ? 'skin' : 'bottom', sp, { tone: [0.86, 1.04] });
    // shoes (rigid with the shin part)
    if (far) add(place(ellipsoid(.042, .04, .1, { seg: 5, rings: 3 }), { x: lx, y: .035, z: .045 }), 'fixed', sp, { hex: '#2a2c30', tone: [0.9, 1] });
    else {
      const style = O.shoe || 'sneaker', ss = Math.min(1.25, Math.max(.8, sh.lr / .078 * U)), sseg = 6, caps = 2;
      let R = shoeRows(style, ss); R = [R[0], R[1], R[3], R[5]];
      const up = loftZ(R.map(([z, w, hh, cy]) => ({ z, rx: w, ry: hh, cy })), { seg: sseg, caps });
      add(place(up, { x: lx, y: 0.006, z: 0.018 }), 'shoe', sp, { tone: [0.78, 1.06] });
      const soleR = [R[0], R[R.length - 1]].map(([z, w]) => ({ z: z * 1.0, rx: w * 1.06, ry: .012, cy: .009 }));
      add(place(loftZ(soleR, { seg: sseg, caps }), { x: lx, y: 0.0, z: 0.018 }), 'fixed', sp, { hex: style === 'dress' ? '#3a2f2a' : '#e9e3d4', tone: [0.9, 1] });
      if ((style === 'boot' || O.laces) && !nearQ) add(place(ellipsoid(.02, .01, .04, { seg: 6, rings: 3 }), { x: lx, y: .085 * Math.min(1.25, ss) , z: .05 }), 'fixed', sp, { hex: '#e9e4d6', tone: [1, 1] });
    }
  }

  // ---------------------------------------------------------------- lower garments that are not legs
  // skirt / coat skirt: in the rider rig two half shells ride on the legs (thigh parts), so the skirt fans forward when the knees come up; rigid in one piece elsewhere
  const skirtShell = (secs, role, o, sg) => {
    if (splitTorso) for (const s of [-1, 1]) add(loft(secs, { seg: Math.ceil(sg / 2), arc: s < 0 ? [Math.PI, Math.PI * 2] : [0, Math.PI] }), role, s < 0 ? 1 : 2, o);
    else add(loft(secs, { seg: sg }), role, 0, o);
  };
  if (top === 'dress' || bot === 'skirt') {
    const y0 = top === 'dress' ? .16 : .06, hemY = H - .40 * k, w0 = rows(TORSO, y0)[0] * U;
    const secs = [{ y: hemY, rx: w0 + .19, rz: w0 * .9 + .18, cz: 0 }, { y: Y(y0) - .3 * k, rx: w0 + .14, rz: w0 * .9 + .13, cz: 0 }, { y: Y(y0) - .1, rx: w0 + .05, rz: w0 * .8 + .05, cz: 0 }, { y: Y(y0), rx: w0 + .012, rz: rows(TORSO, y0)[1] * U + .012, cz: rows(TORSO, y0)[2] * U }];
    skirtShell(secs, top === 'dress' ? 'top' : 'bottom', { tone: [0.82, 1.03] }, seg > 6 ? 12 : 6);
    if (top === 'dress' && !far) skirtShell([{ y: hemY - .012, rx: w0 + .19, rz: w0 * .9 + .18 }, { y: hemY + .02, rx: w0 + .192, rz: w0 * .9 + .183 }], 'accent', { tone: [0.85, 1] }, 12);
  }
  if (top === 'coat') {
    const secs = [{ y: H - .3 * k, rx: sh.hw * U + .105, rz: sh.zw * 1.3 * U + .11 }, { y: Y(-.16), rx: sh.hw * U + .07, rz: sh.zw * 1.3 * U + .07 }, { y: Y(-.02), rx: sh.hw * U + .03, rz: sh.zw * 1.34 * U + .03 }];
    skirtShell(secs, 'top', { tone: [0.8, 1.03] }, seg > 6 ? 12 : 6);
  }
  if (top === 'suit' || top === 'jacket' || top === 'shell') {   // jacket skirt: starts just outside the shell hem and flares
    const y0 = hemDy, b0 = torsoSecs(y0, y0, .011, looseTop)[0], secs = [{ y: b0.y + .012, rx: b0.rx + .004, rz: b0.rz + .004, cz: b0.cz }, { y: b0.y - .07 * U, rx: b0.rx + .03, rz: b0.rz + .036, cz: b0.cz }];
    add(loft(secs, { seg: seg > 7 ? 12 : 6 }), 'top', 0, { tone: [0.78, 1.0] });
  }

  // ---------------------------------------------------------------- outfit details (rider)
  if (!people && !far) {
    for (const e of O.extras || []) {
      if (e === 'stripe') { add(loft(torsoSecs(.29, .37, 0.016, false), { seg }), 'accent', splitTorso ? 7 : 0, { tone: [0.92, 1.02] });
        add(place(ellipsoid(.075 * U, .035 * U, .02 * U, { seg: 8, rings: 3 }), { y: Y(.06), z: -(sh.zw * 1.1 * U + .008) }), 'accent', splitTorso ? 7 : 0, { tone: [0.85, 1] }); }
      else if (e === 'hood') {
        add(place(ellipsoid(.115 * U, .06 * U, .085 * U, { seg: 10, rings: 5 }), { y: Y(.575), z: -.05 * U }), 'top', 7, { tone: [0.72, 1.0] });
        add(place(ellipsoid(.105 * U, .05 * U, .015 * U, { seg: 8, rings: 3 }), { y: Y(.08), z: sh.zw * U + .01 * U }), 'top', 7, { tone: [0.7, 0.94] });
        for (const s of [-1, 1]) add(tube([[s * .03 * U, Y(.52), sh.zc * U * .78 + .01], [s * .035 * U, Y(.42), sh.zc * U + .012], [s * .036 * U, Y(.33), sh.zc * U + .008]], .0045, { seg: 4 }), 'fixed', 7, { hex: '#e8e4d8', tone: [1, 1] });
      } else if (e === 'checks') {
        for (const d of [.08, .2, .32, .44]) add(loft(torsoSecs(d, d + .03, 0.0135, looseTop), { seg }), 'accent', splitTorso ? 7 : 0, { tone: [0.85, 1] });
        for (const s of [-1, 1]) { for (const d of [.1, .2, .32]) armLayer(s, 'accent', d, d + .03, 0.0115, { tone: [0.85, 1] }); }
      } else if (e === 'tie') {
        add(tube([[0, Y(.53), sh.zc * U * .8 + .014], [0, Y(.45), sh.zc * U + .016], [0, Y(.3), sh.zc * U * .98 + .02], [0, Y(.16), sh.zc * U * .9 + .016]], [.011, .0125, .017, .006], { seg: 4, flat: .35 }), 'accent', 7, { tone: [0.85, 1.05] });
        add(place(ellipsoid(.024, .018, .015, { seg: 6, rings: 3 }), { y: Y(.53), z: sh.zc * U * .8 + .018 }), 'accent', 7, { tone: [0.9, 1.05] });
        for (const s of [-1, 1]) add(tube([[s * .07 * U, Y(.5), sh.zc * U * .8 + .014], [s * .045 * U, Y(.4), sh.zc * U + .016], [s * .02 * U, Y(.27), sh.zc * U + .017]], .012, { seg: 4, flat: .3 }), 'top', 7, { tone: [0.6, 0.85] });
      } else if (e === 'vest') {
        add(loft(torsoSecs(.02, .47, 0.024, looseTop), { seg }), 'accent', splitTorso ? 7 : 0, { tone: [0.86, 1.04] });
        for (const d of [.16, .3]) add(loft(torsoSecs(d, d + .03, 0.0265, looseTop), { seg }), 'fixed', splitTorso ? 7 : 0, { hex: '#e9f0cc', tone: [0.95, 1.02] });
      } else if (e === 'scarf') {
        add(loft([{ y: Y(.5), rx: sh.neck * U + .038, rz: sh.neck * U + .04, cz: .012 }, { y: Y(.57), rx: sh.neck * U + .038, rz: sh.neck * U + .04, cz: .012 }, { y: Y(.62), rx: sh.neck * U + .024, rz: sh.neck * U + .028, cz: .012 }], { seg: 10, capBot: .012, capTop: .012 }), 'accent', 7, { tone: [0.8, 1.05] });
        add(tube([[.04, Y(.52), sh.zc * U * .8 + .03], [.05, Y(.4), sh.zc * U + .03], [.045, Y(.28), sh.zc * U + .026]], [.026, .026, .02], { seg: 5, flat: .35 }), 'accent', 7, { tone: [0.7, 1] });
      } else if (e === 'pocket') {
        add(place(ellipsoid(.05 * U, .045 * U, .012, { seg: 8, rings: 3 }), { x: sh.ar * 2.4, y: Y(.32), z: sh.zc * U + .006 }), 'top', 7, { tone: [0.7, 0.95] });
      } else if (e === 'elbowpads') {
        for (const s of [-1, 1]) add(place(ellipsoid(ar * 1.15, ar * .9, ar * 1.0, { seg: 7, rings: 3 }), { x: s * armX, y: shY - .27 * U, z: ar * .35 }), 'fixed', s < 0 ? 13 : 14, { hex: '#2a2c30', tone: [0.9, 1.1] });
      } else if (e === 'straps') {
        for (const s of [-1, 1]) add(tube([[s * ch * .55 * U, Y(.47), sh.zc * U * .85], [s * ch * .5 * U, Y(.53), sh.zc * U * .35], [s * (ch * .78) * U, Y(.53), -.02]], .009, { seg: 4, flat: .5 }), 'top', 7, { tone: [0.9, 1.05] });
      }
    }
  }
  return { parts: P, piv, seg, sh, k, U, H, fem, Y, torsoSecs, armSecs, legSecs, THIGH, SHIN, knee, ankle, armX, legX, shortsEnd };
}

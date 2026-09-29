// Pose overrides for the procedural rider (kit.js makeRider userData: hips torso head legL legR armL armR; model faces local -Z, +x rotation of a limb swings it forward).
// All poses are applied AFTER player.setPose() (which runs the walk animation), so they win for that frame; reset() restores the neutral walk transforms.
const RIDER_SCALE = 0.93;

export function walkRig(player) {
  const rig = player.rigs && player.rigs.walk; if (!rig || !rig.rider) return null;
  return rig;
}
function parts(player) { const r = walkRig(player); return r ? { rig: r, rider: r.rider, U: r.rider.userData } : null; }

export function resetPose(player) {
  const p = parts(player); if (!p) return;
  const { rider, U } = p;
  rider.rotation.set(0, 0, 0); rider.position.set(0, 0, 0); rider.scale.setScalar(RIDER_SCALE);
  U.torso.rotation.set(0, 0, 0); U.head.rotation.set(0, 0, 0);
  for (const k of ['legL', 'legR', 'armL', 'armR']) U[k].rotation.set(0, 0, 0);
  U.hips.position.y = 0.845;
  if (player.group) { player.group.rotation.x = 0; player.group.rotation.z = 0; }
}

// seated: hips on the seat surface (seatY metres above the origin), thighs forward, hands on knees
export function poseSit(player, seatY = 0.5) {
  const p = parts(player); if (!p) return;
  const { rider, U } = p;
  rider.rotation.set(0, 0, 0); rider.position.set(0, 0, 0);
  U.hips.position.y = seatY / RIDER_SCALE + 0.09;
  U.torso.rotation.set(-0.06, 0, 0); U.head.rotation.set(0.04, 0, 0);
  U.legL.rotation.set(1.42, 0, 0.05); U.legR.rotation.set(1.42, 0, -0.05);
  U.armL.rotation.set(0.75, 0, 0.08); U.armR.rotation.set(0.75, 0, -0.08);
}

// lying on the back in a hammock: origin at the cloth centre, head toward local +Z
export function poseLie(player, t = 0) {
  const p = parts(player); if (!p) return;
  const { rider, U } = p;
  rider.rotation.set(Math.PI / 2, 0, 0); rider.position.set(0, 0.26 + Math.sin(t * 0.9) * 0.012, -0.86);
  U.hips.position.y = 0.845;
  U.torso.rotation.set(0.04, 0, 0); U.head.rotation.set(0.1, 0, 0.12);
  U.legL.rotation.set(0.05, 0, 0.05); U.legR.rotation.set(0.05, 0, -0.05);
  U.armL.rotation.set(0.3, 0, -0.5); U.armR.rotation.set(0.3, 0, 0.5);
}

// swimming. speed>0.2: front crawl (torso pitched forward, arms wheel over, legs flutter); idle: upright tread with sculling arms.
// dive: 0..1 = body pitched steeply down. Origin is placed by the caller; the hips are lifted so the shoulders sit at the water line.
export function poseSwim(player, t, speed, dive = 0) {
  const p = parts(player); if (!p) return;
  const { rider, U } = p;
  rider.rotation.set(0, 0, 0); rider.position.set(0, 0, 0);
  const moving = speed > 0.2, w = t * (moving ? 5.2 : 2.4), pitch = moving ? -1.25 - dive * 0.35 : -0.05 - dive * 1.3;
  U.hips.position.y = 0.845;
  U.torso.rotation.set(pitch, 0, 0); U.head.rotation.set(moving ? 0.9 : 0, 0, 0);
  if (moving) {
    U.armL.rotation.set(-Math.PI * 0.35 + ((w) % (Math.PI * 2)) * 0.95, 0, 0.1); U.armR.rotation.set(-Math.PI * 0.35 + ((w + Math.PI) % (Math.PI * 2)) * 0.95, 0, -0.1);
    U.legL.rotation.set(-0.15 + Math.sin(w * 2) * 0.35, 0, 0); U.legR.rotation.set(-0.15 - Math.sin(w * 2) * 0.35, 0, 0);
  } else {
    U.armL.rotation.set(0.5 + Math.sin(w) * 0.35, 0, 0.9 + Math.cos(w) * 0.2); U.armR.rotation.set(0.5 - Math.sin(w) * 0.35, 0, -0.9 - Math.cos(w) * 0.2);
    U.legL.rotation.set(-0.35 + Math.sin(w * 1.3) * 0.25, 0, 0); U.legR.rotation.set(-0.15 - Math.sin(w * 1.3) * 0.25, 0, 0);
  }
}

// climbing out: arms reach up to the ledge, then push
export function poseClimb(player, u) {
  const p = parts(player); if (!p) return;
  const { rider, U } = p;
  rider.rotation.set(0, 0, 0); rider.position.set(0, 0, 0);
  U.hips.position.y = 0.845; U.torso.rotation.set(-0.3 - u * 0.2, 0, 0); U.head.rotation.set(-0.2, 0, 0);
  U.armL.rotation.set(2.6 - u * 1.2, 0, 0.2); U.armR.rotation.set(2.6 - u * 1.2, 0, -0.2);
  U.legL.rotation.set(0.6 * u, 0, 0); U.legR.rotation.set(-0.2, 0, 0);
}

// paraglider harness: seated back in the harness, arms up on the brake toggles; bank leans the pilot
export function poseGlide(player, bank = 0, brakeL = 0, brakeR = 0) {
  const p = parts(player); if (!p) return;
  const { rider, U } = p;
  rider.rotation.set(0, 0, 0); rider.position.set(0, -0.78, 0);   // seated in the harness: hips just above the origin
  U.hips.position.y = 0.95; U.torso.rotation.set(0.22, 0, bank * 0.12); U.head.rotation.set(-0.15, 0, 0);
  U.legL.rotation.set(1.25, 0, 0.06); U.legR.rotation.set(1.15, 0, -0.06);
  U.armL.rotation.set(2.75 - brakeL * 0.7, 0, 0.32); U.armR.rotation.set(2.75 - brakeR * 0.7, 0, -0.32);
}

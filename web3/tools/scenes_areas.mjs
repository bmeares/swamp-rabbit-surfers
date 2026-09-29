// scene list for shots_areas.mjs: each scene positions the rider + a free camera at real coordinates and takes shots.
export default {
  async airport_apron({ b, go, shot, ev }) {
    await go('airport', 4600, -20, 0);
    await ev(`look(4590, 60, 9, 0, 4560, -60, 3)`); await shot('airport_apron_south');
    await ev(`look(4680, -150, 12, 0, 4600, -60, 3)`); await shot('airport_apron_east');
    await ev(`look(4700, -140, 25, 0, 4645, -215, 8)`); await shot('airport_terminal');
  },
  async airport_runway({ b, go, shot, ev }) {
    await go('airport', 4807, 500, Math.PI);
    await ev(`look(4807, 520, 5, 0, 4816, 200, 2)`); await shot('airport_runway_south');
    await ev(`look(4822, -180, 4, 0, 4822, -600, 1)`); await shot('airport_crossing');
  },
  async zoo({ b, go, shot, ev }) {
    await go('zoo', 1180, -12, 0);
    await ev(`view(1180, -22, 16, 0, 12, 2)`); await shot('zoo_gate');
    await ev(`view(1310, -196, 40, 15, 22, 3)`); await shot('zoo_africa');
    await ev(`view(1312, -196, 16, 200, 14, 3)`); await shot('zoo_giraffe_close');
    await ev(`view(1368, -244, 30, 0, 20, 2)`); await shot('zoo_asia');
    await ev(`view(1190, -210, 30, 100, 18, 1)`); await shot('zoo_lagoon');
    await ev(`view(1245, -130, 220, 200, 32, 0)`); await shot('zoo_aerial');
    await ev(`view(1148, -177, 34, 15, 16, 2)`); await shot('zoo_ektopia');
  },
  async unity({ b, go, shot, ev }) {
    await go('unity', -1074, -750, 0);
    await ev(`view(-1074, -769, 40, 90, 34, 1)`); await shot('unity_playground'); await ev(`view(-1074, -769, 26, 300, 20, 2)`); await shot('unity_playground2');
    await ev(`view(-1034, -769, 42, 140, 24, 1)`); await shot('unity_splash');
    await ev(`view(-1130, -607, 46, 20, 16, 8)`); await shot('unity_honor');
    await ev(`view(-1034, -645, 46, 340, 18, 3)`); await shot('unity_auro');
    await ev(`view(-1100, -700, 320, 250, 32, 0)`); await shot('unity_aerial');
  },
  async paris({ b, go, shot, ev }) {
    await go('paris_sp', 2945, -9100, 0);
    await ev(`(() => { const l = S.areas.get('paris_sp').lake; view(l.cx, l.cz, 260, 210, 24, 0); })()`); await shot('paris_lake_aerial');
    await ev(`(() => { const l = S.areas.get('paris_sp').lake; view(l.cx, l.cz, 120, 260, 12, 0); })()`); await shot('paris_lake');
    await go('paris_fire', 700, -11050, 0);
    await ev(`view(704, -11140, 30, 200, 16, 5)`); await shot('paris_firetower');
    await ev(`view(704, -11140, 150, 220, 22, 4)`); await shot('paris_summit');
  },
  async furman({ b, go, shot, ev }) {
    await go('furman', -3545, -9110, 0);
    await ev(`view(-3545, -9159, 46, 250, 16, 14)`); await shot('furman_tower');
    await ev(`view(-3575, -9150, 220, 240, 26, 0)`); await shot('furman_aerial');
    await ev(`(() => { const l = S.areas.get('furman').lake; view(l.cx, l.cz, 100, 90, 12, 0); })()`); await shot('furman_lake');
  },
  async travelers({ b, go, shot, ev }) {
    await go('tr_main', -3800, -13440, 0);
    await ev(`view(-3780, -13450, 60, 320, 14, 3)`); await shot('tr_main_a');
    await ev(`view(-3740, -13400, 200, 300, 28, 0)`); await shot('tr_main_aerial');
    await ev(`view(-3690, -13365, 40, 40, 8, 3)`); await shot('tr_main_street');
    await go('tr_park', -3857, -12080, 0);
    await ev(`view(-3857, -12125, 40, 170, 14, 3)`); await shot('tr_depot');
    await ev(`view(-3857, -12085, 170, 200, 30, 0)`); await shot('tr_park_aerial');
  },
  async vista({ b, go, shot, ev }) {
    await ev(`tp(0, 92, 0)`); await b.sleep(2500); await ev(`view(0, 92, 8, 0, 6, 6)`); await shot('vista_falls_north', 1500);
    await ev(`cam(0, gy(0,92)+3, 92, 0, gy(0,92)+70, -1500)`); await shot('vista_falls_north_up', 1500);
    await go('tr_main', -3800, -13440, 0); await ev(`cam(-3800, gy(-3800,-13440)+3, -13440, -3600, gy(-3800,-13440)+90, -16000)`); await shot('vista_from_tr_north', 4500);
    await ev(`cam(-3800, gy(-3800,-13440)+3, -13440, 2000, gy(-3800,-13440)+90, -9000)`); await shot('vista_from_tr_east', 1500);
  },
};

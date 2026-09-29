// Sky dome + sun / moon light + fog, driven by the Godot LOOK palette (env/solar.js). One fragment shader draws the three-stop gradient, sunset glow,
// sun disk, moon with phase, stars + a faint Milky Way, a lit cloud deck and cirrus. env/index.js owns the clock and weather and calls update().
import * as THREE from 'three';
import { lookAt, solar, dirVec, smooth, moonPhase, SEASON_SKY, FOG_TINT, HAZE, COVER, CIRRUS, SUN_WARM, SUN_HIGH, MOON_COLOR } from './env/solar.js';

const SRGB = THREE.SRGBColorSpace;
const mul3 = (a, b) => [a[0] * b[0], a[1] * b[1], a[2] * b[2]];
const mix3 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const sc3 = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const clamp01 = (x) => Math.min(1, Math.max(0, x));

const FRAG = `varying vec3 vD;
uniform vec3 uZen, uBand, uHor, uGround, uGlow, uSunDir, uMoonDir, uSunCol, uCLit, uCDark;
uniform float uGlowE, uStars, uSunDisk, uCover, uCirrus, uTime, uPhase, uFlash, uOC, uMoonUp, uMoonLit;
uniform mat3 uStarRot;
float h31(vec3 p){ p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float h21(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
  return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p){ float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * vn(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; } return s; }
float fbm3(vec2 p){ float a = 0.5, s = 0.0; for (int i = 0; i < 3; i++) { s += a * vn(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; } return s; }
void main(){
  vec3 d = normalize(vD);
  float y = d.y, ay = max(y, 0.0);
  vec3 c = mix(uHor, uBand, smoothstep(0.0, 0.26, ay));
  c = mix(c, uZen, smoothstep(0.14, 0.92, ay));
  float s = max(dot(d, uSunDir), 0.0);
  float az = max(dot(normalize(d.xz + 1e-4), normalize(uSunDir.xz + 1e-4)), 0.0);
  c += uGlow * uGlowE * ((pow(s, 4.0) * 0.22 + pow(s, 40.0) * 0.5) * (0.4 + 0.6 * pow(1.0 - ay, 3.0)) + 0.3 * pow(az, 3.0) * exp(-ay * 8.0));
  float sdk = smoothstep(0.99972, 0.99990, dot(d, uSunDir));
  c = mix(c, uSunCol * 1.5, sdk * uSunDisk);
  c += uSunCol * pow(s, 900.0) * 0.6 * uSunDisk;
  float cloudA = 0.0;
  if (y > 0.0) {
    // stars (twinkling points on two grids) and a faint Milky Way, hidden by cloud and by the horizon haze
    if (uStars > 0.001) {
      vec3 sd = uStarRot * d;
      float st = 0.0;
      for (int l = 0; l < 2; l++) {
        float sc = l == 0 ? 230.0 : 90.0, th = l == 0 ? 0.985 : 0.9945;
        vec3 g = sd * sc, gi = floor(g), f = fract(g) - 0.5;
        float r = h31(gi);
        vec3 o = (vec3(h31(gi + 7.0), h31(gi + 13.0), h31(gi + 19.0)) - 0.5) * 0.6;
        float dd = length(f - o);
        st += step(th, r) * exp(-dd * dd * (l == 0 ? 42.0 : 24.0)) * (0.5 + 0.5 * fract(r * 91.7)) * (0.75 + 0.25 * sin(uTime * (1.5 + r * 3.0) + r * 60.0)) * (l == 0 ? 1.15 : 2.2);
      }
      float mw = exp(-pow(dot(sd, normalize(vec3(0.35, 0.78, 0.52))) * 3.4, 2.0)) * (0.35 + 0.65 * fbm3(sd.xz * 6.0 + sd.y * 4.0));
      vec3 sc = vec3(0.9, 0.93, 1.0) * st + vec3(0.42, 0.5, 0.75) * mw * 0.16;
      c += sc * uStars * smoothstep(0.0, 0.2, y);
    }
    // moon: a disk with maria, a terminator by phase, a soft halo
    float md = dot(d, uMoonDir);
    if (md > 0.93 && uMoonUp > 0.0) {
      vec3 mu = normalize(cross(vec3(0.0, 1.0, 0.0), uMoonDir)), mv = cross(uMoonDir, mu);
      vec2 q = vec2(dot(d, mu), dot(d, mv)) / 0.03;
      float r2 = dot(q, q);
      float halo = (pow(max(md, 0.0), 300.0) * 0.3 + pow(max(md, 0.0), 70.0) * 0.06) * uMoonLit;
      vec3 mc = vec3(0.7, 0.78, 1.0) * halo;
      if (md > 0.999 && r2 < 1.0) {
        vec3 nr = vec3(q, sqrt(1.0 - r2));
        float ph = uPhase * 6.2831853;
        float lit = smoothstep(-0.04, 0.08, dot(nr, normalize(vec3(sin(ph), 0.0, -cos(ph)))));
        float mar = fbm(q * 2.6 + 3.0), cr = vn(q * 9.0);
        vec3 alb = vec3(0.93, 0.92, 0.86) * mix(0.55, 1.0, smoothstep(0.38, 0.62, mar)) * (0.92 + 0.14 * cr);
        vec3 disk = alb * (lit * 1.05 + 0.05);
        mc = mix(mc, disk, smoothstep(1.0, 0.93, r2));
      }
      c += mc * uMoonUp * (1.0 - 0.9 * uOC);
    }
    // cloud deck: fbm on a plane, shaded by density toward the sun, sinking into the haze at the horizon
    vec2 p = d.xz / (y + 0.14) * 0.85 + vec2(uTime * 0.0045, uTime * 0.0018);
    float dens = fbm(p);
    float th = mix(0.68, 0.27, uCover);
    float a = smoothstep(th, th + 0.17, dens);
    if (a > 0.002) {
      float d2 = fbm3(p + normalize(uSunDir.xz + 1e-4) * 0.09);
      float sh = clamp(0.62 - (d2 - dens) * 4.0 + (dens - th) * 0.6, 0.0, 1.0);
      vec3 cc = mix(uCDark, uCLit, sh);
      cc += uGlow * uGlowE * pow(s, 6.0) * 0.45 * (1.0 - a * 0.4);
      a *= smoothstep(0.0, 0.14, y) * 0.96;
      c = mix(c, cc, a); cloudA = a;
    }
    float ci = fbm3(vec2(d.x, d.z) / (y + 0.3) * vec2(0.5, 1.7) + 4.0 + uTime * 0.002);
    float ca = smoothstep(0.5, 0.85, ci) * uCirrus * 0.42 * smoothstep(0.05, 0.3, y) * (1.0 - cloudA);
    c = mix(c, mix(uCLit, vec3(1.0), 0.35), ca);
    c += vec3(0.5, 0.55, 0.75) * uFlash * 0.16 * (0.4 + cloudA);
  }
  if (y < 0.0) c = mix(c, uGround, clamp(-y * 6.0, 0.0, 1.0));
  gl_FragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}`;

export class Sky {
  constructor(scene, renderer, uNight) {
    this.scene = scene; this.night = uNight; this.renderer = renderer;
    const V3 = () => ({ value: new THREE.Color() });
    this.uniforms = {
      uZen: V3(), uBand: V3(), uHor: V3(), uGround: V3(), uGlow: V3(), uSunCol: V3(), uCLit: V3(), uCDark: V3(),
      uSunDir: { value: new THREE.Vector3(0, 1, 0) }, uMoonDir: { value: new THREE.Vector3(0, 1, 0) },
      uGlowE: { value: 0 }, uStars: { value: 0 }, uSunDisk: { value: 1 }, uCover: { value: 0.4 }, uCirrus: { value: 0.3 }, uTime: { value: 0 },
      uPhase: { value: 0.5 }, uFlash: { value: 0 }, uOC: { value: 0 }, uMoonUp: { value: 0 }, uMoonLit: { value: 1 }, uStarRot: { value: new THREE.Matrix3() },
    };
    // raw sRGB values go straight to the framebuffer here (no colorspace chunk), like the Godot sky stops
    this.mesh = new THREE.Mesh(new THREE.SphereGeometry(1000, 32, 16), new THREE.ShaderMaterial({
      uniforms: this.uniforms, side: THREE.BackSide, depthWrite: false, fog: false,
      vertexShader: 'varying vec3 vD; void main(){ vD = position; vec4 p = projectionMatrix * modelViewMatrix * vec4(position,1.); gl_Position = p.xyww; }',
      fragmentShader: FRAG,
    }));
    this.mesh.renderOrder = -10; this.mesh.frustumCulled = false;
    scene.add(this.mesh);
    this.sun = new THREE.DirectionalLight(0xffffff, 3);
    this.sun.castShadow = true;
    const sc = this.sun.shadow.camera; sc.left = sc.bottom = -56; sc.right = sc.top = 56; sc.near = 1; sc.far = 400;
    this.sun.shadow.mapSize.set(2048, 2048);
    this.sun.shadow.bias = -0.0005; this.sun.shadow.normalBias = 0.45;
    scene.add(this.sun); scene.add(this.sun.target);
    this.hemi = new THREE.HemisphereLight(0xbfd8ff, 0x6a6a50, 1.2);
    scene.add(this.hemi);
    scene.fog = new THREE.Fog(0xaec8e0, 120, 780);
    this._flashC = new THREE.Color(0.85, 0.9, 1); this.hour = 10; this.look = {}; this.state = { e: 0, day: 1, night: 0 };
    this._sd = [0, 0, 0]; this._md = [0, 0, 0]; this._v = new THREE.Vector3(); this._w = new THREE.Vector3(); this._m = new THREE.Matrix4();
    // API kept for older callers: sky.mesh follows the camera (main.js sets it)
  }
  // p: { hour, day, season, center, oc (overcast 0..1), snow, fog (multiplier), flash, flashAz, time, camera }
  update(p) {
    const { hour, day, season, center } = p, oc = p.oc || 0, sn = p.snow || 0;
    this.hour = hour;
    const [e, az] = solar(hour, season), sd = dirVec(e, az, this._sd);
    const L = lookAt(e, this.look), ph = moonPhase(day), illum = 0.5 - 0.5 * Math.cos(ph * Math.PI * 2);
    const md = dirVec(0, 0, this._md); { const s = [-sd[0], -sd[1], -sd[2]]; s[1] = Math.max(s[1], 0.25); const n = Math.hypot(...s); md[0] = s[0] / n; md[1] = s[1] / n; md[2] = s[2] / n; }
    const night = clamp01((2 - e) / 6), dayK = smooth(-0.05, 0.25, Math.sin(e * Math.PI / 180));
    // overcast: the gradient flattens to a soft grey (lighter with snow), the deck closes
    const cl = L.cLit, lit = 0.2126 * cl[0] + 0.7152 * cl[1] + 0.0722 * cl[2];
    const grey = sc3(mix3([0.62, 0.65, 0.7], [0.78, 0.8, 0.84], sn), lit * 0.95);
    const gk = clamp01(oc * 0.85 + sn * 0.4);
    const ss = SEASON_SKY[season];
    const zen = mix3(mul3(L.zenith, ss[0]), sc3(grey, 0.92), gk);
    const bnd = mix3(mul3(L.band, mix3(ss[0], ss[1], 0.5)), sc3(grey, 0.97), gk);
    const hor = mix3(mul3(L.horizon, ss[1]), sc3(grey, 1.02), gk);
    const u = this.uniforms, S = (c, v) => c.value.setRGB(v[0], v[1], v[2]);
    S(u.uZen, zen); S(u.uBand, bnd); S(u.uHor, hor);
    S(u.uGround, mix3(L.horizon, [0.3, 0.3, 0.28], 0.6)); S(u.uGlow, L.glow);
    const soft = clamp01(oc * 0.7 + sn * 0.3);
    S(u.uCLit, mix3(L.cLit, sc3(grey, 1.06), soft)); S(u.uCDark, mix3(L.cDark, sc3(grey, 0.72 + 0.14 * sn), soft));
    const sunCol = mix3(SUN_WARM, SUN_HIGH, clamp01((e - 8) / 25));
    S(u.uSunCol, sunCol);
    u.uSunDir.value.set(sd[0], sd[1], sd[2]); u.uMoonDir.value.set(md[0], md[1], md[2]);
    u.uGlowE.value = L.glowE * (1 - 0.8 * oc); u.uStars.value = clamp01((-6 - e) / 6) * (1 - oc);
    u.uSunDisk.value = clamp01((e + 0.8) / 2) * (1 - oc);
    u.uCover.value = Math.min(1, (COVER[season] + (0.97 - COVER[season]) * oc) + 0.5 * sn); u.uCirrus.value = CIRRUS[season] * (1 - oc);
    u.uPhase.value = ph; u.uMoonUp.value = clamp01((-1 - e) / 4); u.uMoonLit.value = 0.25 + 0.75 * illum;
    u.uFlash.value = p.flash > 0 ? Math.min(1.5, p.flash) : 0; u.uTime.value = p.time || 0;
    // star dome turns with the clock and the night: rotate about a tilted axis
    this._m.makeRotationAxis(this._v.set(0.34, 0.86, -0.38).normalize(), -(hour / 24 + day * 0.0027) * Math.PI * 2);
    u.uStarRot.value.setFromMatrix4(this._m);
    // fog takes the horizon colour (distance melts into the sky); density from the season haze and the weather
    const fogK = HAZE[season] / 0.0003 * (p.fog || 1) * (1 + 0.6 * oc), ft = FOG_TINT[season];
    this.scene.fog.color.setRGB(...mul3(mix3(hor, bnd, 0.15), ft), SRGB);
    this.scene.fog.near = 120 / fogK; this.scene.fog.far = 780 / fogK;
    this.scene.background = null;
    this.night.value = night;
    // lights: the sun (warm at the horizon), then the moon for the shadows once the sun is gone; one shadow light either way
    const sunUp = smooth(-0.02, 0.18, sd[1]), moonUp = clamp01((-2 - e) / 6);
    const toSun = this._v.set(sd[0], sd[1], sd[2]), toMoon = this._w.set(md[0], md[1], md[2]);
    const useSun = e > -1.5;
    this.sun.position.copy(center).addScaledVector(useSun ? toSun : toMoon, 200);
    this.sun.target.position.copy(center);
    this.sun.shadow.normalBias = 0.45 + 1.1 * (1 - clamp01(Math.max(sd[1], 0) / 0.4));   // low sun rakes the ground: push the shadow lookup off the surface
    if (useSun) {
      this.sun.color.setRGB(sunCol[0], sunCol[1], sunCol[2], SRGB);
      this.sun.intensity = (0.25 + sunUp * 2.9) * (1 - 0.65 * oc) + 0.0;
    } else {
      this.sun.color.setRGB(MOON_COLOR[0], MOON_COLOR[1], MOON_COLOR[2], SRGB);
      this.sun.intensity = (0.2 + 0.32 * illum * moonUp + 0.08) * (1 - 0.6 * oc);
    }
    // ambient: Godot's palette lifted half-way to white (the web build has no exposure stage), brighter by day, dark blue at night
    const amb = mix3(L.amb, [1, 1, 1], 0.5), ak = clamp01((L.ambE - 0.17) / 0.33);
    const ambG = mix3(amb, grey, oc * 0.5);
    this.hemi.color.setRGB(ambG[0], ambG[1], ambG[2], SRGB);
    this.hemi.intensity = (0.38 + 1.15 * ak) * (1 + 0.15 * oc);
    const g0 = [0.06, 0.06, 0.07], g1 = [0.42, 0.4, 0.3], gg = mix3(g0, g1, dayK);
    this.hemi.groundColor.setRGB(gg[0], gg[1], gg[2]);
    // thunderstorm flash: the sky flashes (shader) and the key + ambient light jump for a moment
    if (p.flash > 0) { const f = Math.min(2.5, p.flash); this.sun.intensity += 1.6 * f; this.sun.color.lerp(this._flashC, 0.6); this.hemi.intensity += 0.9 * f; }
    this.mesh.position.copy(p.camera ? p.camera.position : center);
    this.state.e = e; this.state.day = dayK; this.state.night = night; this.state.az = az; this.state.hor = hor;
    return this.state;
  }
}

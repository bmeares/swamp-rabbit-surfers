// Rain and snow: one instanced mesh of camera-facing streaks, positions computed in the vertex shader (no CPU per drop). Drops wrap in a box round the
// camera, fall in world space, lean with the wind, thin out with the amount and fade with distance so only the nearest ~12 m read (weather.gd _fx).
import * as THREE from 'three';

const VS = `attribute vec4 aSeed; uniform vec3 uCam; uniform float uTime, uAmt, uBox, uH, uSpeed, uLen, uWidth, uSnow; uniform vec2 uLean;
varying float vDist, vT, vOn; varying vec2 vQ;
void main(){
  vQ = position.xy;
  vOn = step(aSeed.w, uAmt);
  float spd = uSpeed * (0.85 + 0.3 * fract(aSeed.w * 7.31));
  float t = uTime;
  vec2 lean = uLean * (uSnow > 0.5 ? 1.0 : 0.6);
  vec2 xz = aSeed.xy * 2.0 * uBox + lean * t + (uSnow > 0.5 ? vec2(sin(t * 0.9 + aSeed.z * 40.0), cos(t * 0.7 + aSeed.w * 50.0)) * 0.7 : vec2(0.0));
  xz = mod(xz - uCam.xz, 2.0 * uBox) - uBox + uCam.xz;
  float y = mod(aSeed.z * uH - spd * t - uCam.y, uH) - uH * 0.3 + uCam.y;
  vec3 p0 = vec3(xz.x, y, xz.y);
  vec3 vel = normalize(vec3(uLean.x, -spd, uLean.y));
  vec3 p1 = p0 - vel * uLen;
  vec4 m0 = viewMatrix * vec4(p0, 1.0), m1 = viewMatrix * vec4(p1, 1.0);
  vec3 dv = m1.xyz - m0.xyz; float dl = length(dv);
  vec3 dn = dl > 1e-4 ? dv / dl : vec3(0.0, 1.0, 0.0);
  vec3 side = cross(dn, normalize(m0.xyz)); float sl = length(side); side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
  vec4 mv = position.y > 0.0 ? m1 : m0;
  mv.xyz += side * position.x * uWidth;
  vDist = length(m0.xyz); vT = position.y * 0.5 + 0.5;
  gl_Position = projectionMatrix * mv;
  if (vOn < 0.5) gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
}`;
const FS = `varying float vDist, vT, vOn; varying vec2 vQ; uniform vec3 uCol; uniform float uAlpha, uFadeA, uFadeB;
void main(){
  float body = 1.0 - smoothstep(0.3, 1.0, length(vec2(vQ.x, vQ.y * 0.85)));
  float a = body * uAlpha * smoothstep(1.0, 3.2, vDist) * (1.0 - smoothstep(uFadeA, uFadeB, vDist)) * (0.25 + 0.75 * vT);
  gl_FragColor = vec4(uCol, a);
}`;
export class Precip {
  constructor(scene, n = 3400) {
    const g = new THREE.InstancedBufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0], 3)); g.setIndex([0, 1, 2, 0, 2, 3]);
    const seed = new Float32Array(n * 4); let a = 12345; const r = () => (a = (a * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < n * 4; i++) seed[i] = r();
    g.setAttribute('aSeed', new THREE.InstancedBufferAttribute(seed, 4)); g.instanceCount = n;
    this.u = { uCam: { value: new THREE.Vector3() }, uTime: { value: 0 }, uAmt: { value: 0 }, uBox: { value: 14 }, uH: { value: 26 }, uSpeed: { value: 18 }, uLen: { value: 0.6 }, uWidth: { value: 0.012 },
      uSnow: { value: 0 }, uLean: { value: new THREE.Vector2() }, uCol: { value: new THREE.Color(0.78, 0.82, 0.9) }, uAlpha: { value: 0.35 }, uFadeA: { value: 6 }, uFadeB: { value: 15 } };
    this.mesh = new THREE.Mesh(g, new THREE.ShaderMaterial({ uniforms: this.u, vertexShader: VS, fragmentShader: FS, transparent: true, depthWrite: false, fog: false, side: THREE.DoubleSide }));
    this.mesh.frustumCulled = false; this.mesh.renderOrder = 50; this.mesh.visible = false; scene.add(this.mesh);
  }
  // rain / snow 0..1, wind 0..1.6, light: 0..1 brightness of the scene (streak colour follows it)
  update(cam, time, rain, snow, wind, light, storm) {
    const on = Math.max(rain, snow) > 0.02; this.mesh.visible = on; if (!on) return;
    const u = this.u; u.uCam.value.copy(cam); u.uTime.value = time; const isSnow = snow > rain;
    u.uSnow.value = isSnow ? 1 : 0; u.uAmt.value = isSnow ? snow : rain;
    if (isSnow) { u.uSpeed.value = 1.5; u.uLen.value = 0.05; u.uWidth.value = 0.03; u.uBox.value = 10; u.uH.value = 14; u.uAlpha.value = 0.85; u.uFadeA.value = 5; u.uFadeB.value = 11; u.uLean.value.set(0.6 * wind, 0.3 * wind); }
    else { u.uSpeed.value = storm ? 25 : 18; u.uLen.value = storm ? 0.85 : 0.6; u.uWidth.value = storm ? 0.016 : 0.012; u.uBox.value = 14; u.uH.value = 26; u.uAlpha.value = storm ? 0.55 : 0.45; u.uFadeA.value = 6; u.uFadeB.value = 15; u.uLean.value.set(-1.5 * wind, -0.5 * wind); }
    const l = 0.14 + 0.86 * light; u.uCol.value.setRGB(0.78 * l, 0.82 * l, 0.9 * l);
  }
}

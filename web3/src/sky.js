import * as THREE from 'three';

const lerp3 = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);
const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };

export class Sky {
  constructor(scene, renderer, uniformsNight) {
    this.scene = scene; this.night = uniformsNight;
    this.uniforms = { uTop: { value: new THREE.Color() }, uHor: { value: new THREE.Color() }, uSun: { value: new THREE.Vector3(0, 1, 0) },
      uStars: { value: 0 }, uSunCol: { value: new THREE.Color() } };
    const mat = new THREE.ShaderMaterial({
      uniforms: this.uniforms, side: THREE.BackSide, depthWrite: false, fog: false,
      vertexShader: 'varying vec3 vD; void main(){ vD = position; vec4 p = projectionMatrix * modelViewMatrix * vec4(position,1.); gl_Position = p.xyww; }',
      fragmentShader: `varying vec3 vD; uniform vec3 uTop, uHor, uSun, uSunCol; uniform float uStars;
        float h(vec3 p){ return fract(sin(dot(p, vec3(12.9898,78.233,37.719))) * 43758.5453); }
        void main(){
          vec3 d = normalize(vD);
          float t = pow(clamp(d.y, 0.0, 1.0), 0.55);
          vec3 c = mix(uHor, uTop, t);
          float s = max(dot(d, uSun), 0.0);
          c += uSunCol * (pow(s, 600.0) * 3.0 + pow(s, 12.0) * 0.35);
          vec3 g = floor(d * 160.0);
          float st = step(0.9965, h(g)) * uStars * smoothstep(0.02, 0.3, d.y);
          c += vec3(st) * (0.6 + 0.4 * h(g + 3.0));
          if (d.y < 0.0) c = mix(uHor, uHor * 0.85, clamp(-d.y * 4.0, 0.0, 1.0));
          gl_FragColor = vec4(c, 1.0);
        }`
    });
    this.mesh = new THREE.Mesh(new THREE.SphereGeometry(1000, 24, 12), mat);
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
    this.hour = 10;
    // soft low-poly clouds on a big ring, lit by the sun
    this.clouds = new THREE.Group(); this.clouds.frustumCulled = false;
    const cm = new THREE.MeshLambertMaterial({ color: 0xffffff, fog: false, emissive: 0x556677, transparent: true, opacity: 0.94 });
    this.cloudMat = cm;
    let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 22; i++) {
      const a = rnd() * Math.PI * 2, r = 520 + rnd() * 380, y = 200 + rnd() * 140, g = new THREE.Group();
      const nb = 3 + Math.floor(rnd() * 3);
      for (let b = 0; b < nb; b++) {
        const m = new THREE.Mesh(new THREE.IcosahedronGeometry(1, 1), cm), sc = 34 + rnd() * 38;
        m.scale.set(sc * 1.5, sc * 0.55, sc); m.position.set((b - nb / 2) * 42 + rnd() * 16, rnd() * 10, (rnd() - 0.5) * 26); g.add(m);
      }
      g.position.set(Math.cos(a) * r, y, Math.sin(a) * r); g.rotation.y = rnd() * 3; this.clouds.add(g);
    }
    scene.add(this.clouds);
  }
  update(hour, center) {
    this.hour = hour;
    const ang = (hour - 6) / 24 * Math.PI * 2;      // 6h sunrise east, 12h zenith, 18h sunset west
    const sd = new THREE.Vector3(Math.cos(ang) * 0.9, Math.sin(ang), -0.42).normalize();
    const e = sd.y;
    const day = smooth(-0.05, 0.25, e), dusk = 1 - Math.abs(smooth(-0.12, 0.12, e) * 2 - 1);
    let top = lerp3([0.02, 0.035, 0.09], [0.22, 0.46, 0.85], day);
    let hor = lerp3([0.05, 0.08, 0.15], [0.68, 0.82, 0.93], day);
    top = lerp3(top, [0.28, 0.3, 0.55], dusk * 0.6);
    hor = lerp3(hor, [1.0, 0.55, 0.32], dusk * 0.85);
    this.uniforms.uTop.value.setRGB(...top); this.uniforms.uHor.value.setRGB(...hor);
    this.uniforms.uSun.value.copy(sd);
    this.uniforms.uSunCol.value.setRGB(1, 0.85 - dusk * 0.3, 0.6 - dusk * 0.3).multiplyScalar(e > -0.05 ? 1 : 0);
    this.uniforms.uStars.value = 1 - smooth(-0.1, 0.12, e);
    this.night.value = 1 - smooth(-0.08, 0.12, e);
    this.scene.fog.color.setRGB(...hor).multiplyScalar(0.98);
    this.scene.background = null;
    // lights
    const sunUp = smooth(-0.02, 0.18, e);
    const lightDir = e > -0.02 ? sd : new THREE.Vector3(-sd.x, -sd.y, sd.z).normalize();
    this.sun.position.copy(center).addScaledVector(lightDir, 200);
    this.sun.target.position.copy(center);
    this.sun.color.setRGB(1, 0.95 - dusk * 0.25, 0.88 - dusk * 0.4);
    this.sun.intensity = 0.25 + sunUp * 2.9;
    if (e <= -0.02) this.sun.color.setRGB(0.5, 0.6, 1.0);
    this.hemi.intensity = 0.28 + day * 1.1;
    this.hemi.color.setRGB(...lerp3([0.25, 0.3, 0.5], [0.72, 0.84, 1.0], day));
    this.hemi.groundColor.setRGB(...lerp3([0.06, 0.06, 0.07], [0.42, 0.4, 0.3], day));
    this.mesh.position.copy(center);
    this.clouds.position.set(center.x, 0, center.z); this.clouds.rotation.y = hour * 0.11;
    this.cloudMat.emissive.setRGB(0.36 * day + 0.03, 0.4 * day + 0.04, 0.46 * day + 0.07);
    this.cloudMat.color.setRGB(0.55 + 0.45 * day, 0.55 + 0.45 * day, 0.6 + 0.4 * day);
    return { day, e };
  }
}

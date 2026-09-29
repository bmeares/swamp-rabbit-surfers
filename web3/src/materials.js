import * as THREE from 'three';

export const U = { uNight: { value: 0 }, uTime: { value: 0 } };

function noiseTexture() {
  const c = document.createElement('canvas'); c.width = c.height = 128;
  const g = c.getContext('2d'), im = g.createImageData(128, 128);
  const val = (x, y) => { let s = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453; return s - Math.floor(s); };
  for (let y = 0; y < 128; y++) for (let x = 0; x < 128; x++) {
    // tileable value noise, 3 octaves
    let v = 0, a = 0.5;
    for (let o = 0; o < 3; o++) {
      const f = 4 << o, fx = x / 128 * f, fy = y / 128 * f, ix = Math.floor(fx), iy = Math.floor(fy), tx = fx - ix, ty = fy - iy;
      const h = (i, j) => val((i % f) + o * 17, (j % f) + o * 5);
      const a0 = h(ix, iy), b0 = h(ix + 1, iy), c0 = h(ix, iy + 1), d0 = h(ix + 1, iy + 1);
      v += a * ((a0 * (1 - tx) + b0 * tx) * (1 - ty) + (c0 * (1 - tx) + d0 * tx) * ty); a *= 0.5;
    }
    const k = (y * 128 + x) * 4, l = 150 + v * 105;
    im.data[k] = l * 0.85; im.data[k + 1] = l * 0.95; im.data[k + 2] = l; im.data[k + 3] = 255;
  }
  g.putImageData(im, 0, 0);
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

export function makeMaterials(atlasTex, aerialTex, splatTex, meta, gt) {
  atlasTex.wrapS = atlasTex.wrapT = THREE.ClampToEdgeWrapping;
  // Ground: the game's surface atlas per land-cover class (grass / mulch / dirt / rock from the Terrain3D control map), lit by the
  // aerial only as a low-frequency tint up close; the aerial fades in with distance (where surface detail is sub-pixel anyway).
  const terrain = new THREE.MeshLambertMaterial({ color: 0xffffff });
  const ae = meta.aerial, sp = meta.splat;
  terrain.onBeforeCompile = (sh) => {
    sh.uniforms.uAtlas = { value: atlasTex }; sh.uniforms.uAerial = { value: aerialTex }; sh.uniforms.uSplat = { value: splatTex };
    sh.uniforms.uAer = { value: new THREE.Vector4(ae.x0, ae.z0, 1 / (ae.w * ae.px), 1 / (ae.h * ae.px)) };
    sh.uniforms.uSpl = { value: new THREE.Vector4(sp.x0, sp.z0, 1 / (sp.w * sp.px), 1 / (sp.h * sp.px)) };
    sh.uniforms.uNight = U.uNight; sh.uniforms.uLawn = { value: gt.lawn }; sh.uniforms.uForest = { value: gt.forest }; sh.uniforms.uDirt = { value: gt.dirt }; sh.uniforms.uRock = { value: gt.rock };
    sh.vertexShader = sh.vertexShader.replace('#include <common>', 'varying vec3 vWP;\n#include <common>').replace('#include <begin_vertex>', '#include <begin_vertex>\nvWP = transformed;');
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', `varying vec3 vWP; uniform sampler2D uAtlas, uAerial, uSplat, uLawn, uForest, uDirt, uRock; uniform vec4 uAer, uSpl;
        float gh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
        float gn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
          return mix(mix(gh(i), gh(i+vec2(1,0)), f.x), mix(gh(i+vec2(0,1)), gh(i+vec2(1,1)), f.x), f.y); }
        vec3 cellTex(float idx, vec2 uv, vec2 dx, vec2 dy){
          vec2 cc = vec2(mod(idx, 4.0), floor(idx / 4.0));
          return textureGrad(uAtlas, (cc + fract(uv) * 0.9375 + 0.03125) / 4.0, dx * 0.234375, dy * 0.234375).rgb;
        }
        #include <common>`)
      .replace('#include <map_fragment>', `
        vec2 wxz = vWP.xz;
        if (wxz.x > -58.0 && wxz.x < 58.0 && wxz.y > 54.0 && wxz.y < 138.0) discard;
        vec2 uvA = (wxz - uAer.xy) * uAer.zw;
        vec4 spl = texture2D(uSplat, (wxz - uSpl.xy) * uSpl.zw);
        float dist = length(vViewPosition);
        // broken-up class edges (4 m control pixels would read as a grid up close)
        float nz = gn(wxz * 0.35) * 0.6 + gn(wxz * 1.7) * 0.4;
        vec4 w = max(spl + (nz - 0.5) * 0.55 * vec4(1.0, 1.0, 1.0, 0.4) * (spl.a < 0.9 ? 1.0 : 0.0), 0.0);
        w /= max(w.r + w.g + w.b + w.a, 1e-3);
        vec3 det = vec3(0.0);
        if (w.r > 0.01) det += w.r * 0.5 * (texture2D(uLawn, wxz * 0.08).rgb + texture2D(uLawn, wxz * 0.021 + 0.3).rgb);
        if (w.g > 0.01) det += w.g * 0.5 * (texture2D(uForest, wxz * 0.05).rgb + texture2D(uForest, wxz * 0.017).rgb);
        if (w.b > 0.01) det += w.b * texture2D(uDirt, wxz * 0.1).rgb;
        if (w.a > 0.01) det += w.a * texture2D(uRock, wxz * 0.06).rgb;
        vec3 aerLow = textureLod(uAerial, uvA, 4.0).rgb;
        vec3 aerHi = texture2D(uAerial, uvA).rgb;
        float aLum = dot(aerLow, vec3(0.2126, 0.7152, 0.0722));
        // near: photo detail x aerial luminance/hue variation; far: aerial itself
        float lr = clamp(aLum / 0.13, 0.75, 1.25);
        vec3 nearC = det * mix(vec3(1.0), aerLow / max(aLum, 0.02) * 0.9 + 0.1, 0.1) * mix(1.0, lr, 0.35) * 1.1;
        float farT = smoothstep(90.0, 340.0, dist);
        vec3 gcol = mix(nearC, mix(aerHi, nearC, 0.6), farT);
        // water and other non-vegetated aerial colours (bluish / grey): let the aerial win where it is clearly not ground cover
        float bl = clamp((aerHi.b - max(aerHi.r, aerHi.g)) * 6.0, 0.0, 1.0);
        gcol = mix(gcol, aerHi, bl);
        diffuseColor.rgb *= gcol;`);
  };

  const atlas = new THREE.MeshLambertMaterial({ map: atlasTex, vertexColors: true });
  atlas.polygonOffset = true; atlas.polygonOffsetFactor = -2; atlas.polygonOffsetUnits = -2;
  atlas.onBeforeCompile = (sh) => {
    sh.uniforms.uNight = U.uNight;
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', 'attribute vec3 aSurf;\nvarying vec3 vSurf;\n#include <common>')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvSurf = aSurf;');
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', 'varying vec3 vSurf;\nuniform float uNight;\n#include <common>')
      .replace('#include <map_fragment>', `
        vec2 cuv = vMapUv;
        vec2 cc = vec2(mod(vSurf.x, 4.0), floor(vSurf.x / 4.0));
        vec2 auv = (cc + fract(cuv) * 0.9375 + 0.03125) / 4.0;
        diffuseColor *= textureGrad(map, auv, dFdx(cuv) * 0.234375, dFdy(cuv) * 0.234375);
        vec3 winEmit = vec3(0.0);
        if (vSurf.y > 0.5) {
          vec2 m = vec2(cuv.x * 6.0 / 3.2, cuv.y * 6.0 / 3.4);
          vec2 wf = fract(m), wi = floor(m);
          float fade = 1.0 - smoothstep(0.25, 0.6, max(fwidth(m.x), fwidth(m.y)));
          float win = step(0.2, wf.x) * step(wf.x, 0.8) * step(0.28, wf.y) * step(wf.y, 0.82) * step(1.0, wi.y + 0.5);
          float lit = step(0.5, fract(sin(dot(wi + vSurf.z * 37.0, vec2(12.9898, 78.233))) * 43758.5453));
          vec3 glass = mix(vec3(0.10, 0.14, 0.20), vec3(0.30, 0.40, 0.50), wf.y);
          diffuseColor.rgb = mix(diffuseColor.rgb, glass, mix(0.28, win * 0.9, fade));
          winEmit = mix(0.14 * 0.55, win * lit, fade) * uNight * vec3(1.0, 0.72, 0.38) * 0.85;
        }`)
      .replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\ntotalEmissiveRadiance += winEmit;');
  };

  const water = new THREE.MeshLambertMaterial({ color: 0x5a8fa8, map: noiseTexture(), transparent: true, opacity: 0.86 });
  water.polygonOffset = true; water.polygonOffsetFactor = -1; water.polygonOffsetUnits = -1;
  water.onBeforeCompile = (sh) => {
    sh.uniforms.uTime = U.uTime;
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', 'uniform float uTime;\n#include <common>')
      .replace('#include <map_fragment>', `
        vec2 wuv = vMapUv;
        float n1 = texture2D(map, wuv * 0.5 + vec2(uTime * 0.02, uTime * 0.013)).r;
        float n2 = texture2D(map, wuv * 0.9 - vec2(uTime * 0.017, uTime * 0.025)).g;
        float sp = smoothstep(0.78, 0.95, n1 * n2 * 1.55);
        diffuseColor.rgb *= mix(vec3(0.75, 0.85, 0.9), vec3(1.4), sp);`);
  };

  return { terrain, atlas, water };
}

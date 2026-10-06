import * as THREE from 'three';
import { PAL } from './kit.js';

export const U = { uNight: { value: 0 }, uTime: { value: 0 },
  // env/ (weather + seasons): wetness 0..1 (roads darken, puddles, sheen), snow cover 0..1, the sky colour the wet ground reflects, wind 0..1.6
  uWet: { value: 0 }, uSnow: { value: 0 }, uSkyRefl: { value: new THREE.Color(0.5, 0.6, 0.75) }, uWind: { value: 0.3 } };
const col = (h) => new THREE.Color(h);
// season-tinted ground colours; env/index.js eases these (materials read the same objects)
export const GROUND = { grassA: { value: col(PAL.grassDark) }, grassB: { value: col(PAL.grassLight) }, mulch: { value: col(PAL.mulch) }, water: { value: new THREE.Color(1, 1, 1) } };

const GLSL_NOISE = `
  float h21(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
  float vnoise(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
    return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
  float fbm2(vec2 p){ return vnoise(p)*0.6 + vnoise(p*2.13+3.7)*0.4; }`;

// vertex-coloured instanced/static kit geometry: aMask (0/1) says whether the instance colour tints the vertex colour
export function kitMaterial(opts = {}) {
  const m = new THREE.MeshLambertMaterial({ vertexColors: true, ...opts });
  m.onBeforeCompile = (sh) => {
    sh.uniforms.uNight = U.uNight;
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', 'attribute float aMask; varying float vMask;\n#include <common>')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvMask = aMask;')
      // (three r186 writes `vColor.rgb *= instanceColor.rgb;` where older releases wrote `.xyz`: match both, or the mask is ignored and the instance colour tints every part)
      .replace('#include <color_vertex>', THREE.ShaderChunk.color_vertex.replace(/vColor\.(xyz|rgb) \*= instanceColor\.(xyz|rgb);/, 'vColor.rgb *= mix(vec3(1.0), (aMask > 1.5 && aMask < 2.5 ? instanceColor.zxy * 0.55 + 0.06 : instanceColor.rgb), aMask > 2.5 ? 0.0 : min(aMask, 1.0));'));
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', 'varying float vMask; uniform float uNight;\n#include <common>')
      .replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\nif (vMask > 2.5) totalEmissiveRadiance += vColor.rgb * (0.25 + 1.6 * uNight);');
  };
  m.customProgramCacheKey = () => 'kit';
  return m;
}
// pedestrians: limbs (aPart) swing about hip / shoulder with a per-instance phase + speed
export function personMaterial() {
  const m = kitMaterial();
  const base = m.onBeforeCompile;
  const hook = (sh) => {
    base(sh);
    sh.uniforms.uTime = U.uTime;
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', 'attribute float aPart; attribute vec2 aAnim; uniform float uTime;\n#include <common>')
      .replace('#include <begin_vertex>', `#include <begin_vertex>
        float ph = (uTime * aAnim.y + aAnim.x) * 6.2831853;
        float sw = sin(ph);
        float lim = aPart > 2.5 ? -sw * (aPart > 3.5 ? -1.0 : 1.0) * 0.55 : (aPart > 0.5 ? sw * (aPart > 1.5 ? -1.0 : 1.0) * 0.6 : 0.0);
        float pv = aPart > 2.5 ? 1.42 : 0.92;
        if (aPart > 0.5) { float cy = cos(lim), sy = sin(lim); float yy = transformed.y - pv; float zz = transformed.z; transformed.y = pv + yy * cy - zz * sy; transformed.z = yy * sy + zz * cy; }
        transformed.y += abs(sw) * 0.02;`);
  };
  m.onBeforeCompile = hook; m.customProgramCacheKey = () => 'person';
  const depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
  depth.onBeforeCompile = (sh) => {
    sh.uniforms.uTime = U.uTime;
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', 'attribute float aPart; attribute vec2 aAnim; uniform float uTime;\n#include <common>')
      .replace('#include <begin_vertex>', `#include <begin_vertex>
        float ph = (uTime * aAnim.y + aAnim.x) * 6.2831853; float sw = sin(ph);
        float lim = aPart > 2.5 ? -sw * (aPart > 3.5 ? -1.0 : 1.0) * 0.55 : (aPart > 0.5 ? sw * (aPart > 1.5 ? -1.0 : 1.0) * 0.6 : 0.0);
        float pv = aPart > 2.5 ? 1.42 : 0.92;
        if (aPart > 0.5) { float cy = cos(lim), sy = sin(lim); float yy = transformed.y - pv; float zz = transformed.z; transformed.y = pv + yy * cy - zz * sy; transformed.z = yy * sy + zz * cy; }`);
  };
  depth.customProgramCacheKey = () => 'persondepth';
  return { mat: m, depth };
}

export function fogShader(uniforms, vs, fs, extra = {}) {
  const u = THREE.UniformsUtils.merge([THREE.UniformsLib.fog, uniforms]);
  return new THREE.ShaderMaterial({
    uniforms: u, fog: true, ...extra,
    vertexShader: vs.replace('void main(){', '\n#include <fog_pars_vertex>\nvoid main(){').replace(/}\s*$/, '\n#include <fog_vertex>\n}'),
    fragmentShader: fs.replace('void main(){', '\n#include <fog_pars_fragment>\nvoid main(){').replace(/}\s*$/, '\n#include <fog_fragment>\n}'),
  });
}

export function makeMaterials(splatTex, meta) {
  const sp = meta.splat;
  U.uFallsReady ||= {value:0};
  // ---------------- ground ----------------
  const terrain = new THREE.MeshLambertMaterial({ color: 0xffffff });
  terrain.onBeforeCompile = (sh) => {
    sh.uniforms.uSplat = { value: splatTex };
    sh.uniforms.uFallsReady=U.uFallsReady;
    sh.uniforms.uSpl = { value: new THREE.Vector4(sp.x0, sp.z0, 1 / (sp.w * sp.px), 1 / (sp.h * sp.px)) };
    sh.uniforms.uNight = U.uNight; sh.uniforms.uWet = U.uWet; sh.uniforms.uSnow = U.uSnow;
    sh.uniforms.uGrassA = GROUND.grassA; sh.uniforms.uGrassB = GROUND.grassB; sh.uniforms.uMulch = GROUND.mulch;
    sh.uniforms.uDirt = { value: col(PAL.dirt) }; sh.uniforms.uPaved = { value: col(PAL.paved) }; sh.uniforms.uRock = { value: col('#8a8478') };
    sh.vertexShader = sh.vertexShader.replace('#include <common>', 'varying vec3 vWP; varying vec3 vWN;\n#include <common>').replace('#include <begin_vertex>', '#include <begin_vertex>\nvWP = transformed; vWN = normal;');
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', `varying vec3 vWP; varying vec3 vWN; uniform sampler2D uSplat; uniform vec4 uSpl; uniform vec3 uGrassA, uGrassB, uMulch, uDirt, uPaved, uRock; uniform float uWet, uSnow,uFallsReady;
        ${GLSL_NOISE}
        #include <common>`)
      .replace('#include <map_fragment>', `
        vec2 wxz = vWP.xz;
        vec2 core = mat2(-.990268,.139173,-.139173,-.990268) * (wxz-vec2(0.,95.6));
        if(uFallsReady>0.5 && abs(core.x)<62. && abs(core.y)<40.)discard;
        vec4 spl = texture2D(uSplat, (wxz - uSpl.xy) * uSpl.zw);
        float sum = max(spl.r + spl.g + spl.b + spl.a, 1e-3); spl /= sum;
        float big = fbm2(wxz * 0.011), mid = vnoise(wxz * 0.045), fine = vnoise(wxz * 0.32);
        vec3 grass = mix(uGrassA, uGrassB, smoothstep(0.25, 0.8, big)) * (0.93 + 0.1 * mid + 0.03 * fine);
        vec3 mulch = uMulch * (0.9 + 0.2 * mid);
        vec3 dirt = uDirt * (0.92 + 0.14 * mid);
        vec3 paved = uPaved * (0.95 + 0.06 * mid);
        vec3 gcol = spl.r * grass + spl.g * mulch + spl.b * dirt + spl.a * paved;
        float slope = 1.0 - normalize(vWN).y;
        float rock = smoothstep(0.17, 0.36, slope);
        vec3 rockc = uRock * (0.85 + 0.25 * vnoise(wxz * vec2(0.5, 0.35)));
        gcol = mix(gcol, rockc, rock);
        gcol *= 1.0 - 0.3 * uWet * (1.0 - spl.a);
        gcol = mix(gcol, vec3(0.86, 0.9, 0.95), uSnow * smoothstep(0.55, 0.9, normalize(vWN).y) * (0.5 + 0.5 * (1.0 - spl.a)));
        diffuseColor.rgb *= gcol;`);
  };

  // ---------------- roads / sidewalks / trail / bridges ----------------
  const road = new THREE.MeshLambertMaterial({ color: 0xffffff });
  road.polygonOffset = true; road.polygonOffsetFactor = -1; road.polygonOffsetUnits = -1;
  road.onBeforeCompile = (sh) => {
    sh.uniforms.uNight = U.uNight; sh.uniforms.uWet = U.uWet; sh.uniforms.uSnow = U.uSnow; sh.uniforms.uSkyRefl = U.uSkyRefl;
    for (const [k, v] of Object.entries({ uAsph: PAL.asphalt, uAsphL: PAL.asphaltLight, uConc: PAL.concrete, uCurb: PAL.curb, uBrick: PAL.brick, uBrickD: PAL.brickDark, uTrail: '#b6a98f', uYellow: '#e9b84a', uWhite: '#f2efe6', uStone: '#d9d2c3' })) sh.uniforms[k] = { value: col(v) };
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', 'attribute vec4 aSurf; varying vec4 vS; varying vec2 vR; varying vec3 vWP;\n#include <common>')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvS = aSurf; vR = uv; vWP = transformed;');
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', `varying vec4 vS; varying vec2 vR; varying vec3 vWP; uniform vec3 uAsph, uAsphL, uConc, uCurb, uBrick, uBrickD, uTrail, uYellow, uWhite, uStone, uSkyRefl; uniform float uWet, uSnow; float gPud;
        ${GLSL_NOISE}
        float band(float x, float a, float b){ float w = max(fwidth(x), 1e-4); return clamp(min(x - a, b - x) / w + 0.5, 0.0, 1.0) * clamp((b - a) / w, 0.0, 1.0); }
        #include <common>`)
      .replace('#include <map_fragment>', `
        int kind = int(vS.x + 0.5);
        float hw = vS.y, across = vR.y, u = vR.x;
        vec2 wp = vWP.xz;
        float nz = vnoise(wp * 0.18) * 0.6 + vnoise(wp * 0.9) * 0.4;
        vec3 c = uAsph;
        float mfade = 1.0 - smoothstep(60.0, 150.0, length(vViewPosition));
        if (kind == 0) {
          c = mix(uAsph, uAsphL, nz * 0.5);
          if (hw >= 3.9) {   // double yellow centre, white edge lines
            float dy = max(band(across, 0.08, 0.2), band(-across, 0.08, 0.2));
            c = mix(c, uYellow, dy * 0.95 * mfade);
          } else if (hw >= 3.2) {
            float dash = step(fract(u / 9.0), 0.4);
            c = mix(c, uYellow, band(across, -0.07, 0.07) * dash * 0.85 * mfade);
          }
          if (hw >= 3.0) { float e = max(band(across, hw - 0.62, hw - 0.5), band(-across, hw - 0.62, hw - 0.5)); c = mix(c, uWhite, e * 0.85 * mfade); }
        } else if (kind == 1) {
          float ed = smoothstep(hw - 0.3, hw - 0.05, abs(across));
          float jn = 1.0 - band(fract(u / 1.7), 0.03, 0.97) * 0.0; float jl = smoothstep(0.035, 0.0, abs(fract(u / 1.7) - 0.5) - 0.465);
          c = mix(uConc, uCurb, ed) * (0.96 + 0.06 * nz) * (1.0 - jl * 0.06);
        } else if (kind == 2) {
          c = uTrail * (0.94 + 0.08 * nz);
          c = mix(c, uTrail * 0.78, smoothstep(hw - 0.35, hw - 0.05, abs(across)));
        } else if (kind == 3) {
          vec2 g = floor(vec2(u * 2.2, across * 2.2));
          float ck = mod(g.x + g.y, 2.0);
          float bf = 1.0 - smoothstep(0.3, 0.9, max(fwidth(u), fwidth(across)) * 2.2);
          c = mix(mix(uBrick, uBrickD, 0.3), mix(uBrick, uBrickD, ck * 0.45 + h21(g) * 0.25), bf) * 1.05;
        } else if (kind == 4) {
          c = mix(uAsphL, uAsph, nz * 0.5) * 1.02;
          float st = smoothstep(0.06, 0.0, abs(fract(wp.x / 2.8) - 0.5) - 0.44) * 0.0;
        } else if (kind == 5) {
          c = mix(uConc, uCurb, smoothstep(hw - 0.5, hw - 0.1, abs(across))) * (0.97 + 0.05 * nz);
          if (vS.z <= 8.5) {
            c = mix(uAsph, uAsphL, nz * 0.5);
            if (hw >= 3.9) c = mix(c, uYellow, max(band(across, 0.08, 0.2), band(-across, 0.08, 0.2)) * 0.95 * mfade);
            float e = max(band(across, hw - 0.62, hw - 0.5), band(-across, hw - 0.62, hw - 0.5)); c = mix(c, uWhite, e * 0.85 * mfade);
          }
        } else { c = uStone * (0.96 + 0.06 * nz); }
        // weather: wet surfaces darken, puddles collect in noise hollows (dark, mirror-bright at grazing angles), snow dusts the flat top
        float pud = uWet * smoothstep(0.56, 0.7, fbm2(wp * 0.23 + 7.0)) * (kind == 2 ? 0.5 : 1.0);
        c *= 1.0 - 0.28 * uWet; c = mix(c, c * 0.5, pud);
        c = mix(c, vec3(0.88, 0.91, 0.95) * (0.94 + 0.08 * nz), uSnow * 0.85);
        gPud = pud;
        diffuseColor.rgb *= c;`)
      .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
        { float fr = pow(1.0 - clamp(dot(normalize(normal), normalize(vViewPosition)), 0.0, 1.0), 3.0);
          totalEmissiveRadiance += uSkyRefl * (gPud * (0.18 + 0.75 * fr) + uWet * 0.05 * fr) * (1.0 - uSnow); }`);
  };

  // ---------------- buildings ----------------
  const bld = new THREE.MeshLambertMaterial({ vertexColors: true });
  bld.onBeforeCompile = (sh) => {
    sh.uniforms.uNight = U.uNight; sh.uniforms.uDbg = { value: +(new URLSearchParams(location.search).get('dbg') || 0) };
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', 'attribute vec4 aSurf; varying vec4 vS; varying vec2 vR;\n#include <common>')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvS = aSurf; vR = uv;');
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', `varying vec4 vS; varying vec2 vR; uniform float uNight; uniform float uDbg;
        ${GLSL_NOISE}
        float rect(vec2 p, vec2 lo, vec2 hi, vec2 w0){ vec2 w = max(w0, vec2(1e-4)); vec2 a = clamp((p - lo) / w + 0.5, 0.0, 1.0), b = clamp((hi - p) / w + 0.5, 0.0, 1.0); return a.x * a.y * b.x * b.y; }
        #include <common>`)
      .replace('#include <map_fragment>', `
        int kind = int(vS.x + 0.5);
        vec3 wcol = vColor.rgb;
        vec3 emitC = vec3(0.0);
        if (kind < 5 && vS.z < 90.0) {
          float sh = vS.y, Ht = vS.z, u = vR.x, v = vR.y;
          float top = Ht - v;
          float fl = floor(v / sh), fy = fract(v / sh);
          float cw = kind == 1 ? 2.4 : (kind == 3 ? 6.0 : 3.1);
          float cu = u / cw, cid = floor(cu), fx = fract(cu);
          vec2 lo = vec2(0.30, 0.30), hi = vec2(0.70, 0.76);
          if (kind == 1) { lo = vec2(0.03, 0.2); hi = vec2(0.97, 0.86); }
          else if (kind == 2) { if (fl < 0.5) { lo = vec2(0.07, 0.10); hi = vec2(0.93, 0.74); } else { lo = vec2(0.24, 0.26); hi = vec2(0.76, 0.78); } }
          else if (kind == 3) { lo = vec2(0.12, 0.6); hi = vec2(0.88, 0.86); }
          vec2 fw = vec2(fwidth(cu), fwidth(v / sh));
          float sd = floor(vS.w * 997.0 + 0.5);
          float rr = h21(vec2(cid * 1.7 + sd * 0.913, fl * 3.1 + sd * 0.371));
          float fade = 1.0 - smoothstep(0.22, 0.55, max(fwidth(cu), fwidth(v / sh)));
          float allowed = step(0.0, v) * step(0.65, top) * (kind == 4 ? 0.0 : 1.0);
          if (kind == 3) allowed *= step(0.0, v);
          float blank = (kind == 0 && rr < 0.10) ? 0.0 : 1.0;
          float win = rect(vec2(fx, fy), lo, hi, fw) * allowed * blank;
          float frame = win - rect(vec2(fx, fy), lo + vec2(0.05, 0.04), hi - vec2(0.05, 0.04), fw) * allowed * blank;
          vec3 glass = mix(vec3(0.10, 0.17, 0.25), vec3(0.42, 0.60, 0.74), smoothstep(0.1, 0.95, (fy - lo.y) / (hi.y - lo.y)));
          if (kind == 1) glass = mix(glass, vec3(0.5, 0.68, 0.8), 0.25);
          float lit = step(0.62, h21(vec2(cid + sd * 0.529, fl + 7.0 + sd * 0.217)));
          float sill = rect(vec2(fx, fy), vec2(lo.x - 0.05, lo.y - 0.06), vec2(hi.x + 0.05, lo.y), fw) * allowed * blank;
          vec3 base = wcol;
          base = mix(base, base * 0.86 + 0.02, sill);
          base = mix(base, glass, win * 0.93);
          base = mix(base, wcol * 0.66, frame * 0.7);
          if (kind == 1) { float fm = smoothstep(0.06, 0.0, fy - 0.0) * allowed; base = mix(base, wcol * 0.75, fm * 0.6); }
          float areaW = (hi.x - lo.x) * (hi.y - lo.y) * (kind == 0 ? 0.9 : 1.0) * allowed;
          vec3 avg = mix(wcol, glass * 0.9 + wcol * 0.1, areaW * 0.85);
          base = mix(avg, base, fade);
          // ground-floor band + cornice / parapet trim
          base *= mix(0.82, 1.0, smoothstep(0.0, 1.4, v));
          float trim = smoothstep(0.62, 0.5, top);
          base = mix(base, wcol * 1.08 + 0.06, trim);
          wcol = base;
          emitC = win * fade * lit * uNight * vec3(1.0, 0.74, 0.4) * 0.9;
          if (uDbg > 0.5 && uDbg < 1.5) emitC = win * uNight * vec3(1.0, 0.74, 0.4);
          if (uDbg > 1.5 && uDbg < 2.5) emitC = vec3(fade) * uNight;
          if (uDbg > 2.5 && uDbg < 3.5) emitC = vec3(lit) * uNight;
          if (uDbg > 3.5) emitC = vec3(fract(cu), fract(v / sh), 0.0) * uNight;
        } else if (kind == 10) {
          wcol *= 0.9 + 0.12 * step(0.5, fract(vR.y * 1.6));
        } else if (kind == 11) {
          wcol *= 0.95 + 0.08 * vnoise(vR * 0.5);
        }
        diffuseColor.rgb *= wcol; vec3 winEmit = emitC;`)
      .replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\ntotalEmissiveRadiance += winEmit;')
      .replace('#include <color_fragment>', '');
  };

  // ---------------- water: teal reaches, soft glints, white flow-stretched streaks where the surface tips over ----------------
  const water = fogShader({ uTime: U.uTime, uNight: U.uNight, uWTint: GROUND.water },
    `varying vec3 vWP; void main(){ vWP = (modelMatrix * vec4(position, 1.0)).xyz; vec4 mvPosition = viewMatrix * vec4(vWP, 1.0); gl_Position = projectionMatrix * mvPosition; }`,
    `varying vec3 vWP; uniform float uTime, uNight; uniform vec3 uWTint; ${GLSL_NOISE}
     void main(){
       vec3 fn = normalize(cross(dFdx(vWP), dFdy(vWP)));
       if (fn.y < 0.0) fn = -fn;
       float grade = sqrt(max(0.0, 1.0 - fn.y*fn.y)) / max(0.12, abs(fn.y));
       float steep = smoothstep(0.10, 0.30, grade);
       vec2 fd = normalize(-fn.xz + vec2(1e-4));
       vec2 fp = vec2(-fd.y, fd.x);
       float spd = mix(0.5, 3.0, steep);
       vec3 deep = vec3(0.06, 0.26, 0.31), shallow = vec3(0.20, 0.50, 0.50), sheet = vec3(0.38, 0.55, 0.55);
       float pch = fbm2(vWP.xz * 0.09 + vec2(3.1, 7.7) + uTime * 0.01);
       vec3 water = mix(mix(deep, shallow, smoothstep(0.35, 0.8, pch)), sheet, steep * 0.6);
       float across = dot(vWP.xz, fp), along = dot(vWP.xz, fd) - vWP.y * 1.2, v = along - uTime * spd;
       float sn = 0.6 * vnoise(vec2(across * 3.0, v * 0.14)) + 0.4 * vnoise(vec2(across * 7.0 + 5.0, v * 0.30 - 2.0));
       float streak = smoothstep(0.50, 0.74, sn) * steep;
       float glint = smoothstep(0.80, 0.95, vnoise(vWP.xz * 0.9 + vec2(uTime * 0.5, -uTime * 0.35))) * (1.0 - steep) * 0.22;
       float foam = clamp(streak * 1.0 + steep * 0.35 + glint, 0.0, 1.0);
       vec3 col = mix(water, vec3(0.92, 0.95, 0.97), foam);
       col *= uWTint * (1.0 - 0.7 * uNight);
       gl_FragColor = vec4(col, 0.92);
       #include <colorspace_fragment>
     }`, { transparent: true, side: THREE.DoubleSide });
  water.polygonOffset = true; water.polygonOffsetFactor = -1; water.polygonOffsetUnits = -1;
  return { terrain, road, bld, water };
}

// One shared camera override for the full-screen tools (photo mode, wardrobe turntable). main.js calls ix.postCamera(camera, dt, fcam) after the follow camera every
// frame and skips the traffic camera when it returns true, so wrapping that call lets a tool own the camera without touching main.js.
let fn = null;
export function setCamHook(f) { fn = f; }
export function installCamHook(ix) {
  if (!ix || ix._camHook) return; ix._camHook = true;
  const orig = ix.postCamera.bind(ix);
  ix.postCamera = (camera, dt, fcam) => (fn && fn(camera, dt, fcam)) || orig(camera, dt, fcam);
}

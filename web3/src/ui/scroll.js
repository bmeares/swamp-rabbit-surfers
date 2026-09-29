// Drag-scroll with inertia for the menu sheets. Touch / pen use the browser's native compositor scrolling (touch-action: pan-y on
// .body: inertia, rubber-banding, and a drag never presses a button). Mouse users get click-drag scrolling with the same inertia
// (and a drag never triggers the button under the cursor), plus the wheel and a thin scrollbar.
export function dragScroll(el) {
  let down = false, id = -1, y0 = 0, s0 = 0, moved = false, vy = 0, ly = 0, lt = 0, raf = 0;
  const stop = () => { cancelAnimationFrame(raf); raf = 0; };
  el.addEventListener('pointerdown', e => {
    if (e.pointerType !== 'mouse' || e.button !== 0) return;
    if (e.target.closest('input[type=range],input.text')) return;
    stop(); down = true; moved = false; id = e.pointerId; y0 = ly = e.clientY; s0 = el.scrollTop; lt = performance.now(); vy = 0;
  });
  el.addEventListener('pointermove', e => {
    if (!down || e.pointerId !== id) return;
    const dy = e.clientY - y0;
    if (!moved && Math.abs(dy) > 6) { moved = true; el.classList.add('drag'); try { el.setPointerCapture(id); } catch { /* */ } }
    if (!moved) return;
    el.scrollTop = s0 - dy;
    const now = performance.now(), dt = Math.max(1, now - lt);
    vy = vy * 0.6 + ((ly - e.clientY) / dt) * 0.4; ly = e.clientY; lt = now;
  });
  const up = e => {
    if (!down || e.pointerId !== id) return;
    down = false; el.classList.remove('drag');
    if (moved) {
      const eat = ev => { ev.stopPropagation(); ev.preventDefault(); }; el.addEventListener('click', eat, { capture: true, once: true }); setTimeout(() => el.removeEventListener('click', eat, true), 60);
      let v = vy * 16; const step = () => { if (Math.abs(v) < 0.3) { raf = 0; return; } el.scrollTop += v; v *= 0.94; raf = requestAnimationFrame(step); }; raf = requestAnimationFrame(step);
    }
  };
  el.addEventListener('pointerup', up); el.addEventListener('pointercancel', up);
  el.addEventListener('wheel', stop, { passive: true });
}

// One gate for gameplay hotkeys while the player types (co-op chat, map address search, name fields...).
// Godot: ui/hotkeys.gd. input.js and ui.js consult typing() first; Escape is exempt (pause / close).
export function typing(el = document.activeElement) {
  if (!el) return false;
  const t = el.tagName;
  if (t === 'TEXTAREA' || el.isContentEditable) return true;
  if (t === 'INPUT') return !['range', 'checkbox', 'radio', 'button', 'submit'].includes((el.type || '').toLowerCase());
  return false;
}

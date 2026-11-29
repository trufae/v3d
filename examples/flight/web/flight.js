const canvas = document.querySelector('#flight');
const ctx = canvas.getContext('2d', { alpha: false });
const overlay = document.querySelector('#overlay');
const status = document.querySelector('#status');
const start = document.querySelector('#start');
const main = document.querySelector('main');
const touchToggle = document.querySelector('#touch-toggle');
const pads = [document.querySelector('#steering'), document.querySelector('#actions')];
const touchButtons = document.querySelectorAll('.pad [data-key]');
const keyboardHelp = document.querySelector('#controls');

// Non-ASCII values match term.ui.KeyCode in the V input bridge.
const specialKeys = new Map([
  ['Escape', 27], ['ArrowUp', 262], ['ArrowDown', 263],
  ['ArrowRight', 264], ['ArrowLeft', 265],
]);
const asciiKeys = ' wasdhjklfprq,+-=0123456';
const keyboardKeys = new Set();
const pointerKeys = new Map();
let core;
let image;
let running = false;
let paused = false;
let frameRequest = 0;

async function loadCore() {
  const response = await fetch(new URL('flight.wasm', import.meta.url));
  if (response.status === 404) throw new Error('The game binary, flight.wasm, is missing.');
  if (!response.ok) throw new Error(`Could not load flight.wasm (${response.status})`);
  const { default: createFlightRuntime } = await import('./flight-runtime.js');
  return createFlightRuntime({ wasmBinary: new Uint8Array(await response.arrayBuffer()) });
}

function showOverlay(message) {
  running = false;
  cancelAnimationFrame(frameRequest);
  keyboardKeys.clear();
  clearTouches();
  updateTouchControls();
  overlay.hidden = false;
  status.textContent = message;
}

function fail(error) {
  showOverlay(error.message);
  start.disabled = true;
  touchToggle.disabled = true;
  console.error(error);
}

function draw(now) {
  if (!running) return;
  try {
    const pointer = core._flight_frame(now);
    if (pointer === -1) throw new Error('Flight could not render this frame');
    if (pointer !== 0) {
      const rgba = image.data;
      const start = pointer >>> 0;
      const rgb = core.HEAPU8.subarray(start, start + canvas.width * canvas.height * 3);
      for (let src = 0, dst = 0; src < rgb.length; src += 3, dst += 4) {
        rgba[dst] = rgb[src];
        rgba[dst + 1] = rgb[src + 1];
        rgba[dst + 2] = rgb[src + 2];
      }
      ctx.putImageData(image, 0, 0);
      core._flight_collect();
    }
    frameRequest = requestAnimationFrame(draw);
  } catch (error) {
    fail(error);
  }
}

function sendKey(code, pressed, repeated = false) {
  if (!running || paused) return;
  try {
    const result = core._flight_key(code, pressed, repeated, performance.now());
    if (result < 0) throw new Error('Flight could not handle this key');
    if (result > 0) {
      showOverlay('Flight ended');
      start.focus({ preventScroll: true });
    }
  } catch (error) {
    fail(error);
  }
}

function keyCode(key) {
  const lower = key.toLowerCase();
  return specialKeys.get(key) ?? (lower.length === 1 && asciiKeys.includes(lower) ? lower.charCodeAt(0) : 0);
}

function touchHolds(code) {
  for (const touch of pointerKeys.values()) {
    if (touch.code === code) return true;
  }
  return false;
}

function onKey(event, pressed) {
  if (!running || paused || (pressed && (event.ctrlKey || event.altKey || event.metaKey))) return;
  const code = keyCode(event.key);
  if (!code || (code === 32 && event.target instanceof HTMLButtonElement && !keyboardKeys.has(code))) return;
  event.preventDefault();
  if (pressed) keyboardKeys.add(code);
  else if (!keyboardKeys.delete(code)) return;
  if (!touchHolds(code)) sendKey(code, pressed, event.repeat);
}

function releaseTouch(pointerId) {
  const touch = pointerKeys.get(pointerId);
  if (!touch) return;
  pointerKeys.delete(pointerId);
  if (touchHolds(touch.code)) return;
  touch.button.classList.remove('is-pressed');
  if (!keyboardKeys.has(touch.code)) sendKey(touch.code, false);
}

function clearTouches() {
  for (const [pointerId, { button }] of pointerKeys) {
    releaseTouch(pointerId);
    if (button.hasPointerCapture(pointerId)) button.releasePointerCapture(pointerId);
  }
}

function updateTouchControls() {
  const visible = touchToggle.getAttribute('aria-pressed') === 'true';
  if (!visible) clearTouches();
  main.classList.toggle('touch-active', visible);
  for (const pad of pads) pad.hidden = !visible;
  for (const button of touchButtons) button.disabled = !running;
  keyboardHelp.hidden = visible;
}

touchToggle.addEventListener('click', () => {
  const enabled = touchToggle.getAttribute('aria-pressed') === 'true';
  touchToggle.setAttribute('aria-pressed', String(!enabled));
  updateTouchControls();
});

for (const button of touchButtons) {
  const code = keyCode(button.dataset.key);
  button.addEventListener('pointerdown', (event) => {
    if (!running || paused || event.button !== 0) return;
    event.preventDefault();
    const held = keyboardKeys.has(code) || touchHolds(code);
    button.setPointerCapture(event.pointerId);
    pointerKeys.set(event.pointerId, { button, code });
    button.classList.add('is-pressed');
    if (!held) sendKey(code, true);
  });
  for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) {
    button.addEventListener(type, (event) => releaseTouch(event.pointerId));
  }
  button.addEventListener('click', (event) => {
    if (event.detail !== 0 || keyboardKeys.has(code) || touchHolds(code)) return;
    sendKey(code, true);
    sendKey(code, false);
  });
}

start.addEventListener('click', () => {
  try {
    const [low, high] = crypto.getRandomValues(new Uint32Array(2));
    if (core._flight_init(low, high, performance.now()) !== 0) throw new Error('Flight could not start');
    overlay.hidden = true;
    running = true;
    paused = false;
    canvas.focus({ preventScroll: true });
    updateTouchControls();
    updateVisibility();
    frameRequest = requestAnimationFrame(draw);
  } catch (error) {
    fail(error);
  }
});

window.addEventListener('keydown', (event) => onKey(event, true));
window.addEventListener('keyup', (event) => onKey(event, false));

function setPaused(hidden) {
  if (!running || hidden === paused) return;
  paused = hidden;
  if (paused) {
    keyboardKeys.clear();
    clearTouches();
  }
  core._flight_visibility(paused);
}

function updateVisibility() {
  setPaused(document.hidden || !document.hasFocus());
}

window.addEventListener('focus', updateVisibility);
window.addEventListener('blur', () => setPaused(true));
document.addEventListener('visibilitychange', updateVisibility);
for (const type of ['gesturestart', 'gesturechange']) {
  document.addEventListener(type, (event) => event.preventDefault(), { passive: false });
}
window.addEventListener('wheel', (event) => {
  if (event.ctrlKey || event.metaKey) event.preventDefault();
}, { passive: false });
canvas.addEventListener('wheel', (event) => {
  if (!running || paused || event.ctrlKey || event.metaKey) return;
  event.preventDefault();
  core._flight_scroll(Math.sign(event.deltaX), -Math.sign(event.deltaY), event.shiftKey);
}, { passive: false });

try {
  core = await loadCore();
  canvas.width = core._flight_width();
  canvas.height = core._flight_height();
  image = ctx.createImageData(canvas.width, canvas.height);
  for (let i = 3; i < image.data.length; i += 4) image.data[i] = 255;
  status.textContent = '';
  start.disabled = false;
  touchToggle.disabled = false;
} catch (error) {
  fail(error);
}

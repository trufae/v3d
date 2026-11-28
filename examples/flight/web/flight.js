const canvas = document.querySelector('#flight');
const ctx = canvas.getContext('2d', { alpha: false });
const overlay = document.querySelector('#overlay');
const status = document.querySelector('#status');
const start = document.querySelector('#start');

// Non-ASCII values match term.ui.KeyCode in the V input bridge.
const specialKeys = new Map([
  ['Escape', 27], ['ArrowUp', 262], ['ArrowDown', 263],
  ['ArrowRight', 264], ['ArrowLeft', 265],
]);
const asciiKeys = ' wasdhjklfprq,+-=0123456';
let core;
let image;
let running = false;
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
  overlay.hidden = false;
  status.textContent = message;
}

function fail(error) {
  showOverlay(error.message);
  start.disabled = true;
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

function onKey(event, pressed) {
  if (!running || (pressed && (event.ctrlKey || event.altKey || event.metaKey))) return;
  const key = event.key.toLowerCase();
  const code = specialKeys.get(event.key) ?? (key.length === 1 && asciiKeys.includes(key) ? key.charCodeAt(0) : 0);
  if (!code) return;
  event.preventDefault();
  try {
    const result = core._flight_key(code, pressed, event.repeat, performance.now());
    if (result < 0) throw new Error('Flight could not handle this key');
    if (result > 0) {
      showOverlay('Flight ended');
      start.focus();
    }
  } catch (error) {
    fail(error);
  }
}

start.addEventListener('click', () => {
  try {
    const [low, high] = crypto.getRandomValues(new Uint32Array(2));
    if (core._flight_init(low, high, performance.now()) !== 0) throw new Error('Flight could not start');
    overlay.hidden = true;
    running = true;
    canvas.focus();
    frameRequest = requestAnimationFrame(draw);
  } catch (error) {
    fail(error);
  }
});

canvas.addEventListener('keydown', (event) => onKey(event, true));
canvas.addEventListener('keyup', (event) => onKey(event, false));
canvas.addEventListener('blur', () => { if (running) core._flight_visibility(true); });
const updateVisibility = () => {
  if (running) {
    core._flight_visibility(document.hidden || !document.hasFocus() || document.activeElement !== canvas);
  }
};
canvas.addEventListener('focus', updateVisibility);
window.addEventListener('focus', updateVisibility);
window.addEventListener('blur', updateVisibility);
document.addEventListener('visibilitychange', updateVisibility);
canvas.addEventListener('wheel', (event) => {
  if (!running || document.activeElement !== canvas) return;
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
} catch (error) {
  fail(error);
}

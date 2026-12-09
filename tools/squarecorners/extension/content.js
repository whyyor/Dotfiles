// Reports the colours along the viewport's left/right/bottom edges to squarecorners
const K = 48;
const ctx = new OffscreenCanvas(1, 1).getContext("2d", { willReadFrequently: true });

// Any CSS colour syntax (rgb, oklch, color(display-p3 …)) → sRGB [r, g, b, a] via the canvas
const toRGBA = (css) => {
  ctx.clearRect(0, 0, 1, 1);
  ctx.fillStyle = "#0000";
  ctx.fillStyle = css;
  ctx.fillRect(0, 0, 1, 1);
  const d = ctx.getImageData(0, 0, 1, 1).data;
  return [d[0], d[1], d[2], d[3] / 255];
};

// What shows when nothing paints a background: Chrome's dark canvas only if the page opts into dark
const canvasColor = () => {
  for (const el of [document.documentElement, document.body]) {
    if (!el) continue;
    const c = toRGBA(getComputedStyle(el).backgroundColor);
    if (c[3] > 0.99) return c;
  }
  const scheme = getComputedStyle(document.documentElement).colorScheme;
  const dark = scheme.includes("dark") && matchMedia("(prefers-color-scheme: dark)").matches;
  return dark ? [18, 18, 18, 1] : [255, 255, 255, 1];
};

// Opacity actually applied to an element: its own times every ancestor's (memoised per report)
let opacityCache = new Map();
const effectiveOpacity = (el) => {
  if (!el || el === document.documentElement) return 1;
  if (opacityCache.has(el)) return opacityCache.get(el);
  const s = getComputedStyle(el);
  const o = (s.visibility === "hidden" ? 0 : +s.opacity) * effectiveOpacity(el.parentElement);
  opacityCache.set(el, o);
  return o;
};

// Loading bars and hairlines hug an edge; skip anything thinner than this across the sampled edge
const THIN = 8;

// Paint-ordered stack at the point, composited until an opaque background is reached
const colorAt = (x, y, base, horizontal) => {
  const layers = [];
  for (const el of document.elementsFromPoint(x, y)) {
    const r = el.getBoundingClientRect();
    if ((horizontal ? r.height : r.width) < THIN) continue;
    const c = toRGBA(getComputedStyle(el).backgroundColor);
    c[3] *= effectiveOpacity(el);
    if (c[3] === 0) continue;
    layers.push(c);
    if (c[3] > 0.99) break;
  }
  let out = layers.length && layers[layers.length - 1][3] > 0.99 ? layers.pop() : base;
  while (layers.length) {
    const c = layers.pop();
    out = [0, 1, 2].map((i) => out[i] * (1 - c[3]) + c[i] * c[3]).concat(1);
  }
  return out;
};

const hex = (c) => "#" + c.slice(0, 3).map((v) => Math.round(v).toString(16).padStart(2, "0")).join("");

let last = "";
const report = () => {
  if (document.visibilityState !== "visible" || document.readyState === "loading") return;
  opacityCache = new Map();
  const base = canvasColor(), W = innerWidth, H = innerHeight;
  const along = (f) => Array.from({ length: K }, (_, i) => hex(f((i + 0.5) / K)));
  const msg = {
    win: [screenX, screenY, outerWidth, outerHeight],
    view: [W, H, devicePixelRatio],
    left: along((t) => colorAt(1, t * H, base, false)),
    right: along((t) => colorAt(W - 2, t * H, base, false)),
    bottom: along((t) => colorAt(t * W, H - 2, base, true)),
    top: along((t) => colorAt(t * W, 1, base, true)),
  };
  const json = JSON.stringify(msg);
  if (json === last) return;
  last = json;
  try { chrome.runtime.sendMessage(msg); } catch {}  // context invalidated after an extension reload
};

let queued = false;
const schedule = () => {
  if (queued) return;
  queued = true;
  setTimeout(() => requestAnimationFrame(() => { queued = false; report(); }), 100);
};
const fresh = () => { last = ""; schedule(); };

document.addEventListener("visibilitychange", fresh);
addEventListener("focus", fresh);
addEventListener("scroll", schedule, { passive: true, capture: true });
addEventListener("resize", schedule);
addEventListener("load", schedule);
document.addEventListener("DOMContentLoaded", schedule);
new MutationObserver(schedule).observe(document, {
  subtree: true, childList: true, attributes: true, attributeFilter: ["class", "style"],
});
matchMedia("(prefers-color-scheme: dark)").addEventListener("change", schedule);
setInterval(schedule, 2000);  // catches CSS transitions/animations the observers miss
// First sample after parsing: forcing styles at document_start trips pages' preload checks
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", schedule, { once: true });
else schedule();

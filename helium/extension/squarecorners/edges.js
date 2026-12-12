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

// Background images aren't readable: a gradient gives its stop nearest the point, anything else (url, image-set)
// counts as the theme's dark, since dark banners are the common case and light-grey corners on them stood out
const IMAGE = [11, 14, 19, 1];
const COLOR = /(?:rgba?|hsla?|color|oklch|oklab|lab|lch)\([^()]*\)/g;
const imageColor = (s, r, y) => {
  const img = s.backgroundImage;
  if (!img || img === "none") return null;
  if (!img.includes("gradient(")) return [...IMAGE];
  const stops = img.match(COLOR);
  if (!stops) return [...IMAGE];
  const t = r.height > 0 ? Math.min(Math.max((y - r.top) / r.height, 0), 1) : 0;
  const c = toRGBA(stops[Math.round(t * (stops.length - 1))]);
  c[3] = 1;   // a see-through gradient still covers the page behind it in practice
  return c;
};

// Paint-ordered stack at the point, composited until an opaque background is reached
const colorAt = (x, y, base, horizontal) => {
  const layers = [];
  for (const el of document.elementsFromPoint(x, y)) {
    const r = el.getBoundingClientRect();
    if ((horizontal ? r.height : r.width) < THIN) continue;
    const s = getComputedStyle(el);
    const img = imageColor(s, r, y);   // painted above the element's own background colour
    if (img) {
      img[3] *= effectiveOpacity(el);
      layers.push(img);
      if (img[3] > 0.99) break;
    }
    const c = toRGBA(s.backgroundColor);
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

// Exact colour boundaries: the K coarse samples (plus both ends), a binary search to the pixel wherever neighbours
// differ, then one entry per CSS pixel. A colour change lands on its real pixel, instead of filling a whole
// 1/K-long block (~18px on a 900px window: the notch where a dark header meets a light page). Pixel k is probed
// at k itself: half-pixel probes get rounded into the neighbour by hit testing
const exact = (len, at) => {
  const last = Math.max(0, Math.floor(len) - 1);
  const pos = [0, ...Array.from({ length: K }, (_, i) => Math.floor(((i + 0.5) / K) * len)), last];
  const col = pos.map((k) => hex(at(k)));
  const cuts = [[0, col[0]]];   // [first pixel, colour from there on]
  for (let i = 1; i < pos.length; i++) {
    if (col[i] === col[i - 1]) continue;
    let lo = pos[i - 1], hi = pos[i];
    while (hi - lo > 1) {
      const mid = Math.floor((lo + hi) / 2);
      if (hex(at(mid)) === col[i - 1]) lo = mid; else hi = mid;
    }
    cuts.push([hi, col[i]]);
  }
  const out = [];
  for (let j = 0, k = 0; j <= last; j++) {
    while (k + 1 < cuts.length && cuts[k + 1][0] <= j) k++;
    out.push(cuts[k][1]);
  }
  return out;
};

let last = "";
const report = () => {
  if (document.visibilityState !== "visible" || document.readyState === "loading") return;
  opacityCache = new Map();
  const base = canvasColor(), W = innerWidth, H = innerHeight;
  const msg = {
    win: [screenX, screenY, outerWidth, outerHeight],
    view: [W, H, devicePixelRatio],
    left: exact(H, (y) => colorAt(1, y, base, false)),
    // a visible scrollbar fills the right (or bottom) edge: sample the page beside it, not the scrollbar
    right: exact(H, (y) => colorAt(Math.min(W, document.documentElement.clientWidth || W) - 2, y, base, false)),
    bottom: exact(W, (x) => colorAt(x, Math.min(H, document.documentElement.clientHeight || H) - 2, base, true)),
    top: exact(W, (x) => colorAt(x, 1, base, true)),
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
// shown again (tab switch, window focus): report on the next frame, not after the 100ms batching meant for bursts
// of page changes; until a report arrives squarecorners keeps painting the previous tab's colours
const shown = () => {
  last = "";
  if (document.visibilityState === "visible") requestAnimationFrame(report);
};

document.addEventListener("visibilitychange", shown);
addEventListener("focus", shown);
// scrolling moves colours past the corners every frame: report once per frame, not 100ms after (stale corners)
let scrollQueued = false;
const onScroll = () => {
  if (scrollQueued) return;
  scrollQueued = true;
  requestAnimationFrame(() => { scrollQueued = false; report(); });
};
addEventListener("scroll", onScroll, { passive: true, capture: true });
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

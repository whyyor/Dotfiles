// Surfingkeys for Helium. Linked to ~/.surfingkeys.js by nix/modules/home.nix; reloads on every page load.
// Surfingkeys settings: "Load settings from" = /Users/whyyor/.surfingkeys.js, and allow access to file URLs.

// --- Focus: blocked sites (replaces the Block Site extension) ------------------------
// BLOCKED is the permanent list (dotfiles). :block / :unblock add or allow sites on top of it, saved in
// Surfingkeys' own storage (localData) since an extension can't write this file.
// Web pages can't navigate to file://, so the background does it via openLink, which updates the
// active tab, hence waiting until this tab is the visible one.
const BLOCKED = ["x.com", "instagram.com", "reddit.com", "youtube.com"];
const BLOCK_PAGE = "file:///Users/whyyor/Configration/helium/blocked.html";
const norm = (h) => (h || "").toLowerCase().replace(/^[a-z]+:\/\//, "").replace(/^www\./, "").split(/[/:?#]/)[0];
const covers = (h, d) => h === d || h.endsWith("." + d);
const host = norm(location.hostname);
const getOverrides = (cb) => api.RUNTIME("localData", { data: ["blockAdd", "blockAllow", "blockOnce"] }, ({ data }) => cb(data.blockAdd || [], data.blockAllow || [], data.blockOnce || {}));
const saveOverrides = (add, allow) => api.RUNTIME("localData", { data: { blockAdd: add, blockAllow: allow } });
const blockedList = (add, allow) => [...new Set([...BLOCKED, ...add])].filter((d) => !allow.includes(d));
// the full url rides along so unblocking from the block page returns to that exact page, not the home page
const toBlockPage = (site) => api.RUNTIME("openLink", { tab: { tabbed: false }, url: `${BLOCK_PAGE}?site=${encodeURIComponent(site)}&url=${encodeURIComponent(location.href)}` });
const blockedUrl = (site) => new URLSearchParams(location.search).get("url") || `https://${site}`;
const onBlockPage = () => location.href.startsWith(BLOCK_PAGE);
// commands get their arguments as one array (omnibar.js execute: meta.code.call(meta.code, args))
const firstArg = (args) => (Array.isArray(args) ? args[0] : args);
const siteHere = () => (onBlockPage() ? new URLSearchParams(location.search).get("site") : host);

if (window === top && /^https?:$/.test(location.protocol)) {
  getOverrides((add, allow, once) => {
    if (!blockedList(add, allow).some((d) => covers(host, d))) return;
    if (Object.entries(once).some(([d, until]) => covers(host, d) && Date.now() < until)) return;  // :unblockonce pass
    window.stop();
    if (document.visibilityState === "visible") return toBlockPage(host);
    document.addEventListener("visibilitychange", function go() {
      if (document.visibilityState !== "visible") return;
      document.removeEventListener("visibilitychange", go);
      toBlockPage(host);
    });
  });
}

// :block [site]   block a site (default: this one)
api.addCommand("block", "Block a site (default: this one)", (args) => {
  const site = norm(firstArg(args) || siteHere());
  if (!site) return api.Front.showBanner("Nothing to block here");
  getOverrides((add, allow) => {
    saveOverrides([...new Set([...add, site])], allow.filter((d) => d !== site));
    api.Front.showBanner(`Blocked ${site}`);
    if (!onBlockPage() && covers(host, site)) toBlockPage(host);
  });
});
// :unblock [site] unblock a site (default: this one, or the one this block page is for)
api.addCommand("unblock", "Unblock a site (default: this one)", (args) => {
  const site = norm(firstArg(args) || siteHere());
  if (!site) return api.Front.showBanner("Nothing to unblock here");
  getOverrides((add, allow) => {
    const fromConfig = BLOCKED.filter((d) => covers(site, d));
    saveOverrides(add.filter((d) => !covers(site, d)), [...new Set([...allow, ...fromConfig])]);
    api.Front.showBanner(`Unblocked ${site}`);
    if (onBlockPage()) location.href = blockedUrl(site);
  });
});
// :unblockonce [site]  let a blocked site through for this visit only: a 15s pass (covers redirects);
// later loads, reloads and other tabs are blocked again
api.addCommand("unblockonce", "Allow a blocked site for this visit only", (args) => {
  const site = norm(firstArg(args) || siteHere());
  if (!site) return api.Front.showBanner("Nothing to unblock here");
  getOverrides((add, allow, once) => {
    const passes = Object.fromEntries(Object.entries(once).filter(([, until]) => until > Date.now()));
    passes[site] = Date.now() + 15000;
    api.RUNTIME("localData", { data: { blockOnce: passes } });
    api.Front.showBanner(`${site} allowed for this visit`);
    if (onBlockPage()) location.href = blockedUrl(site);
  });
});
// :blocklist      show what's blocked right now
api.addCommand("blocklist", "Show blocked sites", () => getOverrides((add, allow) =>
  api.Front.showBanner(`Blocked: ${blockedList(add, allow).join(", ") || "nothing"}`)));

// --- Loading bar (Deta/Zen style pill, rasyidrafi/zen-deta-loading-bar, soft grey-white) --------------
// a short centred bar that pulses 20px <-> 120px while loading; full loads via load, in-page navigations
// via the Navigation API; shadow root so site CSS can't touch it; top frame only; never takes clicks
if (window === top) {
  const barHost = document.createElement("div");
  barHost.style.cssText = "position:fixed;top:8px;left:0;right:0;height:4px;z-index:2147483647;pointer-events:none;";
  const shadow = barHost.attachShadow({ mode: "closed" });
  shadow.innerHTML = `<style>
    .bar {
      position: absolute; top: 0; left: 50%; width: 20px; height: 4px;
      transform: translateX(-50%);
      background: #dedede; border-radius: 999px;
      box-shadow: 0 0 8px rgba(222, 222, 222, 0.35);
      opacity: 0;
    }
    #w { transition: opacity .3s ease; }
    .loading .bar { opacity: 1; animation: pulse 1.2s cubic-bezier(0.4, 0, 0.2, 1) infinite alternate; }
    /* finishing: keep pulsing and fade the wrapper, so the bar never snaps back to a plain box */
    .loading.done { opacity: 0; }
    @keyframes pulse {
      0%   { width: 20px;  opacity: .3; transform: translateX(-50%) scale(.9); }
      50%  { opacity: .7; transform: translateX(-50%) scale(.95); }
      100% { width: 120px; opacity: 1;  transform: translateX(-50%) scale(1.02); }
    }
  </style><div id="w"><div class="bar"></div></div>`;
  const w = shadow.getElementById("w");
  let safety;
  const start = (ms = 15000) => { w.className = "loading"; clearTimeout(safety); safety = setTimeout(done, ms); };
  function done() {
    clearTimeout(safety);
    if (w.className !== "loading") return;
    w.className = "loading done";
    setTimeout(() => { if (w.className === "loading done") w.className = ""; }, 350);
  }
  (document.documentElement || document).appendChild(barHost);
  if (document.readyState !== "complete") { start(); window.addEventListener("load", done, { once: true }); }
  if (window.navigation) {
    navigation.addEventListener("navigate", (e) => { if (!e.hashChange && !e.downloadRequest) start(); });
    navigation.addEventListener("navigatesuccess", done);
    navigation.addEventListener("navigateerror", done);
  }
  // browser-started navigations (Surfingkeys o/t, address bar, bookmarks) never reach the Navigation API;
  // beforeunload fires for every one, before the request goes out. 8s: a download never leaves the page
  window.addEventListener("beforeunload", () => start(8000));
  // back/forward cache restores the old page as it was: clear the pill
  window.addEventListener("pageshow", (e) => e.persisted && done());
}

// --- Settings ---------------------------------------------------------------
settings.smoothScroll = false;       // its JS animation stutters on busy pages; instant jumps instead
settings.scrollStepSize = 70;
settings.focusAfterClosed = "right";  // neighbour tab, like Chrome ("last" jumped to the most recent one)
settings.omnibarPosition = "middle";
api.Hints.setCharacters("asdfghjkl"); // home row, same as Vimma

// --- Scrolling (keep half-page on ctrl-d/u before d/u are taken) --------------
api.map("<Ctrl-d>", "d");
api.map("<Ctrl-u>", "e");
// in reader mode (gr, below) the window scrolls; Surfingkeys' own target may be a page element hidden by then
const readerScroll = (type, fn) => () => (typeof reader !== "undefined" && reader) ? fn() : api.Normal.scroll(type);
const winBy = (top) => () => window.scrollBy({ top, behavior: "instant" });
api.mapkey("j", "#2Scroll down", readerScroll("down", winBy(70)));
api.mapkey("k", "#2Scroll up", readerScroll("up", winBy(-70)));
api.mapkey("<Ctrl-d>", "#2Scroll half page down", readerScroll("pageDown", () => winBy(innerHeight / 2)()));
api.mapkey("<Ctrl-u>", "#2Scroll half page up", readerScroll("pageUp", () => winBy(-innerHeight / 2)()));
api.mapkey("gg", "#2Scroll to the top", readerScroll("top", () => scrollTo(0, 0)));
api.mapkey("G", "#2Scroll to the bottom", readerScroll("bottom", () => scrollTo(0, document.documentElement.scrollHeight)));

// --- Tabs (Vimma keys) ----------------------------------------------------------
// d: close tab; the last tab becomes a new tab, and the last new tab stays.
// cmd+w does the same everywhere via Karabiner + helium/close-tab.applescript.
// opened directly (not chrome://newtab) so the page gets focus, not the address bar
const NEWTAB = "file:///Users/whyyor/Configration/helium/newtab.html";
// this config's RUNTIME copy starts with repeats undefined, so the first closeTab on a page closed nothing
const closeThisTab = () => { api.RUNTIME.repeats = 1; api.RUNTIME("closeTab"); };
function closeTabSafe() {
  api.RUNTIME("getTabs", { queryInfo: { currentWindow: true } }, ({ tabs }) => {
    if (tabs.length > 1) return closeThisTab();
    if (location.href.includes("newtab")) return api.Front.showBanner("Last tab · quit with cmd+q");
    api.RUNTIME("openLink", { tab: { tabbed: true }, url: NEWTAB });
    closeThisTab();
  });
}
// new tab page: fill its "open tabs" panel (the page itself can't see tabs)
if (location.href.startsWith(NEWTAB)) {
  const tabRow = (t) => {
    const a = Object.assign(document.createElement("a"), { className: "row", href: "#" });
    const icon = Object.assign(document.createElement("img"), { src: t.favIconUrl || "", alt: "" });
    const title = Object.assign(document.createElement("span"), { className: "title", textContent: t.title || t.url });
    const url = Object.assign(document.createElement("span"), { className: "url" });
    try { url.textContent = new URL(t.url).hostname.replace(/^www\./, ""); } catch { url.textContent = t.url; }
    a.append(icon, title, url);
    a.addEventListener("click", (e) => { e.preventDefault(); api.RUNTIME("focusTab", { tabId: t.id, windowId: t.windowId }); });
    return a;
  };
  const renderTabs = () => api.RUNTIME("getTabs", { queryInfo: { currentWindow: true } }, ({ tabs }) => {
    const list = document.getElementById("tabs");
    if (!list) return;
    const others = tabs.filter((t) => !t.url.startsWith(NEWTAB));
    const empty = Object.assign(document.createElement("div"), { className: "empty", textContent: "no other tabs" });
    list.replaceChildren(...(others.length ? others.map(tabRow) : [empty]));
  });
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", renderTabs);
  else renderTabs();
  document.addEventListener("visibilitychange", () => document.visibilityState === "visible" && renderTabs());
  // opened by t/O (#t): the URL bar right away, loading in this tab
  if (location.hash === "#t") {
    history.replaceState(null, "", location.pathname);
    api.Front.openOmnibar({ type: "URLs", tabbed: false });
  }
}

api.mapkey("d", "#3Close tab (never the last one)", closeTabSafe);
api.map("u", "X");      // reopen closed tab
api.map("J", "R");      // next tab
api.map("K", "E");      // previous tab
api.map("b", "T");      // tab hints: press a label to jump
api.mapkey("gb", "#3Search open tabs", () => api.Front.openOmnibar({ type: "Tabs" }));

// --- History and opening ------------------------------------------------------------
api.map("H", "S");      // back
api.map("L", "D");      // forward
// block page: history is [previous page, blocked site, block page], so a plain back lands on the
// blocked site and bounces here again; skip two, or close the tab if the blocked site came first
api.mapkey("H", "#4Go back past the blocked site", () => {
  if (history.length > 2) history.go(-2);
  else closeTabSafe();
}, { domain: new RegExp("^" + BLOCK_PAGE.replace(/[.*+?^${}()|[\]\\/]/g, "\\$&")) });
api.map("o", "go");     // open URL in this tab
// --- New tabs never sit empty: a fresh tab has no page (so no pill) until the server answers. They open our
// newtab.html first, which loads from disk at once, shows the pill and replaces itself (?go=, no history entry)
const viaLoader = (url, active = true) => /^https?:/.test(url)
  ? api.RUNTIME("openLink", { tab: { tabbed: true, active }, url: `${NEWTAB}?go=${encodeURIComponent(url)}` })
  : api.RUNTIME("openLink", { tab: { tabbed: true, active }, url });
// t/O: a new New Tab page whose URL bar opens by itself (#t) and loads in that tab
const newTabBar = () => api.RUNTIME("openLink", { tab: { tabbed: true }, url: `${NEWTAB}#t` });
api.mapkey("t", "#8Open URL in a new tab", newTabBar);
api.mapkey("O", "#8Open URL in a new tab", newTabBar);
// links that would open a new tab: target=_blank, cmd+click and middle-click (those two in the background).
// Bubble phase on window, after the site's own handlers: skipped when the site already handled the click
const catchNewTabLink = (e) => {
  if (e.defaultPrevented || e.shiftKey || e.altKey || e.ctrlKey) return;
  const a = e.composedPath().find((n) => n.tagName === "A" && n.href);
  if (!a || a.hasAttribute("download") || !/^https?:/.test(a.href)) return;
  const middle = e.type === "auxclick" && e.button === 1;
  const plain = e.type === "click" && e.button === 0;
  if (!middle && !(plain && (e.metaKey || a.target === "_blank"))) return;
  e.preventDefault();
  viaLoader(a.href, !(middle || e.metaKey));
};
window.addEventListener("click", catchNewTabLink);
window.addEventListener("auxclick", catchNewTabLink);
// new tab page: t/O replace it instead of opening a second tab, so the loading pill shows (beforeunload)
const onNewtab = { domain: /helium\/newtab\.html/ };
api.mapkey("t", "#8Open URL here (new tab page)", () => api.Front.openOmnibar({ type: "URLs", tabbed: false }), onNewtab);
api.mapkey("O", "#8Open URL here (new tab page)", () => api.Front.openOmnibar({ type: "URLs", tabbed: false }), onNewtab);
// Enter with nothing typed or picked searches the default engine with "", so make that engine the new tab page:
// empty -> newtab.html, typed words -> newtab.html?q=... which forwards to Google
api.addSearchAlias("nt", "new tab", `${NEWTAB}?q=`, "s");
settings.defaultSearchEngine = "nt";
api.mapkey("F", "#1Open a link in a new tab", () => api.Hints.create("a[href]", (a) => viaLoader(a.href)));
// r reloads from the page itself: the default r asks the background (reloadTab), which may first have to
// wake up. R hard-reloads (only the background can skip the cache), replacing tab-right (J has that)
api.mapkey("r", "#4Reload the page", () => location.reload());
api.mapkey("R", "#4Hard reload (skip cache)", () => { api.RUNTIME.repeats = 1; api.RUNTIME("reloadTab", { nocache: true }); });

// --- :reload / :source / gR: re-read ~/.surfingkeys.js (same call as the options page), reload the page ---
const reloadConfig = () => api.RUNTIME("loadSettingsFromUrl", { url: "file:///Users/whyyor/.surfingkeys.js" }, (r) => {
  if (r && r.status === "Succeeded") location.reload();
  else api.Front.showBanner(`Config not reloaded: ${(r && r.error) || "unknown error"}`);
});
api.addCommand("reload", "Reload Surfingkeys config", reloadConfig);
api.addCommand("source", "Reload Surfingkeys config", reloadConfig);
api.mapkey("gR", "#0Reload Surfingkeys config", reloadConfig);

// --- Off: the LLM chat (nothing configured, avoid opening it by accident) ----------
api.unmap("A");

// --- YouTube: scroll the page itself, not the subscriptions sidebar -------------
const yt = { domain: /youtube\.com/i };
// instant like everywhere else: smooth restarts on every key repeat, so holding j crawled
const ytScroll = (top) => () => window.scrollBy({ top, behavior: "instant" });
api.mapkey("j", "#2Scroll down", ytScroll(70), yt);
api.mapkey("k", "#2Scroll up", ytScroll(-70), yt);
api.mapkey("<Ctrl-d>", "#2Scroll half page down", () => ytScroll(innerHeight / 2)(), yt);
api.mapkey("<Ctrl-u>", "#2Scroll half page up", () => ytScroll(-innerHeight / 2)(), yt);

// --- Instagram: m toggles mute on the video nearest the middle of the screen ------------
// its mute control is an unlabelled div + svg, so f hints skip it; the svg's aria-label is stable
const ig = { domain: /instagram\.com/i };
api.mapkey("m", "#3Toggle mute (Instagram)", () => {
  const mid = innerHeight / 2;
  const onScreen = (el) => { const r = el.getBoundingClientRect(); return r.width && r.bottom > 0 && r.top < innerHeight ? Math.abs((r.top + r.bottom) / 2 - mid) : Infinity; };
  const icons = [...document.querySelectorAll("svg[aria-label]")].filter((s) => /audio|mute|sound/i.test(s.getAttribute("aria-label")));
  const icon = icons.sort((a, b) => onScreen(a) - onScreen(b))[0];
  if (icon && onScreen(icon) !== Infinity) return (icon.closest('button, [role="button"]') || icon.parentElement).click();
  const video = [...document.querySelectorAll("video")].sort((a, b) => onScreen(a) - onScreen(b))[0];
  if (video) video.muted = !video.muted;   // fallback when Instagram renames the icon
}, ig);

// --- Reader: gr / :reader shows the page's article in monokai (Mozilla Readability, the engine of Firefox's
// Reader View, vendored in helium/vendor). Loaded on first use through Surfingkeys' background request, which
// reads file:// like it reads this config; this world allows eval (userScripts csp).
// Plain DOM (no shadow root) with the page's stylesheets off, so Surfingkeys stays on: f/F hints, v visual, / find
const READABILITY = "file:///Users/whyyor/Configration/helium/vendor/Readability.js";
const MONO = "'JetBrains Mono', 'JetBrainsMono Nerd Font Mono', ui-monospace, monospace";
const R_ = "#sk-reader";
const READER_CSS = `
  html, body { background: #0b0e13 !important; margin: 0 !important; padding: 0 !important; overflow: visible !important;
    height: auto !important; min-height: 0 !important; transform: none !important; }
  html { overflow-y: auto !important; }
  ${R_} .bar { position: fixed; top: 0; left: 0; height: 2px; width: 0; background: #fd6883; z-index: 2147483646; }
  ${R_} article { max-width: 68ch; margin: 0 auto; padding: 72px 28px 120px; color: #dedede; -webkit-font-smoothing: antialiased;
    font: 400 var(--size, 19px)/1.75 Inter, -apple-system, BlinkMacSystemFont, sans-serif; }
  ${R_} header { border-bottom: 1px solid #3a3540; padding-bottom: 28px; margin-bottom: 36px; }
  ${R_} .meta { font: 12px ${MONO}; color: #72696a; }
  ${R_} .meta b { color: #fd6883; font-weight: 400; }
  ${R_} header h1 { font: 700 2.1em/1.15 Inter, -apple-system, sans-serif; color: #dedede; letter-spacing: -.02em; margin: .45em 0 .3em; }
  ${R_} .by { color: #9a9192; font-size: .85em; }
  ${R_} .content :is(h1, h2, h3, h4, h5, h6) { color: #dedede; line-height: 1.3; margin: 1.8em 0 .6em; font-weight: 700; }
  ${R_} .content h1 { font-size: 1.6em; } ${R_} .content h2 { font-size: 1.4em; } ${R_} .content h3 { font-size: 1.2em; }
  ${R_} .content h4 { font-size: 1.05em; }
  ${R_} p { margin: 0 0 1.15em; }
  ${R_} a { color: #85dacc; text-decoration: underline; text-decoration-color: #3a3540; text-underline-offset: 3px; }
  ${R_} a:hover { text-decoration-color: #85dacc; }
  ${R_} .content :is(h1, h2, h3, h4, h5) a { color: inherit; text-decoration: none; }
  ${R_} :is(strong, b) { color: #fff1f3; }
  ${R_} blockquote { margin: 1.4em 0; padding: .2em 0 .2em 1.2em; border-left: 2px solid #fd6883; color: #9a9192; }
  ${R_} code { font: .85em ${MONO}; background: #1c1a22; border: 1px solid #3a3540; padding: .1em .35em; color: #f9cc6c; }
  ${R_} pre { background: #12141a; border: 1px solid #3a3540; padding: 16px 18px; overflow: auto; font: 14px/1.6 ${MONO};
    margin: 0 0 1.3em; white-space: pre; }
  ${R_} pre code { background: none; border: 0; padding: 0; color: #dedede; font-size: inherit; }
  ${R_} :is(img, video, svg, iframe) { max-width: 100%; height: auto; }
  ${R_} figure { margin: 1.6em 0; } ${R_} figcaption { font-size: .8em; color: #72696a; margin-top: .5em; }
  ${R_} :is(ul, ol) { padding-left: 1.3em; margin: 0 0 1.15em; } ${R_} li { margin: .3em 0; } ${R_} li::marker { color: #fd6883; }
  ${R_} hr { border: 0; border-top: 1px solid #3a3540; margin: 2.4em 0; }
  ${R_} table { border-collapse: collapse; width: 100%; font-size: .85em; margin: 0 0 1.3em; display: block; overflow: auto; }
  ${R_} :is(td, th) { border: 1px solid #3a3540; padding: 6px 10px; text-align: left; }
  ${R_} th { background: #1c1a22; color: #fff1f3; }
  ${R_} ::selection { background: #3a3540; color: #fff1f3; }
  ${R_} footer { margin-top: 64px; padding-top: 20px; border-top: 1px solid #3a3540; font: 12px ${MONO}; color: #72696a; }
  ${R_} kbd { font: 11px ${MONO}; color: #85dacc; border: 1px solid #3a3540; padding: 1px 5px; background: #1c1a22; }`;
let ReadabilityClass, reader;
const loadReadability = () => ReadabilityClass ? Promise.resolve(ReadabilityClass) : new Promise((ok, no) =>
  api.RUNTIME("request", { url: READABILITY }, (r) => {
    if (!r || !r.text) return no(new Error((r && r.error) || "Readability.js not found"));
    try { ok(ReadabilityClass = new Function(`${r.text}\n;return Readability;`)()); } catch (e) { no(e); }
  }));
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
// the article is the page's own markup; drop scripts, inline handlers and javascript: links. No target=_blank:
// Surfingkeys' f opens those straight into an empty tab; the reader's click handler uses the loader instead
function cleanArticle(html) {
  const t = document.createElement("template");
  t.innerHTML = html;
  t.content.querySelectorAll("script, style, link, noscript, form, button, input").forEach((n) => n.remove());
  t.content.querySelectorAll("*").forEach((el) => [...el.attributes].forEach((a) => {
    if (/^on/i.test(a.name) || /^\s*javascript:/i.test(a.value) || a.name === "style") el.removeAttribute(a.name);
  }));
  t.content.querySelectorAll("a[href]").forEach((a) => a.removeAttribute("target"));
  return t.innerHTML;
}
function closeReader() {
  if (!reader) return;
  const r = reader; reader = null;
  r.box.remove(); r.css.remove();
  r.sheets.forEach((sh) => { sh.disabled = false; });
  document.adoptedStyleSheets = r.adopted;
  r.hidden.forEach(([el, v, prio]) => el.style.setProperty("display", v, prio));
  removeEventListener("scroll", r.onScroll);
  scrollTo(0, r.scrollBack);
}
async function toggleReader() {
  if (reader) return closeReader();
  let R;
  try { R = await loadReadability(); } catch (e) { return api.Front.showBanner(`Reader: ${e.message}`); }
  const a = new R(document.cloneNode(true), { charThreshold: 300 }).parse();
  if (!a || !a.content) return api.Front.showBanner("Reader: no article on this page");
  const words = (a.textContent || "").trim().split(/\s+/).length;
  const site = a.siteName || location.hostname.replace(/^www\./, "");
  // the page: its stylesheets off, its elements hidden (only these: Surfingkeys' own UI added later stays)
  const sheets = [...document.styleSheets].filter((sh) => !sh.disabled);
  sheets.forEach((sh) => { sh.disabled = true; });
  const adopted = document.adoptedStyleSheets;
  document.adoptedStyleSheets = [];
  const hidden = [...document.body.children].map((el) => {
    const keep = [el, el.style.getPropertyValue("display"), el.style.getPropertyPriority("display")];
    el.style.setProperty("display", "none", "important");
    return keep;
  });
  const css = Object.assign(document.createElement("style"), { textContent: READER_CSS });
  const box = Object.assign(document.createElement("div"), { id: "sk-reader" });
  box.innerHTML = `<div class="bar"></div><article>
    <header><div class="meta"><b>reader</b> · ${esc(site)} · ${Math.max(1, Math.round(words / 230))} min</div>
      <h1>${esc(a.title || document.title)}</h1>${a.byline ? `<div class="by">${esc(a.byline)}</div>` : ""}</header>
    <div class="content">${cleanArticle(a.content)}</div>
    <footer><kbd>f</kbd> links (new tab) · <kbd>v</kbd> visual · <kbd>=</kbd> <kbd>-</kbd> text size · <kbd>gr</kbd> <kbd>q</kbd> back to the page</footer></article>`;
  const article = box.querySelector("article"), bar = box.querySelector(".bar");
  article.style.setProperty("--size", `${+localStorage.getItem("skReaderSize") || 19}px`);
  const onScroll = () => { bar.style.width = `${(scrollY / Math.max(1, document.documentElement.scrollHeight - innerHeight)) * 100}%`; };
  // every link (click, f hint, cmd/middle-click in the background) opens a new tab through the loader (pill at once)
  const openLink = (e) => {
    const link = e.target.closest && e.target.closest("a[href]");
    if (!link || !/^https?:/.test(link.href) || (e.type === "auxclick" && e.button !== 1)) return;
    e.preventDefault(); e.stopPropagation();
    viaLoader(link.href, !(e.metaKey || e.type === "auxclick"));
  };
  box.addEventListener("click", openLink, true);
  box.addEventListener("auxclick", openLink, true);
  reader = { box, css, sheets, adopted, hidden, article, onScroll, scrollBack: scrollY };
  (document.head || document.documentElement).appendChild(css);
  document.body.appendChild(box);
  addEventListener("scroll", onScroll, { passive: true });
  scrollTo(0, 0);
}
const readerSize = (d) => () => {
  if (!reader) return;
  const size = Math.min(28, Math.max(14, (+localStorage.getItem("skReaderSize") || 19) + d));
  localStorage.setItem("skReaderSize", size);
  reader.article.style.setProperty("--size", `${size}px`);
};
api.mapkey("gr", "#4Reader mode (toggle)", toggleReader);
api.addCommand("reader", "Reader mode (toggle)", toggleReader);
api.mapkey("=", "#4Reader: larger text", readerSize(1));
api.mapkey("-", "#4Reader: smaller text", readerSize(-1));
// q leaves the reader; elsewhere it stays Surfingkeys' "click an image or button"
api.mapkey("q", "#1Leave reader / click an image or button", () => reader ? closeReader()
  : api.Hints.create("img, button, [role=button], input[type=submit]", api.Hints.dispatchMouseClick));

// --- Theme: monokai-whyyor, same palette as Rex and Vimma -----------------------------
api.Hints.style("border: 1px solid #fd6883; border-radius: 0; color: #0b0e13; background: #fd6883; font-family: 'JetBrainsMono Nerd Font Mono', monospace; font-size: 11px;");
api.Hints.style("div { border: 1px solid #a8a9eb; color: #0b0e13; background: #a8a9eb; } div.begin { color: #fff1f3; }", "text");

// visual mode lives in the page, not the UI frame, so it has its own setter
api.Visual.style("marks", "background-color: rgba(253, 104, 131, 0.35);");
api.Visual.style("cursor", "background-color: #fd6883; color: #0b0e13;");

settings.theme = `
.sk_theme {
  font-family: 'JetBrainsMono Nerd Font Mono', monospace;
  font-size: 13px;
  background: #0b0e13;
  color: #dedede;
}
.sk_theme tbody, .sk_theme input { color: #dedede; }
.sk_theme .url { color: #85dacc; }
.sk_theme .annotation { color: #72696a; }
.sk_theme .omnibar_highlight { color: #fd6883; }
.sk_theme .omnibar_timestamp, .sk_theme .omnibar_visitcount { color: #f9cc6c; }
.sk_theme .omnibar_folder { color: #a8a9eb; }
.sk_theme kbd { background: #3a3540; border-color: #72696a; color: #fff1f3; }
.sk_theme .feature_name { color: #adda78; }
.sk_theme .prompt { color: #fd6883; }
.sk_theme .separator, .sk_theme .resultPage { color: #72696a; }
.sk_theme .frame { background: rgba(253, 104, 131, 0.25); }
kbd, .sk_theme kbd { border-radius: 0; box-shadow: none; font-family: 'JetBrainsMono Nerd Font Mono', monospace; }

/* toasts: banner ("Mark added", "Last tab"), status bar, pending keys */
#sk_banner {
  left: 50%; transform: translateX(-50%); width: auto; min-width: 240px; max-width: 60vw; padding: 10px 18px;
  font: 13px -apple-system, 'Inter', sans-serif; background: #0b0e13; color: #dedede;
  border: 1px solid #3a3540; border-left: 2px solid #fd6883; border-radius: 0; box-shadow: 0 12px 32px rgba(0, 0, 0, 0.5);
}
#sk_status, #sk_find {
  font: 12px 'JetBrainsMono Nerd Font Mono', monospace; background: #0b0e13; color: #dedede;
  border: 1px solid #3a3540; border-bottom: 0; border-radius: 0; padding: 4px 10px;
}
#sk_keystroke {
  font: 12px 'JetBrainsMono Nerd Font Mono', monospace; background: #0b0e13; color: #dedede;
  border: 1px solid #3a3540; border-radius: 0; padding: 8px 12px; box-shadow: 0 12px 32px rgba(0, 0, 0, 0.5);
}
.expandRichHints span.annotation { color: #85dacc; }
.expandRichHints kbd > .candidates { color: #fd6883; }

/* ? help, popups, editor */
#sk_usage, #sk_popup, #sk_editor {
  background: #0b0e13; color: #dedede; border: 1px solid #3a3540; border-radius: 0;
  box-shadow: 0 24px 64px rgba(0, 0, 0, 0.6); padding: 1.5rem;
}
#sk_usage * { font-family: -apple-system, 'Inter', sans-serif; }
#sk_usage kbd, #sk_usage kbd * { font-family: 'JetBrainsMono Nerd Font Mono', monospace; }
#sk_usage span.annotation { color: #dedede; }
#sk_usage .feature_name > span { border-bottom-color: #fd6883; }

/* bubble (translations, definitions) */
#sk_bubble { background: #0b0e13; border: 1px solid #3a3540; border-radius: 0; box-shadow: 0 12px 32px rgba(0, 0, 0, 0.5); }
#sk_bubble * { color: #dedede !important; }
div.sk_arrow[dir=down] > div:nth-of-type(1) { border-top-color: #3a3540; }
div.sk_arrow[dir=up] > div:nth-of-type(1) { border-bottom-color: #3a3540; }
div.sk_arrow[dir=down] > div:nth-of-type(2) { border-top-color: #0b0e13; }
div.sk_arrow[dir=up] > div:nth-of-type(2) { border-bottom-color: #0b0e13; }

/* o / O / gb: command bar, centred panel like Raycast */
#sk_omnibar {
  width: 680px; max-width: 90vw; left: 50%; transform: translateX(-50%);
  border: 1px solid #3a3540; border-radius: 0; overflow: hidden;
  box-shadow: 0 24px 64px rgba(0, 0, 0, 0.6);
}
#sk_omnibar #sk_omnibarSearchArea { margin: 0; padding: 14px 18px; border-bottom: 1px solid #3a3540; }
#sk_omnibar #sk_omnibarSearchArea > input { font-size: 16px; font-family: -apple-system, 'Inter', sans-serif; }
#sk_omnibar #sk_omnibarSearchArea .prompt { font-size: 14px; color: #fd6883; }
#sk_omnibar #sk_omnibarSearchArea .resultPage { font-size: 11px; color: #72696a; }
#sk_omnibar #sk_omnibarSearchResult { margin: 6px; max-height: 60vh; }
#sk_omnibar #sk_omnibarSearchResult > ul > li { padding: 8px 12px; border-radius: 0; background: transparent; border-left: 2px solid transparent; }
#sk_omnibar #sk_omnibarSearchResult > ul > li.focused { background: #1c1a22; border-left-color: #fd6883; }
#sk_omnibar #sk_omnibarSearchResult li .icon { width: 16px; margin-right: 12px; font-size: 12px; filter: grayscale(1); opacity: 0.5; }
#sk_omnibar #sk_omnibarSearchResult li div.title { font-family: -apple-system, 'Inter', sans-serif; font-size: 13px; color: #dedede; }
#sk_omnibar #sk_omnibarSearchResult li div.url { font-weight: normal; font-size: 11px; color: #72696a; margin-top: 2px; }
#sk_omnibar #sk_omnibarSearchResult li.focused div.url { color: #85dacc; }

/* b: tab chooser, same panel as the command bar */
#sk_tabs {
  top: 15vh; left: 50%; transform: translateX(-50%);
  width: 680px; max-width: 90vw; max-height: 70vh; padding: 6px;
  background: #0b0e13; border: 1px solid #3a3540; border-radius: 0;
  box-shadow: 0 24px 64px rgba(0, 0, 0, 0.6);
}
#sk_tabs div.sk_tab {
  display: flex; align-items: center; width: auto !important; margin: 0; padding: 8px 12px;
  background: transparent; border: 0; border-left: 2px solid transparent; border-radius: 0; box-shadow: none;
}
#sk_tabs div.sk_tab.active { background: #1c1a22; border-left-color: #fd6883; }
#sk_tabs div.sk_tab_hint {
  position: static; order: -1; margin: 0 12px 0 0; padding: 1px 6px; min-width: 14px; text-align: center;
  font: bold 11px 'JetBrainsMono Nerd Font Mono', monospace;
  background: #fd6883; color: #0b0e13; border: 0; border-radius: 0; box-shadow: none;
}
#sk_tabs div.sk_tab_wrap { display: flex; align-items: center; flex: 1; min-width: 0; }
#sk_tabs div.sk_tab_icon { padding: 0; margin-right: 10px; }
#sk_tabs div.sk_tab_icon > img { width: 16px; }
#sk_tabs div.sk_tab_title {
  width: auto !important; min-width: 0; max-width: none; padding: 0;
  font: 13px -apple-system, 'Inter', sans-serif; color: #dedede;
}
#sk_tabs div.sk_tab.active div.sk_tab_title { color: #fff1f3; }
#sk_tabs div.tab_rocket { display: none; }
`;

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
  const start = () => { w.className = "loading"; clearTimeout(safety); safety = setTimeout(done, 15000); };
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

// --- Tabs (Vimma keys) ----------------------------------------------------------
// d and cmd+w: close tab; the last tab becomes a new tab, and the last new tab stays.
// cmd+w reaches the page because nix moves Helium's "Close Tab" menu item to cmd+opt+ctrl+w (system.nix).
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
}

api.mapkey("d", "#3Close tab (never the last one)", closeTabSafe);
api.mapkey("<Meta-w>", "#3Close tab (never the last one)", closeTabSafe);
api.imapkey("<Meta-w>", "#3Close tab (never the last one)", closeTabSafe);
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
api.map("O", "t");      // open URL in a new tab (t too: Surfingkeys' default command bar)
// Enter with nothing typed or picked searches the default engine with "", so make that engine the new tab page:
// empty -> newtab.html, typed words -> newtab.html?q=... which forwards to Google
api.addSearchAlias("nt", "new tab", `${NEWTAB}?q=`, "s");
settings.defaultSearchEngine = "nt";
api.map("F", "af");     // hint a link into a new active tab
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

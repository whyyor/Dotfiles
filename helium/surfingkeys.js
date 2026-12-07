// Surfingkeys for Helium. Linked to ~/.surfingkeys.js by nix/modules/home.nix; reloads on every page load.
// Surfingkeys settings: "Load settings from" = /Users/whyyor/.surfingkeys.js, and allow access to file URLs.

// --- Settings ---------------------------------------------------------------
settings.smoothScroll = false;       // its JS animation stutters on busy pages; instant jumps instead
settings.scrollStepSize = 70;
settings.focusAfterClosed = "last";   // like Vimma: back to the tab you came from
settings.omnibarPosition = "middle";
api.Hints.setCharacters("asdfghjkl"); // home row, same as Vimma

// --- Scrolling (keep half-page on ctrl-d/u before d/u are taken) --------------
api.map("<Ctrl-d>", "d");
api.map("<Ctrl-u>", "e");

// --- Tabs (Vimma keys) ----------------------------------------------------------
// d and cmd+w: close tab; the last tab becomes a new tab, and the last new tab stays.
// cmd+w reaches the page because nix moves Helium's "Close Tab" menu item to cmd+opt+ctrl+w (system.nix).
function closeTabSafe() {
  api.RUNTIME("getTabs", { queryInfo: { currentWindow: true } }, ({ tabs }) => {
    if (tabs.length > 1) return api.RUNTIME("closeTab");
    if (location.href.includes("newtab")) return api.Front.showBanner("Last tab · quit with cmd+q");
    api.RUNTIME("openLink", { tab: { tabbed: true }, url: "chrome://newtab/" });
    api.RUNTIME("closeTab");
  });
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
api.map("o", "go");     // open URL in this tab
api.map("O", "t");      // open URL in a new tab
api.map("F", "af");     // hint a link into a new active tab

// --- Off: the LLM chat (nothing configured, avoid opening it by accident) ----------
api.unmap("A");

// --- YouTube: scroll the page itself, not the subscriptions sidebar -------------
const yt = { domain: /youtube\.com/i };
api.mapkey("j", "#2Scroll down", () => window.scrollBy({ top: 70, behavior: "smooth" }), yt);
api.mapkey("k", "#2Scroll up", () => window.scrollBy({ top: -70, behavior: "smooth" }), yt);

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
api.Hints.style("border: 1px solid #fd6883; color: #0b0e13; background: #fd6883; font-family: 'JetBrainsMono Nerd Font Mono', monospace; font-size: 11px;");
api.Hints.style("div { border: 1px solid #a8a9eb; color: #0b0e13; background: #a8a9eb; } div.begin { color: #fff1f3; }", "text");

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
.sk_theme #sk_omnibarSearchResult ul li:nth-child(odd) { background: #0b0e13; }
.sk_theme #sk_omnibarSearchResult ul li.focused { background: #3a3540; }
#sk_status, #sk_find { font-size: 13px; background: #0b0e13; color: #dedede; border-color: #3a3540; }

/* b: tab chooser */
#sk_tabs { background: #0b0e13e6; font-family: 'JetBrainsMono Nerd Font Mono', monospace; }
#sk_tabs div.sk_tab { background: #0b0e13; border: 1px solid #3a3540; border-radius: 4px; box-shadow: none; }
#sk_tabs div.sk_tab.active { border-color: #fd6883; }
#sk_tabs div.sk_tab_title { color: #dedede; font-size: 11pt; }
#sk_tabs div.sk_tab_url { color: #85dacc; }
#sk_tabs div.sk_tab_hint { background: #fd6883; color: #0b0e13; border: 1px solid #fd6883; box-shadow: none; }
`;

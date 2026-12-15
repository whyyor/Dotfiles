// Block page (an extension page: Surfingkeys doesn't run here), so it brings its own bar, as Surfingkeys does:
// ":" commands (unblockonce / unblock: unblocking is never a single key), "o" / "t" a URL in this / a new tab
// (empty Enter: the new tab page; words: a search, through the new tab page). b back, d close
const site = new URLSearchParams(location.search).get("site") || "";
const target = decodeURIComponent(location.hash.slice(1)) || (site ? `https://${site}` : "");
const $ = (id) => document.getElementById(id);
$("url").textContent = target;
if (site) { $("site").textContent = site; document.title = `${site} · blocked`; }
const NEWTAB = "file:///Users/whyyor/Configration/helium/newtab.html";
const go = (url) => chrome.tabs.getCurrent((tab) => chrome.tabs.update(tab.id, { url }));
const COMMANDS = { unblockonce: "allow this visit only", unblock: "unblock for good" };

const bar = $("bar"), input = $("cmd"), hint = $("hint"), mark = $("mark");
let mode = ":";   // ":" command, "o" this tab, "t" new tab
const openBar = (m) => {
  mode = m; bar.hidden = false; input.value = "";
  mark.textContent = m === ":" ? ":" : "›";
  input.placeholder = m === ":" ? "command" : m === "o" ? "url or search · this tab" : "url or search · new tab";
  hint.textContent = m === ":" ? Object.keys(COMMANDS).join(" · ") : "enter with nothing: new tab page";
  input.focus();
};
// same rules as the Surfingkeys bar: a URL-ish string opens, words search, nothing is the new tab page
const destination = (text) => {
  if (!text) return NEWTAB;
  if (/^[a-z]+:\/\//i.test(text)) return text;
  if (!/\s/.test(text) && /^[^.]+\.[^.]/.test(text)) return `https://${text}`;
  return `${NEWTAB}?q=${encodeURIComponent(text)}`;
};
const closeBar = () => { bar.hidden = true; input.blur(); };

// d, like Surfingkeys' d (surfingkeys.js closeTabSafe): a window's last tab closes the window when other windows
// exist; the very last tab becomes a new tab instead of quitting the browser
const closeTab = () => chrome.tabs.getCurrent(async (tab) => {
  const all = await chrome.tabs.query({});
  const lastInWindow = all.filter((t) => t.windowId === tab.windowId).length === 1;
  const otherWindows = all.some((t) => t.windowId !== tab.windowId);
  if (lastInWindow && !otherWindows) await chrome.tabs.create({ windowId: tab.windowId, url: NEWTAB });
  chrome.tabs.remove(tab.id);
});
input.addEventListener("input", () => {
  if (mode !== ":") return;
  const q = input.value.trim().split(/\s+/)[0];
  const match = Object.keys(COMMANDS).filter((c) => c.startsWith(q));
  hint.textContent = match.length ? match.map((c) => `${c}: ${COMMANDS[c]}`).join(" · ") : "unknown command";
});
input.addEventListener("keydown", async (e) => {
  if (e.key === "Escape") return closeBar();
  if (e.key !== "Enter") return;
  if (mode !== ":") {
    const url = destination(input.value.trim());
    return mode === "o" ? go(url) : chrome.tabs.create({ url });
  }
  const [cmd, arg] = input.value.trim().split(/\s+/);
  if (!COMMANDS[cmd]) { hint.textContent = `unknown command: ${cmd || ""}`; return; }
  const r = await chrome.runtime.sendMessage({ blocking: { type: cmd, site: arg || site } });
  hint.textContent = r?.text || "";
  go(target);
});
addEventListener("keydown", (e) => {
  if (!bar.hidden || e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.key === ":" || e.key === "o" || e.key === "t") { e.preventDefault(); openBar(e.key); }
  else if (e.key === "b" || e.key === "H") history.length > 1 ? history.back() : go(NEWTAB);
  else if (e.key === "d") closeTab();
});

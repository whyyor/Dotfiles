// A tab born on a web page has no document (so no loading pill) until the server answers. Send it through
// newtab.html?go= first: it loads from disk at once, shows the pill and replaces itself (no history entry).
// Covers every source: links, cmd+click, other apps (Slack, hn-cli). Popups (OAuth sign-ins) are left alone
const LOADER = "file:///Users/whyyor/Configration/helium/newtab.html";
// sites whose new-tab results must arrive untouched (e.g. a POST form opening in a new tab)
const SKIP = [/^https:\/\/accounts\.google\.com\//];

chrome.tabs.onCreated.addListener(async (tab) => {
  const url = tab.pendingUrl || tab.url || "";
  if (!/^https?:/.test(url) || SKIP.some((re) => re.test(url))) return;
  try {
    const win = await chrome.windows.get(tab.windowId);
    if (win.type !== "normal") return;
    await chrome.tabs.update(tab.id, { url: `${LOADER}?go=${encodeURIComponent(url)}` });
  } catch {}  // tab closed meanwhile, or file access not granted: the tab just loads normally
});

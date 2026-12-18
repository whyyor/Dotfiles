// Relays content-script reports to the squarecorners native host; backs off if the host is missing.
// Also remembers each tab's last report and sends it the moment the tab is switched to: the page's own report
// needs the tab to render first (a frame or more on heavy pages), so without this the previous tab's colours linger.
// Only the tab on show in its window gets painted: a slow page switched away from mid-measurement still reports,
// and that late report used to land on the tab switched to (its colours then stuck there)
let port = null;
let failedAt = 0;

const connect = () => {
  port = chrome.runtime.connectNative("dev.whyyor.squarecorners");
  port.onDisconnect.addListener(() => {
    if (chrome.runtime.lastError) failedAt = Date.now();
    port = null;
  });
};
const send = (msg) => {
  if (!port && Date.now() - failedAt > 5000) connect();
  try { port?.postMessage(msg); } catch { port = null; }
};

// tabId -> last report; kept in session storage too, since the background script sleeps when idle
const byTab = new Map();
const restored = chrome.storage.session.get("squarecornersTabs").then(({ squarecornersTabs = {} }) => {
  for (const [id, rep] of Object.entries(squarecornersTabs)) if (!byTab.has(+id)) byTab.set(+id, rep);
}).catch(() => {});
let saveTimer = 0;
const persist = () => {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(() => chrome.storage.session.set({ squarecornersTabs: Object.fromEntries(byTab) }).catch(() => {}), 1000);
};

// windowId -> tab on show, kept from tab events (a query per report would be slower than the report)
const shownIn = new Map();
const knownShown = chrome.tabs.query({ active: true }).then((tabs) => {
  for (const t of tabs) if (!shownIn.has(t.windowId)) shownIn.set(t.windowId, t.id);
}).catch(() => {});

// not an async listener: a returned promise counts as the reply, and this one (registered first) answered every
// :block / :unblock with nothing before blocking.js could
chrome.runtime.onMessage.addListener((msg, sender) => {
  if (!msg?.win) return;   // only edge reports (squarecorners/edges.js); other features share this extension
  const tab = sender.tab;
  if (!tab) return void send(msg);
  byTab.set(tab.id, msg);
  persist();
  knownShown.then(() => { if ((shownIn.get(tab.windowId) ?? tab.id) === tab.id) send(msg); });
});

const showRemembered = async (tabId, windowId) => {
  await restored;
  const rep = byTab.get(tabId);
  if (rep && shownIn.get(windowId) === tabId) send(rep);   // switched on again meanwhile: not this tab's turn
};
chrome.tabs.onActivated.addListener(({ tabId, windowId }) => {
  shownIn.set(windowId, tabId);
  showRemembered(tabId, windowId);
});
chrome.windows.onFocusChanged.addListener(async (windowId) => {
  if (windowId === chrome.windows.WINDOW_ID_NONE) return;
  const [tab] = await chrome.tabs.query({ active: true, windowId });
  if (tab) { shownIn.set(windowId, tab.id); showRemembered(tab.id, windowId); }
});
chrome.tabs.onRemoved.addListener((tabId) => { byTab.delete(tabId); persist(); });
chrome.windows.onRemoved.addListener((windowId) => shownIn.delete(windowId));

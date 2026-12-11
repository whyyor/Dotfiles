// Relays content-script reports to the squarecorners native host; backs off if the host is missing.
// Also remembers each tab's last report and sends it the moment the tab is switched to: the page's own report
// needs the tab to render first (a frame or more on heavy pages), so without this the previous tab's colours linger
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

chrome.runtime.onMessage.addListener((msg, sender) => {
  if (!msg?.win) return;   // only edge reports (squarecorners/edges.js); other features share this extension
  send(msg);
  if (sender.tab) { byTab.set(sender.tab.id, msg); persist(); }
});

const showRemembered = async (tabId) => {
  await restored;
  const rep = byTab.get(tabId);
  if (rep) send(rep);
};
chrome.tabs.onActivated.addListener(({ tabId }) => showRemembered(tabId));
chrome.windows.onFocusChanged.addListener(async (windowId) => {
  if (windowId === chrome.windows.WINDOW_ID_NONE) return;
  const [tab] = await chrome.tabs.query({ active: true, windowId });
  if (tab) showRemembered(tab.id);
});
chrome.tabs.onRemoved.addListener((tabId) => { byTab.delete(tabId); persist(); });

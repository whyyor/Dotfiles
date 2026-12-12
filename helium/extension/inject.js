// After install or reload, start the page scripts in tabs that are already open (no "reload your tabs")
const FILES = ["squarecorners/edges.js", "pill.js", "bridge.js", "scrollbar.js"];
chrome.runtime.onInstalled.addListener(async () => {
  for (const tab of await chrome.tabs.query({})) {
    if (!/^(https?|file):/.test(tab.url || "")) continue;
    chrome.scripting.executeScript({ target: { tabId: tab.id }, files: FILES }).catch(() => {});
  }
});

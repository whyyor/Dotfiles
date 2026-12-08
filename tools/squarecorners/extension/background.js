// Relays content-script reports to the squarecorners native host; backs off if the host is missing
let port = null;
let failedAt = 0;

const connect = () => {
  port = chrome.runtime.connectNative("dev.whyyor.squarecorners");
  port.onDisconnect.addListener(() => {
    if (chrome.runtime.lastError) failedAt = Date.now();
    port = null;
  });
};

chrome.runtime.onMessage.addListener((msg) => {
  if (!port && Date.now() - failedAt > 5000) connect();
  try { port?.postMessage(msg); } catch { port = null; }
});

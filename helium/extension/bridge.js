// Surfingkeys' config can't call this extension directly; it sends DOM events (JSON in detail), answered the same way
document.addEventListener("whyyor:cmd", (e) => {
  let msg;
  try { msg = JSON.parse(e.detail); } catch { return; }
  chrome.runtime.sendMessage({ bridge: msg }, (res) => {
    document.dispatchEvent(new CustomEvent("whyyor:res", { detail: JSON.stringify({ ...res, id: msg.id }) }));
  });
});

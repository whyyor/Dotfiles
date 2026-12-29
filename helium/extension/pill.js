// Loading pill for every page, drawn from the very start of the page (was in surfingkeys.js)
// Deta/Zen style (rasyidrafi/zen-deta-loading-bar): pulses 20px <-> 120px while loading; full loads via load,
// in-page navigations via the Navigation API; shadow root so site CSS cannot touch it; top frame only
if (window === top && document instanceof HTMLDocument) {  // raw XML/SVG pages have no .style or .dataset
  document.querySelectorAll("[data-whyyor-pill]").forEach((n) => n.remove());
  const barHost = document.createElement("div");
  barHost.dataset.whyyorPill = "";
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

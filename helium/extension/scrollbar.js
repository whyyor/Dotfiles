// A thin scroll indicator for the page, instead of the native scrollbar (hidden by noscrollbar.css): inset from the
// right edge and clear of the top/bottom corners, so it never meets squarecorners' corners. Shows while scrolling
(() => {
  if (window.top !== window || document.getElementById("whyyor-scrollbar")) return;
  const INSET = 3, END = 16, WIDTH = 4, MIN = 24;
  const host = document.createElement("div");
  host.id = "whyyor-scrollbar";
  host.style.cssText = "position:fixed;top:0;right:0;width:0;height:0;z-index:2147483646;pointer-events:none;";
  const root = host.attachShadow({ mode: "closed" });
  const bar = document.createElement("div");
  bar.style.cssText = `position:fixed;right:${INSET}px;width:${WIDTH}px;background:rgba(168,169,235,.55);` +
    "opacity:0;transition:opacity .25s ease-out;pointer-events:none;";
  root.append(bar);
  let hideTimer = 0;
  const update = () => {
    const doc = document.scrollingElement || document.documentElement;
    const view = innerHeight, total = doc.scrollHeight;
    if (total <= view + 1) { bar.style.opacity = "0"; return false; }
    const track = view - 2 * END;
    const h = Math.max(MIN, track * view / total);
    const top = END + (track - h) * (doc.scrollTop / (total - view));
    bar.style.height = `${h}px`;
    bar.style.top = `${top}px`;
    return true;
  };
  const show = () => {
    if (!host.isConnected) document.documentElement.append(host);
    if (!update()) return;
    bar.style.opacity = "1";
    clearTimeout(hideTimer);
    hideTimer = setTimeout(() => { bar.style.opacity = "0"; }, 900);
  };
  addEventListener("scroll", (e) => {
    if (e.target === document || e.target === document.documentElement || e.target === document.body) show();
  }, { passive: true, capture: true });
  addEventListener("resize", update);
})();

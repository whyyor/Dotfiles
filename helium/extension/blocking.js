// Focus: blocked sites, enforced by Chrome itself (declarativeNetRequest): the request goes straight to
// blocked.html and the site never loads. BLOCKED is the permanent list; :block / :unblock (Surfingkeys, via
// bridge.js) add or allow sites on top of it, kept in chrome.storage. :unblockonce is a 15s session pass
export const BLOCKED = ["x.com", "instagram.com", "reddit.com", "youtube.com"];
const PAGE = chrome.runtime.getURL("blocked.html");
const norm = (h) => (h || "").toLowerCase().replace(/^[a-z]+:\/\//, "").replace(/^www\./, "").split(/[/:?#]/)[0];
const covers = (h, d) => h === d || h.endsWith("." + d);
const re = (d) => `^https?://([^/]*\\.)?${d.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}([:/?#].*)?$`;

const overrides = async () => {
  const { blockAdd = [], blockAllow = [] } = await chrome.storage.local.get(["blockAdd", "blockAllow"]);
  return { add: blockAdd, allow: blockAllow };
};
const blockedList = ({ add, allow }) => [...new Set([...BLOCKED, ...add])].filter((d) => !allow.includes(d));

// one redirect rule per blocked site; the original url rides in the hash so unblocking returns to that page
export async function sync() {
  const sites = blockedList(await overrides());
  const old = await chrome.declarativeNetRequest.getDynamicRules();
  await chrome.declarativeNetRequest.updateDynamicRules({
    removeRuleIds: old.map((r) => r.id),
    addRules: sites.map((d, i) => ({
      id: i + 1, priority: 1,
      action: { type: "redirect", redirect: { regexSubstitution: `${PAGE}?site=${d}#\\0` } },
      condition: { regexFilter: re(d), resourceTypes: ["main_frame"] },
    })),
  });
}

async function passOnce(site) {
  const id = 100000 + Math.floor(Math.random() * 100000);
  await chrome.declarativeNetRequest.updateSessionRules({
    addRules: [{ id, priority: 2, action: { type: "allow" }, condition: { regexFilter: re(site), resourceTypes: ["main_frame"] } }],
  });
  setTimeout(() => chrome.declarativeNetRequest.updateSessionRules({ removeRuleIds: [id] }), 15000);
}

// commands from Surfingkeys (bridge.js) and from blocked.html; each answers { text }
export async function command({ type, site, add, allow }) {
  const o = await overrides();
  const s = norm(site);
  if (type === "blocklist") return { text: `Blocked: ${blockedList(o).join(", ") || "nothing"}` };
  if (type === "import") {   // one-time copy of the overrides Surfingkeys used to keep
    await chrome.storage.local.set({ blockAdd: [...new Set([...o.add, ...add])], blockAllow: [...new Set([...o.allow, ...allow])] });
    await sync();
    return { text: "imported" };
  }
  if (!s) return { text: "Nothing to do here" };
  if (type === "block") {
    await chrome.storage.local.set({ blockAdd: [...new Set([...o.add, s])], blockAllow: o.allow.filter((d) => d !== s) });
    await sync();
    return { text: `Blocked ${s}`, blocked: true };
  }
  if (type === "unblock") {
    const fromList = BLOCKED.filter((d) => covers(s, d));
    await chrome.storage.local.set({ blockAdd: o.add.filter((d) => !covers(s, d)), blockAllow: [...new Set([...o.allow, ...fromList])] });
    await sync();
    return { text: `Unblocked ${s}` };
  }
  if (type === "unblockonce") {
    await passOnce(s);
    return { text: `${s} allowed for this visit` };
  }
  return { text: `unknown command ${type}` };
}

chrome.runtime.onInstalled.addListener(sync);
chrome.runtime.onStartup.addListener(sync);
chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  const cmd = msg?.bridge ?? msg?.blocking;
  if (!cmd) return;
  command(cmd).then(reply, (e) => reply({ text: `whyyor-browser-utils: ${e.message}` }));
  return true;   // answers asynchronously
});

#!/usr/bin/env python3
# Ranks logins for the window you're in, after Quickwarden's matcher.rs plus Bitwarden's default base-domain match:
# 4 = saved URL is the page's host or a subdomain either way, 3 = same base domain (any *.apple.com),
# 2 = site name is a word of the window title/app, 1 = login name is a word of the title/app, 0 = no match.
# stdin: `rbw list --raw` JSON (or `bw list items`). env: BW_PAGE (url or ""), BW_TITLE, BW_APP.
# stdout, one per login, best first: score <TAB> item id <TAB> picker line
import json, os, re, sys

SECOND_LEVEL = {"co", "com", "org", "net", "gov", "ac", "edu"}


def host(uri):
    rest = uri.split("://", 1)[1] if "://" in uri else uri
    authority = re.split(r"[/?#]", rest, 1)[0].rsplit("@", 1)[-1]
    h = authority.split(":", 1)[0].lower()
    return "" if " " in h else re.sub(r"^www\.", "", h)


def label(h):
    parts = h.split(".")
    if len(parts) >= 3 and parts[-2] in SECOND_LEVEL:
        return parts[-3]
    return parts[-2] if len(parts) >= 2 else h


def base(h):
    parts = h.split(".")
    if len(parts) >= 3 and parts[-2] in SECOND_LEVEL:
        return ".".join(parts[-3:])
    return ".".join(parts[-2:])


def has_word(word, text):
    return len(word) > 2 and re.search(r"(?<![\w-])" + re.escape(word) + r"(?![\w-])", text) is not None


def score(item, page, text):
    best = 0
    for uri in item["uris"]:
        h = host(uri)
        if not h:
            continue
        if page and (page == h or page.endswith("." + h) or h.endswith("." + page)):
            return 4
        if page and base(page) == base(h):
            best = max(best, 3)
        elif has_word(label(h), text):
            best = max(best, 2)
    if best == 0 and has_word(item["name"].lower(), text):
        best = 1
    return best


def logins(raw):
    for i in raw:
        if i.get("type") not in (1, "Login", "login"):
            continue
        login = i.get("login") or {}           # bw nests the login; rbw lists user and uris at the top
        uris = i.get("uris", login.get("uris")) or []
        yield {
            "id": i["id"],
            "name": i.get("name") or "",
            "username": i.get("user") or login.get("username") or "",
            "uris": [u if isinstance(u, str) else u.get("uri") for u in uris if u],
        }


def main():
    page = host(os.environ.get("BW_PAGE", ""))
    text = f'{os.environ.get("BW_TITLE", "")} {os.environ.get("BW_APP", "")}'.lower()
    ranked = sorted(((score(i, page, text), i) for i in logins(json.load(sys.stdin))),
                    key=lambda s: (-s[0], s[1]["name"].lower()))
    for s, i in ranked:
        site = host(i["uris"][0]) if i["uris"] else ""
        mark = "●" if s >= 3 else " "
        line = f'{mark} {i["name"]}  ·  {i["username"]}' + (f"  ·  {site}" if site else "")
        print(f"{s}\t{i['id']}\t{line.replace(chr(9), ' ')}")


if __name__ == "__main__":
    main()

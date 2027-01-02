import json, urllib.request

for REPO, prefix, keys in [
    ("go-musicfox/netease-music", "service/", ("msg", "notice", "event", "comment", "user_detail")),
    ("hcanyz/flutter-netease-music-api", "lib/", ("event", "notice", "msg", "user_detail")),
]:
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/git/trees/HEAD?recursive=1", headers={"User-Agent": "wb"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = json.load(r)
    print("==", REPO)
    for x in data.get("tree", []):
        p = x["path"]
        if p.startswith(prefix) and any(k in p.lower() for k in keys):
            print(p)

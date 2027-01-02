import json, urllib.request

REPO = "campanula-music/hana-music-api"
req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/git/trees/HEAD?recursive=1", headers={"User-Agent": "wb"})
with urllib.request.urlopen(req, timeout=60) as r:
    data = json.load(r)
for x in data.get("tree", []):
    p = x["path"]
    if any(k in p.lower() for k in ("msg", "notice", "event", "user_detail", "recommend")):
        print(p)

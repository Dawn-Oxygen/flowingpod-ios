import json, urllib.request

for REPO in ["2061360308/NeteaseCloudMusicApi_V8"]:
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/git/trees/HEAD?recursive=1", headers={"User-Agent": "wb"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = json.load(r)
    print("total", len(data.get("tree", [])), "truncated", data.get("truncated"))
    for x in data.get("tree", []):
        p = x["path"]
        low = p.lower()
        if any(k in low for k in ("msg", "notice", "event", "user_detail", "recommend_song", "comment_event")):
            print(p)

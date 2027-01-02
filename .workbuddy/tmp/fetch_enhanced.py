import json, urllib.request

REPO = "NeteaseCloudMusicApiEnhanced/api-enhanced"
req = urllib.request.Request(
    f"https://api.github.com/repos/{REPO}/git/trees/master?recursive=1",
    headers={"User-Agent": "wb"},
)
with urllib.request.urlopen(req, timeout=60) as r:
    data = json.load(r)
paths = [x["path"] for x in data.get("tree", [])]
print("total", len(paths), "truncated", data.get("truncated"))
open(".workbuddy/tmp/enhanced_tree.json", "w", encoding="utf-8").write(json.dumps(paths))
for p in paths:
    low = p.lower()
    if any(k in low for k in ("upload", "image", "cloud", "search", "comment", "event")):
        if p.endswith(".js"):
            print(p)

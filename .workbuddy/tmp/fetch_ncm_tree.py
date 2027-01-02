import json, urllib.request

req = urllib.request.Request(
    "https://api.github.com/repos/Binaryify/NeteaseCloudMusicApi/git/trees/master?recursive=1",
    headers={"User-Agent": "wb"},
)
with urllib.request.urlopen(req, timeout=60) as r:
    data = json.load(r)
paths = [x["path"] for x in data.get("tree", []) if x["path"].startswith("module/")]
open(".workbuddy/tmp/ncm_tree.json", "w", encoding="utf-8").write(json.dumps(paths))
for p in paths:
    if any(k in p for k in ("upload", "image", "cloud", "search", "nos", "comment", "event")):
        print(p)

import json, urllib.request

REPO = "chaunsin/netease-cloud-music"
req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/git/trees/HEAD?recursive=1", headers={"User-Agent": "wb"})
with urllib.request.urlopen(req, timeout=60) as r:
    data = json.load(r)
for x in data.get("tree", []):
    p = x["path"]
    low = p.lower()
    if "event" in low or "comment" in low or "upload" in low or "img" in low:
        print(p)

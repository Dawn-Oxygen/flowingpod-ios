import json, urllib.request

REPO = "XiaoMengXinX/Music163Api-Go"
req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/git/trees/HEAD?recursive=1", headers={"User-Agent": "wb"})
with urllib.request.urlopen(req, timeout=60) as r:
    data = json.load(r)
for x in data.get("tree", []):
    p = x["path"]
    if "nos" in p.lower() or "upload" in p.lower() or "comment" in p.lower() or "event" in p.lower():
        print(p)

import json, urllib.request

REPO = "youshen2/MeloX"
req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/git/trees/HEAD?recursive=1", headers={"User-Agent": "wb"})
with urllib.request.urlopen(req, timeout=60) as r:
    data = json.load(r)
for x in data.get("tree", []):
    p = x["path"]
    if p.startswith("MeloX/") and ("Social" in p or "Message" in p or "Notice" in p or "Comment" in p or "Event" in p or "Moment" in p or "User" in p) and p.endswith(".swift"):
        print(p)

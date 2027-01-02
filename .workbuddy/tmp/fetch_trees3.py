import json, urllib.request

for REPO, keys in [
    ("youshen2/MeloX", ("notice", "notification", "moment", "event", "activity")),
    ("SPlayer-Dev/SPlayer-Next", ("notice", "notification", "moment", "event", "comment", "message")),
]:
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/git/trees/HEAD?recursive=1", headers={"User-Agent": "wb"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = json.load(r)
    print("==", REPO)
    for x in data.get("tree", []):
        p = x["path"]
        low = p.lower()
        if any(k in low for k in keys) and (p.endswith(".swift") or p.endswith(".ts")):
            if "MeloXDesktop" in p:
                continue
            print(p)

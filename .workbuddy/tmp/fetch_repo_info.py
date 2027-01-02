import json, urllib.request

for repo in ["NeteaseCloudMusicApiEnhanced/api-enhanced", "SPlayer-Dev/ncm-api-rs"]:
    req = urllib.request.Request(
        f"https://api.github.com/repos/{repo}",
        headers={"User-Agent": "wb"},
    )
    with urllib.request.urlopen(req, timeout=60) as r:
        data = json.load(r)
    print(repo, "default_branch:", data.get("default_branch"))

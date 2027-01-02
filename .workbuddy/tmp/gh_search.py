import json, subprocess, sys, urllib.parse, urllib.request

tok = subprocess.run(["python", "-u", ".workbuddy/tmp/gettok.py"], capture_output=True, text=True).stdout.strip()
q = sys.argv[1]
url = "https://api.github.com/search/code?q=" + urllib.parse.quote(q) + "&per_page=10"
req = urllib.request.Request(url, headers={"Authorization": f"Bearer {tok}", "Accept": "application/vnd.github+json", "User-Agent": "wb"})
try:
    with urllib.request.urlopen(req, timeout=60) as r:
        data = json.load(r)
    print("total", data.get("total_count"))
    for item in data.get("items", []):
        print(item["repository"]["full_name"], item["path"])
except Exception as e:
    print("ERR", e)

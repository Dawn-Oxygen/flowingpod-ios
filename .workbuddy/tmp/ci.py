import json, subprocess, sys, urllib.request
tok = subprocess.run(["python","-u",".workbuddy/tmp/gettok.py"],capture_output=True,text=True).stdout.strip()
def api(path):
    req = urllib.request.Request("https://api.github.com"+path, headers={"Authorization":f"Bearer {tok}","Accept":"application/vnd.github+json","User-Agent":"wb"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)
runs = api("/repos/Dawn-Oxygen/flowingpod-ios/actions/runs?per_page=5")
for r in runs["workflow_runs"]:
    print(r["id"], r["name"], r["head_sha"][:7], r["status"], r["conclusion"], r["event"])
rid = runs["workflow_runs"][0]["id"]
jobs = api(f"/repos/Dawn-Oxygen/flowingpod-ios/actions/runs/{rid}/jobs")
for j in jobs["jobs"]:
    print(" job:", j["name"], j["status"], j["conclusion"])
    for s in j.get("steps", []):
        if s["conclusion"] not in ("success","skipped",None):
            print("   FAILED STEP:", s["name"], s["conclusion"])

import json, subprocess, sys, urllib.request

tok = subprocess.run(["python", "-u", ".workbuddy/tmp/gettok.py"], capture_output=True, text=True).stdout.strip()


def api(path):
    req = urllib.request.Request(
        "https://api.github.com" + path,
        headers={
            "Authorization": f"Bearer {tok}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "wb",
        },
    )
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


rid = sys.argv[1]
run = api(f"/repos/Dawn-Oxygen/flowingpod-ios/actions/runs/{rid}")
print("run", run["status"], run["conclusion"], run["head_sha"][:7], run["run_attempt"])
jobs = api(f"/repos/Dawn-Oxygen/flowingpod-ios/actions/runs/{rid}/jobs")["jobs"]
for j in jobs:
    print("job:", j["name"], j["status"], j["conclusion"], "id", j["id"])
    for s in j.get("steps", []):
        if s["conclusion"] not in ("success", "skipped", None):
            print("   FAILED STEP:", s["name"], s["conclusion"])

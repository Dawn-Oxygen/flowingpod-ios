import json
import subprocess
import sys
import time

SHA = sys.argv[1]
REPO = "Dawn-Oxygen/flowingpod-ios"
MAX_RERUNS = 5

p = subprocess.run(
    ["git", "credential", "fill"],
    input="protocol=https\nhost=github.com\n\n",
    text=True,
    capture_output=True,
)
creds = dict(line.split("=", 1) for line in p.stdout.splitlines() if "=" in line)
TOKEN = creds.get("password", "")


def sh(args):
    return subprocess.run(args, text=True, capture_output=True, timeout=180)


def api(url, method="GET"):
    for _ in range(5):
        args = ["curl", "-s", "--max-time", "60", "--retry", "3"]
        if method != "GET":
            args += ["-X", method, "-o", "/dev/null", "-w", "%{http_code}"]
        args += [
            "-H",
            f"Authorization: Bearer {TOKEN}",
            "-H",
            "Accept: application/vnd.github+json",
            url,
        ]
        out = sh(args).stdout
        if method != "GET":
            return out
        try:
            return json.loads(out)
        except Exception:
            time.sleep(3)
    raise RuntimeError(f"API failed: {url}")


run_id = None
for _ in range(40):
    data = api(
        f"https://api.github.com/repos/{REPO}/actions/runs?head_sha={SHA}&event=push"
    )
    runs = data.get("workflow_runs", [])
    if runs:
        run_id = runs[0]["id"]
        break
    time.sleep(3)

if not run_id:
    print("NO_RUN_FOUND", flush=True)
    sys.exit(1)

print(f"Tracking run_id={run_id}", flush=True)
reruns = 0
last = ""
while True:
    run = api(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}")
    jobs = api(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}/jobs")["jobs"]
    summary = f"run={run['status']}/{run['conclusion']} | " + ", ".join(
        f"{j['name']}={j['status']}/{j['conclusion']}" for j in jobs
    )
    if summary != last:
        print(f"[{time.strftime('%H:%M:%S')}] {summary}", flush=True)
        last = summary
    if run["status"] == "completed":
        ios = [j for j in jobs if j["name"].startswith("Build iOS")]
        others_ok = all(
            j["conclusion"] in ("success", "skipped")
            for j in jobs
            if not j["name"].startswith("Build iOS")
        )
        queued_cancel = (
            run["conclusion"] != "success"
            and others_ok
            and ios
            and all(
                j["conclusion"] == "cancelled" and len(j.get("steps", [])) == 0
                for j in ios
            )
        )
        if queued_cancel and reruns < MAX_RERUNS:
            reruns += 1
            print(f"QUEUE_CANCEL: rerun #{reruns}", flush=True)
            code = api(
                f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}/rerun-failed-jobs",
                method="POST",
            )
            print(f"RERUN_HTTP {code}", flush=True)
            time.sleep(10)
            continue
        break
    time.sleep(25)

sys.exit(
    subprocess.run(
        [sys.executable, ".workbuddy/ci_poll.py", SHA],
    ).returncode
)

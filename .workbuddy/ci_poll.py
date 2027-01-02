import json
import os
import subprocess
import sys
import time
import zipfile
import io

SHA = sys.argv[1]
REPO = "Dawn-Oxygen/flowingpod-ios"


def sh(args, inp=None):
    return subprocess.run(args, input=inp, text=True, capture_output=True, timeout=180)


p = sh(["git", "credential", "fill"], "protocol=https\nhost=github.com\n\n")
creds = dict(line.split("=", 1) for line in p.stdout.splitlines() if "=" in line)
TOKEN = creds.get("password", "")


def api_json(url):
    for _ in range(5):
        out = sh([
            "curl", "-s", "--max-time", "60", "--retry", "3",
            "-H", f"Authorization: Bearer {TOKEN}",
            "-H", "Accept: application/vnd.github+json",
            url,
        ]).stdout
        try:
            return json.loads(out)
        except Exception:
            time.sleep(3)
    raise RuntimeError(f"API JSON failed: {url}")


def download(url, dest):
    for attempt in range(6):
        r = sh([
            "curl", "-sL", "--max-time", "180", "--retry", "4",
            "--retry-all-errors", "-H", f"Authorization: Bearer {TOKEN}",
            "-o", dest, url,
        ])
        if r.returncode == 0 and os.path.getsize(dest) > 1000:
            return True
        time.sleep(3)
    return False


run_id = None
for _ in range(40):
    data = api_json(f"https://api.github.com/repos/{REPO}/actions/runs?head_sha={SHA}&event=push")
    runs = data.get("workflow_runs", [])
    if runs:
        run_id = runs[0]["id"]
        break
    time.sleep(3)

if not run_id:
    print("NO_RUN_FOUND", flush=True)
    sys.exit(1)

print(f"Tracking run_id={run_id}", flush=True)
seen_steps = set()
last_summary = ""
while True:
    run = api_json(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}")
    status, concl = run["status"], run["conclusion"]
    jobs = api_json(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}/jobs")["jobs"]
    job_desc = []
    for j in jobs:
        job_desc.append(f"{j['name']}={j['status']}/{j['conclusion']}")
        for s in j.get("steps", []):
            key = (j["name"], s["name"])
            if s["status"] == "completed" and s["conclusion"] not in ("success", "skipped") and key not in seen_steps:
                seen_steps.add(key)
                print(f"STEP_FAIL: {j['name']} -> {s['name']} ({s['conclusion']})", flush=True)
    summary = ", ".join(job_desc)
    if summary != last_summary:
        print(f"[{time.strftime('%H:%M:%S')}] run={status}/{concl} | {summary}", flush=True)
        last_summary = summary
    if status == "completed":
        if concl == "success":
            art = api_json(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}/artifacts")["artifacts"]
            for a in art:
                print(f"ARTIFACT: {a['name']} id={a['id']} size={a['size_in_bytes']}", flush=True)
                if a["name"] == "app-unsigned-ipa":
                    zip_path = os.path.join(os.environ.get("TEMP", "."), "ipa_artifact.zip")
                    if download(f"https://api.github.com/repos/{REPO}/actions/artifacts/{a['id']}/zip", zip_path):
                        with zipfile.ZipFile(zip_path) as z:
                            names = z.namelist()
                            target_member = "Runner-unsigned.ipa" if "Runner-unsigned.ipa" in names else names[0]
                            dest = r"D:\project\Runner-unsigned.ipa"
                            with z.open(target_member) as src, open(dest, "wb") as dst:
                                dst.write(src.read())
                        with zipfile.ZipFile(dest) as chk:
                            bad = chk.testzip()
                            has_info = "Payload/Runner.app/Info.plist" in chk.namelist()
                        print(f"IPA_SAVED: {dest} size={os.path.getsize(dest)} bad={bad} hasInfo={has_info}", flush=True)
                    else:
                        print("IPA_DOWNLOAD_FAILED", flush=True)
                        sys.exit(3)
        else:
            for j in jobs:
                if j["conclusion"] not in ("success", "skipped"):
                    log_path = os.path.join(os.environ.get("TEMP", "."), f"job_{j['id']}.log")
                    ok = download(f"https://api.github.com/repos/{REPO}/actions/jobs/{j['id']}/logs", log_path)
                    print(f"LOG_SAVED: {log_path} ok={ok}", flush=True)
                    if ok:
                        text = open(log_path, encoding="utf-8", errors="replace").read()
                        for line in text.splitlines():
                            if any(k in line for k in (
                                "error •", "warning •", "info •", "❌", "FAILED",
                                "Expected:", "Actual:", "Which:", "Error:", "error:",
                                "overflowed", "EXCEPTION CAUGHT", "Stack trace", ".dart:line",
                            )):
                                print("LOGLINE:", line[:450], flush=True)
        sys.exit(0 if concl == "success" else 2)
    time.sleep(25)

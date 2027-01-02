import json, subprocess, sys, time, urllib.request
tok = subprocess.run(["python","-u",".workbuddy/tmp/gettok.py"],capture_output=True,text=True).stdout.strip()
class StripAuth(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        n = super().redirect_request(req, fp, code, msg, headers, newurl)
        if "github.com" not in newurl:
            n.remove_header("Authorization"); n.remove_header("authorization")
        return n
opener = urllib.request.build_opener(StripAuth)
def raw(path):
    req = urllib.request.Request("https://api.github.com"+path, headers={"Authorization":f"Bearer {tok}","Accept":"application/vnd.github+json","User-Agent":"wb"})
    with opener.open(req, timeout=60) as r: return r.read()
rid = int(sys.argv[1]); target = sys.argv[2]
for i in range(110):
    jobs = json.loads(raw(f"/repos/Dawn-Oxygen/flowingpod-ios/actions/runs/{rid}/jobs"))["jobs"]
    j = next((x for x in jobs if x["name"].startswith(target)), None)
    if j and j["status"] == "completed":
        print("DONE", j["name"], j["conclusion"])
        for s in j.get("steps", []):
            if s["conclusion"] not in ("success","skipped"): print(" failed step:", s["name"], s["conclusion"])
        if j["conclusion"] != "success":
            data = raw(f"/repos/Dawn-Oxygen/flowingpod-ios/actions/jobs/{j['id']}/logs")
            txt = data.decode("utf-8-sig","replace")
            open(".workbuddy/tmp/ci_log.txt","w",encoding="utf-8").write(txt)
        break
    time.sleep(5)
else:
    print("TIMEOUT")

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
rid = int(sys.argv[1])
secs = int(sys.argv[2]) if len(sys.argv)>2 else 480
deadline = time.time() + secs
last = None
while time.time() < deadline:
    run = json.loads(raw(f"/repos/Dawn-Oxygen/flowingpod-ios/actions/runs/{rid}"))
    jobs = json.loads(raw(f"/repos/Dawn-Oxygen/flowingpod-ios/actions/runs/{rid}/jobs"))["jobs"]
    js = [f"{j['name']}={j['status']}/{j['conclusion']}" for j in jobs]
    line = f"{time.strftime('%H:%M:%S')} run={run['status']}/{run['conclusion']} | " + "; ".join(js)
    if line[9:] != last:
        print(line, flush=True); last = line[9:]
    if run["status"] == "completed":
        break
    time.sleep(20)

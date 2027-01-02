import subprocess, sys, urllib.request
tok = subprocess.run(["python","-u",".workbuddy/tmp/gettok.py"],capture_output=True,text=True).stdout.strip()
url = sys.argv[1]
req = urllib.request.Request(url, headers={"Authorization":f"Bearer {tok}","Accept":"application/vnd.github+json","User-Agent":"wb"})
opener = urllib.request.build_opener(urllib.request.HTTPRedirectHandler)
# first request without following to storage: use a handler that strips auth on cross-host
class StripAuth(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        n = super().redirect_request(req, fp, code, msg, headers, newurl)
        if "github.com" not in newurl:
            n.remove_header("Authorization")
            n.remove_header("authorization")
        return n
opener = urllib.request.build_opener(StripAuth)
with opener.open(req, timeout=60) as r:
    data = r.read()
open(sys.argv[2], "wb").write(data)
print(len(data))

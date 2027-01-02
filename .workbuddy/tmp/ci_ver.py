import json, subprocess, urllib.request as u, re, os
GCM = "C:/Users/Adminitrator/.workbuddy/binaries/PortableGit/versions/1.3.0/mingw64/bin/git-credential-manager.exe"
p = subprocess.run(["git", "-c", "credential.helper=", "-c", f"credential.helper=!{GCM}", "credential", "fill"],
                   input="protocol=https\nhost=github.com\nusername=Dawn-Oxygen\n\n", text=True, capture_output=True, timeout=30)
tok = dict(l.split("=", 1) for l in p.stdout.splitlines() if "=" in l).get("password", "")
H = {'User-Agent': 'x', 'Authorization': f'Bearer {tok}', 'Accept': 'application/vnd.github+json'}
jobs = json.loads(u.urlopen(u.Request('https://api.github.com/repos/Dawn-Oxygen/flowingpod-ios/actions/runs/53143596922/jobs', headers=H), timeout=30).read())
for j in jobs['jobs']:
    if j['name'] == 'Analyze & Test':
        jid = j['id']
print('analyze job', jid)
out = subprocess.run(['curl', '-sL', '--max-time', '60', '-H', f'Authorization: Bearer {tok}', f'https://api.github.com/repos/Dawn-Oxygen/flowingpod-ios/actions/jobs/{jid}/logs'], capture_output=True, text=True).stdout
open('.workbuddy/tmp/analyze.log', 'w', encoding='utf-8').write(out)
for line in out.splitlines():
    if re.search(r'Flutter \d|Dart \d|flutter-action|version', line, re.I):
        print(line[:200])

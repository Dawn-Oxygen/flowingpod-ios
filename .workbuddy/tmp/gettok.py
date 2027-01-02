import subprocess, sys
GCM = "C:/Users/Adminitrator/.workbuddy/binaries/PortableGit/versions/1.3.0/mingw64/bin/git-credential-manager.exe"
p = subprocess.run(["git", "-c", "credential.helper=", "-c", f"credential.helper=!{GCM}", "credential", "fill"],
                   input="protocol=https\nhost=github.com\nusername=Dawn-Oxygen\n\n", text=True, capture_output=True, timeout=30)
tok = dict(l.split("=", 1) for l in p.stdout.splitlines() if "=" in l).get("password", "")
print(tok)

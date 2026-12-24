import pathlib, subprocess, sys
root = pathlib.Path(__file__).resolve().parent.parent
for name in ("build.yml", "release-gate.yml", "qa-wave.yml"):
    src = root / "tools" / "wf" / name
    dst = root / ".github" / "workflows" / name
    dst.write_bytes(src.read_bytes())
subprocess.check_call(["git", "config", "user.name", "TypeBox CI"])
subprocess.check_call(["git", "config", "user.email", "typebox-ci@users.noreply.github.com"])
paths = [f".github/workflows/{n}" for n in ("build.yml", "release-gate.yml", "qa-wave.yml")]
subprocess.check_call(["git", "add", "--"] + paths)
subprocess.check_call(["git", "commit", "-m", "ci: wave workflows - audit-words gate, manifest staging, generic qa-wave, parameterized release-gate"])
subprocess.check_call(["git", "push", "origin", "HEAD:main"])

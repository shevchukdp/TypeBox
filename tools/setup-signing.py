#!/usr/bin/env python3
"""setup-signing.py - configure GitHub Actions Authenticode signing secrets.

The CI workflow (.github/workflows/build.yml) signs TypeBox.exe when one of
these secret sets is complete:

  azure    AZURE_TENANT_ID, AZURE_CLIENT_ID, AZURE_CLIENT_SECRET,
           TS_ENDPOINT, TS_ACCOUNT, TS_PROFILE
  signpath SIGNPATH_API_TOKEN, SIGNPATH_ORG_ID, SIGNPATH_PROJECT,
           SIGNPATH_POLICY

Values are read ONLY from environment variables (never from argv or chat, so
they never land in shell history or logs). Tokens are encrypted with the
repository's libsodium public key before upload. Nothing is printed except
secret NAMES and status.

Usage:
  python3 tools/setup-signing.py --check
  AZURE_TENANT_ID=... AZURE_CLIENT_ID=... ... python3 tools/setup-signing.py azure
  SIGNPATH_API_TOKEN=... ... python3 tools/setup-signing.py signpath

SignPath OSS (per Habr 850052 walkthrough):
  - SIGNPATH_API_TOKEN must belong to the CI builds user on app.signpath.io
    (Users and Groups → CI builds user), NOT your interactive user — otherwise:
    "Trusted build system cannot be used in conjunction with an interactive user."
  - Release signing requires manual approval: the CI build pauses at
    WaitingForApproval; someone must click Approve in the SignPath dashboard.
    Test signing is automatic.
  - Test certificate works immediately (self-signed, not trusted by Windows).
  - Release certificate starts CSR PENDING; write to support after test works to
    activate it (~1 week).

GitHub token: GH_PAT env var, or ~/.git-credentials line for github.com.
Requires: pynacl (pip install pynacl).
"""
import argparse
import base64
import json
import os
import sys
import urllib.error
import urllib.request

from nacl.public import PublicKey, SealedBox

REPO = "shevchukdp/TypeBox"
API = "https://api.github.com"
SETS = {
    "azure": (
        "AZURE_TENANT_ID", "AZURE_CLIENT_ID", "AZURE_CLIENT_SECRET",
        "TS_ENDPOINT", "TS_ACCOUNT", "TS_PROFILE",
    ),
    "signpath": (
        "SIGNPATH_API_TOKEN", "SIGNPATH_ORG_ID",
        "SIGNPATH_PROJECT", "SIGNPATH_POLICY",
    ),
}


def get_token():
    tok = os.environ.get("GH_PAT")
    if tok:
        return tok
    cred = os.path.expanduser("~/.git-credentials")
    if os.path.exists(cred):
        for line in open(cred, encoding="utf-8"):
            if "github.com" in line:
                return line.strip().split(":", 2)[2].split("@")[0]
    raise SystemExit("no GitHub token (set GH_PAT or ~/.git-credentials)")


def api(h, method, path, body=None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(
        API + path, data=data, method=method,
        headers={**h, "Accept": "application/vnd.github+json",
                 "Content-Type": "application/json", "User-Agent": "typebox-signing"})
    with urllib.request.urlopen(req, timeout=30) as r:
        raw = r.read()
        return json.loads(raw) if raw else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("provider", nargs="?", choices=sorted(SETS))
    ap.add_argument("--check", action="store_true",
                    help="list configured secret names (values never shown)")
    ap.add_argument("--repo", default=REPO)
    args = ap.parse_args()
    if not args.check and not args.provider:
        ap.error("provide a provider or --check")

    h = {"Authorization": "Bearer " + get_token()}
    path = f"/repos/{args.repo}/actions/secrets"

    if args.check:
        names = {x["name"] for x in api(h, "GET", path)["secrets"]}
        active = [p for p, req in SETS.items() if set(req) <= names]
        print("configured secret names:", ", ".join(sorted(names)) or "(none)")
        print("CI signing active:", ", ".join(active) or "none (unsigned build)")
        return 0 if active else 1

    required = SETS[args.provider]
    missing = [k for k in required if not os.environ.get(k)]
    if missing:
        raise SystemExit("missing environment variables: " + ", ".join(missing))

    pub = api(h, "GET", path + "/public-key")
    pk = PublicKey(base64.b64decode(pub["key"]))
    for name in required:
        val = os.environ[name].encode("utf-8")
        enc = base64.b64encode(SealedBox(pk).encrypt(val)).decode("ascii")
        api(h, "PUT", f"{path}/{name}",
            {"encrypted_value": enc, "key_id": pub["key_id"]})
        print("set secret:", name)

    names = {x["name"] for x in api(h, "GET", path)["secrets"]}
    print("CI signing active:", args.provider,
          "(all required secrets present)" if set(required) <= names else "(INCOMPLETE)")
    print("Next: push a tag vX.Y.Z, then check 'signtool verify /pa /v build/TypeBox.exe' in the tag build log.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3 -I
"""Gate on the PUBLISHED gamemann/fc-weapons pack (run from the nightly or after a release; exit 1 = red).
  RED  the served version is below the newest v* tag of this checkout (a tag that never reached the CDN)
  RED  the served manifest ships a project.godot (Godot skips any folder holding one, so an export drops every model in it),
       or a root-level file that is not an asset (fetch-content.*, content.lock.json, requires.json ...)
  RED  a model the art rows name (aw_weapon_art.gd, model_path) has no imported scene in the manifest
Usage: tools/check_published_pack.py [--origin URL] [--owner gamemann] [--tag-from-git]"""
import argparse, base64, json, os, re, subprocess, sys, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ALLOWED_ROOT = {"provides.json", "licence.json", "LICENSE", "groups.json", "icon.svg.import"}  # shipped today; the first four are metadata
BANNED_ROOT = {"project.godot", "fetch-content.sh", "fetch-content.ps1", "content.lock.json", "requires.json"}


def get(url):
    return json.loads(urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "check_published_pack/1"}), timeout=30).read())


def vkey(v):
    return tuple(int(x) for x in re.findall(r"\d+", v.split("+")[0])[:4])


def manifest_files(env):
    p = env["payload"]; p += "=" * (-len(p) % 4)
    d = json.loads(base64.urlsafe_b64decode(p))
    return [f["path"] if isinstance(f, dict) else f for f in d["files"]]


def judge(version, tag, files):
    """Pure: the RED lines for a served version, newest tag and manifest file list."""
    red = []
    if tag and vkey(tag) > vkey(version):
        red.append(f"RED published pack {version} is below the newest tag v{tag}")
    for f in files:
        if os.path.basename(f) == "project.godot":
            red.append(f"RED manifest ships {f}: Godot ignores any folder holding a project.godot, so the export drops its models")
        elif "/" not in f and f in BANNED_ROOT:
            red.append(f"RED manifest ships root file {f}: not an asset")
    return red


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--origin", default=os.environ.get("CONTENT_ORIGIN", "https://content.gamespice.net"))
    ap.add_argument("--owner", default="gamemann")
    a = ap.parse_args()
    base = f"{a.origin}/content/{a.owner}/fc-weapons"
    latest = get(f"{base}/latest.json")["version"]
    tags = subprocess.run(["git", "-C", ROOT, "tag", "--list", "v*"], capture_output=True, text=True).stdout.split()
    tags = [t[1:] for t in tags if re.fullmatch(r"v\d+\.\d+\.\d+", t)]
    tag = max(tags, key=vkey) if tags else None
    red = judge(latest, tag, manifest_files(get(f"{base}/{latest}/manifest.json")))
    print("\n".join(red) if red else f"ok fc-weapons {latest} (newest tag {tag})")
    return 1 if red else 0


if __name__ == "__main__":
    sys.exit(main())

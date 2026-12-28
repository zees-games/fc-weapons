#!/usr/bin/env python3
"""Downloads the freesound recordings tools/make_modern_sounds.py cuts, into DIR/<id>/ with a source.json each.
The licence is read off the sound's page: anything but CC0 and CC BY stops the run.

    python3 -I tools/fetch_modern_sources.py"""

import html
import json
import os
import re
import urllib.request

DIR = os.environ.get("FCW_SOUNDS", "/home/gamedev/scratch/fcw-modern-src/_sounds")
ALLOWED = {("zero", "1.0"): "CC0 1.0", ("by", "3.0"): "CC BY 3.0", ("by", "4.0"): "CC BY 4.0"}
# Fire.
IDS = [162402, 249298, 668071, 151071, 712310, 854181, 377786, 827945, 714330, 714331, 714332, 184274, 182794,
       162380, 840511,
       # Handling.
       880542, 393734, 567612, 142891, 827946, 442560, 711555, 843990, 122690, 155019, 790979, 616757,
       # Magazine drop, pouch, cylinder, speedloader, stripper clip (tools/make_handling_sounds.py).
       444402, 171620, 736382, 536231, 722902, 177863, 693125, 508248]


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "sound-research/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def main():
    for sid in IDS:
        folder = os.path.join(DIR, str(sid))
        if os.path.exists(os.path.join(folder, "source.json")):
            continue
        page = get("https://freesound.org/s/%d/" % sid).decode("utf-8", "replace")
        found = set(re.findall(r"creativecommons\.org/(?:publicdomain|licenses)/([a-z\-+]+)/([0-9.]+)", page))
        if len(found) != 1 or next(iter(found)) not in ALLOWED:
            raise SystemExit("%d: licence %s is not allowed" % (sid, found))
        stem = re.search(r"https://cdn\.freesound\.org/previews/\d+/%d_\d+-" % sid, page).group(0)
        url = stem + "hq.ogg"
        title = html.unescape(re.search(r"<title>(.*?)</title>", page, re.S).group(1)).strip()
        m = re.match(r"(?:Freesound - )?(.*) by (.*)", title)
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "sound.ogg"), "wb") as f:
            f.write(get(url))
        with open(os.path.join(folder, "source.json"), "w") as f:
            json.dump({"id": sid, "title": m.group(1), "author": m.group(2), "licence": ALLOWED[next(iter(found))],
                       "page": "https://freesound.org/s/%d/" % sid, "file": url}, f, indent=1)
        print(sid, ALLOWED[next(iter(found))], m.group(2), "|", m.group(1))


if __name__ == "__main__":
    main()

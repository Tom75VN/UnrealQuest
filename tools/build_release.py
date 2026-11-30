"""Build and check the release archive: unrealQuest.zip, unzipping to unrealQuest/.

    python -B tools/build_release.py v<VERSION> [--out DIR]
    python -B tools/build_release.py --check FILE.zip

The archive holds one top folder spelled exactly like the .toc and every
texture path in the Lua. Windows hides a case mismatch; the Android client
does not. 0.7.0 shipped UnrealQuest/ while its Lua asked for unrealQuest.

Builds from a commit or tag, never from the working tree.
"""

import argparse
import hashlib
import os
import re
import subprocess
import sys
import zipfile

ADDON = "unrealQuest"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BACKSLASH = chr(92)
# "Interface\\AddOns\\<folder>\\<path>" as written in Lua source.
TEXTURE_PATH = re.compile(
    r'"Interface[\\]{2}AddOns[\\]{2}(unrealquest)[\\]{2}([^"\n]*)"', re.I)


def problems(archive):
    found = []
    with zipfile.ZipFile(archive) as bundle:
        names = bundle.namelist()
        files = set(name for name in names if not name.endswith("/"))
        tops = sorted(set(name.split("/")[0] for name in names))
        if tops != [ADDON]:
            found.append("top folder must be %s only, found %s" % (ADDON, tops))
            return found

        seen = {}
        for name in sorted(files):
            other = seen.setdefault(name.lower(), name)
            if other != name:
                found.append("same name twice, case aside: %s / %s" % (other, name))

        toc = "%s/%s.toc" % (ADDON, ADDON)
        tocs = [name for name in files if name.count("/") == 1 and name.lower().endswith(".toc")]
        if tocs != [toc]:
            found.append("expected only %s, found %s" % (toc, tocs))
            return found

        paths = 0
        for line in bundle.read(toc).decode("utf-8-sig").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            entry = "%s/%s" % (ADDON, line.replace(BACKSLASH, "/"))
            if entry not in files:
                found.append(".toc entry missing or wrong case: %s" % line)
                continue
            for folder, rest in TEXTURE_PATH.findall(bundle.read(entry).decode("utf-8-sig")):
                paths += 1
                wanted = "%s/%s" % (folder, rest.replace(BACKSLASH * 2, "/"))
                # A prefix: some paths get a suffix appended at runtime.
                if not any(name.startswith(wanted) for name in files):
                    found.append("%s: texture path missing or wrong case: %s" % (line, wanted))
        if paths == 0:
            found.append("no texture path found in the Lua; the check itself is broken")
    return found


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("ref", nargs="?", help="commit or tag to package")
    parser.add_argument("--out", default=".", help="folder for %s.zip" % ADDON)
    parser.add_argument("--check", metavar="ZIP", help="check an existing archive only")
    args = parser.parse_args()

    if args.check:
        archive = args.check
    elif args.ref:
        os.makedirs(args.out, exist_ok=True)
        archive = os.path.abspath(os.path.join(args.out, ADDON + ".zip"))
        subprocess.run(["git", "archive", "--format=zip", "--prefix=%s/" % ADDON,
                        "-o", archive, args.ref], cwd=ROOT, check=True)
    else:
        parser.error("give a tag or commit, or --check ZIP")

    found = problems(archive)
    if found:
        for line in found:
            print("FAIL  " + line)
        if not args.check:
            os.remove(archive)
        return 1
    with open(archive, "rb") as handle:
        digest = hashlib.sha256(handle.read()).hexdigest()
    print("OK  %s unzips to %s/\n    sha256 %s" % (archive, ADDON, digest))
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Every text the app, its plugins and its extensions show has its Italian, with the same %@ and %lld in it.

The compiler lists the texts it looks up (the same list Xcode uses), so this needs the Swift compiler: scripts/check_words.py
"""
import concurrent.futures, glob, json, os, re, subprocess, sys, tempfile

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
# The macros of SwiftUI come with Xcode, not with the command line tools
if "Xcode" not in os.environ.get("DEVELOPER_DIR", "") and os.path.isdir("/Applications/Xcode.app"):
    os.environ.pop("SDKROOT", None)
    os.environ["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
SPEC = re.compile(r"%(?:(\d+)\$)?(?:\.\d+)?(lld|@|f|d|%)")
SHARED = sorted(glob.glob("Shared/*.swift"))
API = ["ExtensionAPI/NotcholinoExtensionAPI.swift"]
# Shown as they are: names, and what is only made of figures and signs
SAME = re.compile(r"^(https?://\S+|)$")


def table(path):
    out = subprocess.run(["plutil", "-convert", "json", "-o", "-", path], capture_output=True, check=True).stdout
    return json.loads(out)


def looked_up(name, sources, work):
    folder = os.path.join(work, name)
    os.makedirs(folder)
    sources = [os.path.abspath(s) for s in sources]
    r = subprocess.run(["swiftc", "-c", "-Onone", "-parse-as-library", "-module-name", "W" + name.replace("-", "_"), "-target", "arm64-apple-macos14.0",
                        "-module-cache-path", os.path.join(work, "modules"), "-emit-localized-strings", "-emit-localized-strings-path", folder, *sources],
                       cwd=folder, capture_output=True, text=True)
    if r.returncode:
        return name, None, "; ".join(re.findall("error: .*", r.stderr)[:3])
    keys = set()
    for f in glob.glob(folder + "/*.stringsdata"):
        for t in json.load(open(f)).get("tables", {}).values():
            keys |= {e["key"] for e in t}
    return name, keys, ""


def kinds(text):
    """What each argument is, in the order of the arguments: "%2$@ %1$lld" is [lld, @]"""
    found = [(int(n) if n else None, k) for n, k in SPEC.findall(text) if k != "%"]
    return [k for _, k in sorted(((n or i + 1), k) for i, (n, k) in enumerate(found))]


def main():
    italian = table("Notcholino/it.lproj/Localizable.strings")
    problems = [f"not the same arguments: {k!r} = {v!r}" for k, v in italian.items() if kinds(k) != kinds(v)]
    raw = open("Notcholino/it.lproj/Localizable.strings").read()
    keys = re.findall(r'^"((?:[^"\\]|\\.)*)" = ', raw, re.M)
    problems += [f"written twice: {k!r}" for k in sorted({k for k in keys if keys.count(k) > 1})]

    parts = {"app": glob.glob("Notcholino/*.swift") + SHARED + API + ["extensions/notchy/NotchyUnderstanding.swift"]}
    for d in sorted(glob.glob("plugins/*/") + glob.glob("extensions/*/")):
        n = d.split("/")[1]
        if n != "hello":  # the example for developers
            parts[n] = glob.glob(d + "*.swift") + SHARED + (API if d.startswith("extensions") else [])
    with tempfile.TemporaryDirectory() as work, concurrent.futures.ThreadPoolExecutor(4) as pool:
        for name, found, error in pool.map(lambda p: looked_up(p[0], p[1], work), parts.items()):
            if found is None:
                problems.append(f"{name} did not compile: {error}")
                continue
            for k in sorted(found):
                if k not in italian and re.search("[A-Za-z]{2}", SPEC.sub("", k)) and not SAME.match(k):
                    problems.append(f"{name}: no Italian for {k!r}")
    # The words of the store
    for f in sorted(glob.glob("plugins/*/plugin.json") + glob.glob("extensions/*/plugin.json")):
        d = json.load(open(f))
        if d["id"] == "hello":
            continue
        for text in [d["description"], d.get("details"), d.get("permissions"), d.get("category"), *d.get("features", []), *d.get("capabilities", [])]:
            if text and text not in italian and text not in ("AI",):
                problems.append(f"{f}: no Italian for {text!r}")
    for f in sorted(glob.glob("themes/*/theme.json")):
        if (text := json.load(open(f))["description"]) not in italian:
            problems.append(f"{f}: no Italian for {text!r}")
    # The theme built into the app, written as plain text because plugins share the file
    for text in re.findall(r'description: "([^"]+)"', open("Shared/LevelTheme.swift").read()):
        if text not in italian:
            problems.append(f"Shared/LevelTheme.swift: no Italian for {text!r}")
    print("\n".join(problems) or f"{len(italian)} texts in Italian, none missing")
    return 1 if problems else 0


sys.exit(main())

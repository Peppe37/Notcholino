#!/usr/bin/env python3
"""Checks every plugin and extension before a pull request is merged:  python3 scripts/check_plugins.py

It makes sure each one can be shown in the store and released (the fields of plugin.json, a CHANGELOG section for the current
version, the pictures, the target), and that what comes from the community is safe to review: its maker is named, nobody
pretends to be the project, what its source can do is declared, and nothing tries to hide what the code does.
Exits with 1 on any problem."""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import store_items

ROOT = store_items.ROOT
CATEGORIES = {"System", "Productivity", "Utilities", "Network", "Privacy", "Media", "Fun", "AI"}
errors = []


def fail(item, msg):
    errors.append(f"{item}: {msg}")
    print(f"FAIL {item}: {msg}")


project = open(os.path.join(ROOT, "project.yml")).read()
targets_file = os.path.join(ROOT, "community", "targets.yml")
targets = open(targets_file).read() if os.path.isfile(targets_file) else ""
ids, names, targets_seen = set(), set(), set()
count = 0

for it in store_items.items():
    name, folder, official, kind, m = it["name"], it["dir"], it["official"], it["kind"], it["meta"]
    label = it["rel"]
    count += 1
    if m is None:
        fail(label, "plugin.json is not valid JSON"); continue

    for key in ("id", "target", "name", "description", "author", "icon", "version", "apiVersion"):
        if not m.get(key): fail(label, f"plugin.json needs \"{key}\"")
    if m.get("id") != name: fail(label, f"id \"{m.get('id')}\" must be the folder name")
    if not re.fullmatch(r"[a-z][a-z0-9]{1,23}", str(m.get("id", ""))): fail(label, "id: 2 to 24 lowercase letters and digits, starting with a letter")
    if m.get("id") in ids: fail(label, "id used twice (ids are shared by plugins and extensions)")
    ids.add(m.get("id"))
    if str(m.get("name", "")).lower() in names: fail(label, "another item already has this name")
    names.add(str(m.get("name", "")).lower())
    if m.get("target") in targets_seen: fail(label, "target used twice")
    targets_seen.add(m.get("target"))
    if (m.get("kind") or kind) != kind: fail(label, f"\"kind\" must be \"{kind}\" here")
    if not re.fullmatch(r"\d+\.\d+\.\d+(-alpha|-beta)?", str(m.get("version", ""))): fail(label, "version must look like 0.1.0-alpha")
    if len(m.get("description", "")) > 140: fail(label, "description is the one line of the store: keep it under 140 characters")
    if m.get("category") not in CATEGORIES: fail(label, f"category must be one of {sorted(CATEGORIES)}")
    tags = m.get("tags") or []
    if len(tags) < 3 or any(not isinstance(t, str) or t != t.lower() for t in tags): fail(label, "tags: at least 3 lowercase keywords people may search for")
    if "warning" in m and len(m["warning"]) < 20: fail(label, "warning: say what the problem is and how to get out of it")
    if len(m.get("details", "")) < 80: fail(label, "details: a paragraph about it (at least 80 characters)")
    if len(m.get("features") or []) < 2: fail(label, "features: at least 2 short points")
    if not m.get("permissions"): fail(label, "permissions: say what it needs (\"No permission needed.\" is an answer)")
    main_file = f"{m.get('target', name)}{'Extension' if kind == 'extension' else 'Plugin'}.swift"
    if not os.path.isfile(os.path.join(folder, main_file)): fail(label, f"missing {main_file}")
    log = os.path.join(folder, "CHANGELOG.md")
    if not os.path.isfile(log) or f"## [{m.get('version')}]" not in open(log).read(): fail(label, f"CHANGELOG.md needs a section \"## [{m.get('version')}]\"")
    media = os.path.join(folder, "media")
    shots = os.listdir(media) if os.path.isdir(media) else []
    if not shots: fail(label, "media/: add at least one screenshot (PNG or JPEG)")
    for f in shots:
        if os.path.getsize(os.path.join(media, f)) > 600_000: fail(label, f"media/{f} is over 600 KB")

    found, bad = store_items.scan(folder)
    if official:
        if f"\n  {m.get('target')}:" not in project: fail(label, f"project.yml has no target \"{m.get('target')}\"")
        else:
            # The bundle takes its version from project.yml: a release stops when the two differ
            built = re.search(r'MARKETING_VERSION: "?([^"\n]+)', project.split(f"\n  {m.get('target')}:", 1)[1])
            if not built or built.group(1) != m.get("version"): fail(label, f"project.yml: MARKETING_VERSION of {m.get('target')} must be \"{m.get('version')}\"")
        continue

    # --- Community items: made by someone else, so everything has to be visible to the reviewer ---
    pub = m.get("publisher") or {}
    if not pub.get("name") or not pub.get("github"): fail(label, "publisher: {\"name\": ..., \"github\": ...} is required: the store shows who made it")
    if re.search(r"notcholino", " ".join([str(m.get("name", "")), str(m.get("id", "")), str(pub.get("name", "")), str(m.get("author", ""))]), re.I):
        fail(label, "the name of the project is reserved for what the project itself makes: choose a name without it")
    if m.get("official"): fail(label, "\"official\" is set by the store, not by the item")
    if not m.get("principalClass"): fail(label, "principalClass: the @objc name of your principal class")
    for f in ("project.yml",):
        if os.path.isfile(os.path.join(folder, f)): fail(label, f"{f} is not allowed here: the build target is generated")
    declared = set(m.get("capabilities") or [])
    unknown = declared - set(store_items.CAPABILITIES)
    if unknown: fail(label, f"unknown capabilities {sorted(unknown)}; choose from {sorted(store_items.CAPABILITIES)}")
    for cap in found:
        if cap not in declared: fail(label, f"the source uses something that needs \"{cap}\" but plugin.json does not declare it in \"capabilities\"")
    for cap in declared - set(found):
        fail(label, f"\"{cap}\" is declared but the source does not use it: declare only what it does")
    for why in bad: fail(label, f"not allowed in community code: it {why}")
    for f in os.listdir(folder):
        p = os.path.join(folder, f)
        if os.path.islink(p): fail(label, f"{f} is a link: not allowed")
        if os.path.isfile(p) and f.endswith((".sh", ".py", ".rb", ".pl", ".command", ".dylib", ".a", ".so", ".framework")): fail(label, f"{f}: no scripts or binaries, only Swift source")
    for dirpath, _, files in os.walk(folder):
        for f in files:
            if f.endswith((".dylib", ".a", ".so", ".o")) or (os.access(os.path.join(dirpath, f), os.X_OK) and not f.endswith((".swift", ".md", ".json", ".png", ".jpg", ".jpeg", ".webp"))):
                fail(label, f"{os.path.relpath(os.path.join(dirpath, f), folder)}: binaries and executable files are not allowed")

# Themes: only colors and sizes, and always readable
def luminance(color):
    channels = [int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    r, g, b = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    a, b = sorted((luminance(a), luminance(b)), reverse=True)
    return (a + 0.05) / (b + 0.05)


THEME_KEYS = {"id", "name", "description", "author", "version", "minAppVersion", "surface", "wave", "dotSize", "dotGap", "pixel", "effects", "colors", "hours"}
THEME_EFFECTS = {"snow", "leaves", "petals", "bats", "fireflies", "stars", "lights", "fireworks", "eggs"}
THEME_COLORS = {"accent", "onAccent", "ink", "secondary", "card", "raised", "calm"}
themes_dir = os.path.join(ROOT, "themes")
themes = [d for d in sorted(os.listdir(themes_dir)) if os.path.isdir(os.path.join(themes_dir, d))] if os.path.isdir(themes_dir) else []
for name in themes:
    label = f"themes/{name}"
    if os.listdir(os.path.join(themes_dir, name)) != ["theme.json"]: fail(label, "holds one file, theme.json")
    try:
        t = json.load(open(os.path.join(themes_dir, name, "theme.json"), encoding="utf-8"))
    except (OSError, ValueError):
        fail(label, "theme.json is missing or not valid JSON"); continue
    if t.get("id") != name or name == "liquid" or not re.fullmatch(r"[a-z][a-z0-9]{1,23}", name): fail(label, "id: the folder name, 2 to 24 lowercase letters and digits, and not \"liquid\"")
    for key in ("name", "description", "author", "version", "minAppVersion"):
        if not t.get(key): fail(label, f"theme.json needs \"{key}\"")
    if not re.fullmatch(r"\d+\.\d+\.\d+", str(t.get("version", ""))): fail(label, "version must look like 1.0.0")
    if len(t.get("description", "")) > 90: fail(label, "description: one line, under 90 characters")
    if t.get("surface") not in ("liquid", "dots"): fail(label, "surface: \"liquid\" or \"dots\"")
    if set(t) - THEME_KEYS: fail(label, f"unknown keys {sorted(set(t) - THEME_KEYS)}")
    if t.get("surface") == "dots" and "pixel" in t: fail(label, "pixel: only for \"liquid\"")
    if "pixel" in t and t["pixel"] not in range(2, 9): fail(label, "pixel: a whole number from 2 to 8")
    hours = t.get("hours")
    if hours is not None:
        times = [h.get("at") for h in hours] if isinstance(hours, list) and all(isinstance(h, dict) for h in hours) else []
        if not times or any(isinstance(a, bool) or not isinstance(a, (int, float)) or not 0 <= a < 24 for a in times) or any(a >= b for a, b in zip(times, times[1:])):
            fail(label, "hours: a list in order, each with \"at\" from 0 up to 24"); continue
        if any(set(h) - {"at", "colors", "effects"} for h in hours): fail(label, "hours: only \"at\", \"colors\" and \"effects\"")
    if any(not isinstance(e, list) or set(e) - THEME_EFFECTS for e in [t.get("effects", [])] + [h.get("effects", []) for h in hours or []]):
        fail(label, f"effects: a list of any of {sorted(THEME_EFFECTS)}")
    looks = [("", t.get("colors") or {})] + [(f" at {h['at']}", h.get("colors") or {}) for h in hours or []]
    if any(set(c) - {"top"} != THEME_COLORS or any(not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(v)) for v in c.values()) for _, c in looks):
        fail(label, f"colors: {sorted(THEME_COLORS)} and, if you like, top, each like #FF8A2A"); continue
    # The colors on the way from one hour to the next have to be readable too
    timed = [(h["at"], h["colors"]) for h in hours or []]
    for (a, x), (b, y) in zip(timed, timed[1:] + [(timed[0][0] + 24, timed[0][1])] if timed else []):
        for i in range(1, 8):
            both = lambda k: (x.get(k, x["accent"]), y.get(k, y["accent"]))
            looks.append((f" at {(a + (b - a) * i / 8) % 24:.1f}", {k: "#" + "".join(f"{round(int(p[j:j+2], 16) + (int(q[j:j+2], 16) - int(p[j:j+2], 16)) * i / 8):02X}" for j in (1, 3, 5))
                                                                  for k in THEME_COLORS | {"top"} for p, q in [both(k)]}))
    for when, c in looks:
        for front, back, least in (("ink", "card", 7), ("ink", "raised", 7), ("secondary", "card", 4.5), ("onAccent", "accent", 4.5), ("onAccent", "top", 4.5), ("accent", "card", 3), ("ink", "calm", 3)):
            if back not in c: continue
            got = contrast(c[front], c[back])
            if got < least: fail(label, f"{front} on {back}{when} has a contrast of {got:.1f}, it needs {least}")

# The generated targets of the community items must be the ones in the repository
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_community_targets
if gen_community_targets.render() != targets:
    fail("community/targets.yml", "is out of date: run python3 scripts/gen_community_targets.py and commit it")

print()
if errors:
    print(f"{len(errors)} problem(s)"); sys.exit(1)
print(f"{count} plugins and extensions, {len(themes)} theme(s) checked: all good")

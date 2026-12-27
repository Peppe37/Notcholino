#!/bin/bash
# Records the preview video of the site and the README, in English and in Italian.
#
#   scripts/demo/film/film.sh [en|it]     one language, or both without it: docs/assets/notcholino-demo[-it].mp4
#
# The notch in it is the app's own view, compiled from this repository and running for real, in a window of its own: your Notcholino
# keeps running, and the mouse is not touched. The song, the event and the notes are made up, and a throwaway home folder keeps your
# settings and notes out of it. The plugins are the ones installed on this Mac; Jotter and Prompter are built here.
# The window stays in front for about 25 seconds for each language. It takes no clicks, and does not start while the Mac is in use.
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$HERE/../../.." && pwd)"
F="${FILM_DIR:-${TMPDIR:-/tmp}/notcholino-film}"; mkdir -p "$F"/{src,obj,plugins,none,ext}

# The app's code, with a few lines changed: a song and a calendar given by the scene, and a way back to the first page
cp -p "$ROOT"/Notcholino/*.swift "$ROOT"/Shared/*.swift "$ROOT"/ExtensionAPI/*.swift "$F/src/"
cd "$F/src"
patch_line() { grep -qE "$2" "$1" || { echo "film.sh: $1 has changed, look for: $2"; exit 1; }; sed -i '' -E "s/$2/$3/" "$1"; }
patch_line NotcholinoApp.swift '^@main$' ''
patch_line NotchWindowController.swift '@StateObject private var music +=  *MusicManager\(\)' '@StateObject private var music = demoMusic'
patch_line NotchWindowController.swift '^                activeTab = \.page\(id\)$' '                activeTab = id == "home" ? .home : .page(id)'
patch_line NotchWindowController.swift 'enabledTabs\.contains\(\.page\(id\)\) \|\|' 'id == "home" || enabledTabs.contains(.page(id)) ||'
# On a light background the cards would show for an instant before the black grows behind them
patch_line NotchWindowController.swift 'asymmetric\(insertion: \.opacity, removal: \.opacity\.animation' 'asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.14)), removal: .opacity.animation'
patch_line CalendarManager.swift '^        requestAccess\(\)$' ''
patch_line CalendarManager.swift '^        refreshAccess\(\)   .*$' ''
patch_line CalendarManager.swift 'func refreshAccess\(\) \{' 'func refreshAccess() { if true { return }'
patch_line MusicManager.swift '^( *(private )?func (recompute|fetchNowPlaying)\(\) \{)' '\1 if true { return }'
cp -p "$HERE/main.swift" .
python3 - <<'PY'
import glob, json
o = {"": {"swift-dependencies": "../obj/master.swiftdeps"}}
for f in glob.glob("*.swift"): o[f] = {"object": f"../obj/{f[:-6]}.o", "swift-dependencies": f"../obj/{f[:-6]}.swiftdeps"}
json.dump(o, open("../obj/map.json", "w"))
PY
swiftc -Onone -incremental -j 8 -suppress-warnings -module-name film -output-file-map ../obj/map.json -o ../film *.swift

for p in tomato espresso batlife picker reader dusty; do
  rm -rf "$F/plugins/$p.bundle"; cp -R "$HOME/Library/Application Support/Notcholino/Plugins/$p.bundle" "$F/plugins/"
done
for e in Jotter Prompter; do
  [ -d "$F/ext/$e.bundle" ] && continue
  (cd "$ROOT" && { [ -d Notcholino.xcodeproj ] || xcodegen generate >/dev/null; } && xcodebuild -project Notcholino.xcodeproj -scheme "$e" -configuration Release -derivedDataPath "$F/dd" build -quiet)
  cp -R "$F/dd/Build/Products/Release/$e.bundle" "$F/ext/"
done

for lang in ${1:-en it}; do
  suffix=""; [ "$lang" = it ] && suffix="-it"
  rm -rf "$F/home"; mkdir -p "$F/home/Library/Application Support/Notcholino/Jotter"
  python3 - "$F/home/Library/Application Support/Notcholino/Jotter/notes.json" <<'PY'
import json, sys, uuid
notes = [("Ideas for Sunday\nBread, tomatoes, basil\nCall Marta about the train", "yellow"),
         ("Talk, first draft\nOpen with the demo\nKeep it under ten minutes", "blue"), ("Wi-Fi at the studio\nAsk Leo", "green")]
json.dump([{"id": str(uuid.uuid4()).upper(), "text": t, "paper": p, "changed": 820000000.0 - i * 4000} for i, (t, p) in enumerate(notes)], open(sys.argv[1], "w"))
PY
  CFFIXED_USER_HOME="$F/home" NOTCHOLINO_EXTENSIONS_DIR="$F/ext" NOTCHOLINO_PLUGINS_DIR="$F/none" \
    "$F/film" "$F/take-$lang.mov" "$ROOT" "$F/plugins" "$lang" -AppleLanguages "(en)" -AppleLocale en_US 2>"$F/$lang.err"
  ffmpeg -v error -y -i "$F/take-$lang.mov" -vf "fps=60,format=yuv420p" -c:v libx264 -preset slow -crf 20 -movflags +faststart -an "$ROOT/docs/assets/notcholino-demo$suffix.mp4"
done
echo "done: docs/assets/notcholino-demo*.mp4"

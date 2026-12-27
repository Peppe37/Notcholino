#!/bin/bash
# Runs the tests of the app, plugins and extensions that have some, side by side. Needs the Swift compiler; no camera, no Notes.
#
#   scripts/test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

names=(); jobs=()
t() { # <test name> <source files it tests...>
  local name="$1"; shift
  ( swiftc -parse-as-library -o "$out/$name" "scripts/tests/$name.swift" "$@" && "$out/$name" ) > "$out/$name.log" 2>&1 &
  names+=("$name"); jobs+=($!)
}
t hiding Notcholino/NotchHiding.swift
t functions Notcholino/PluginPreferences.swift Shared/NotcholinoPluginAPI.swift ExtensionAPI/NotcholinoExtensionAPI.swift
t ribbon Notcholino/DayRibbon.swift
t themes Shared/LevelTheme.swift
t song Notcholino/SeekHold.swift Notcholino/CoverPalette.swift
t swipes Notcholino/SwipeSorter.swift
t heat plugins/hotter/HotterLog.swift
t clips plugins/clippy/ClipKind.swift plugins/clippy/SitePage.swift
t nudge plugins/nudge/NudgeDetector.swift
t jotter extensions/jotter/JotterStore.swift extensions/jotter/AppleNotes.swift
t vikunja extensions/vikunja/VikunjaClient.swift
t notchy extensions/notchy/NotchyTurn.swift
t understanding extensions/notchy/NotchyUnderstanding.swift
t writeday Notcholino/DayLine.swift extensions/notchy/NotchyUnderstanding.swift
t small plugins/sippy/SippyDay.swift plugins/breather/BreatherClock.swift plugins/pulse/PulseMeter.swift plugins/jetlag/JetlagCity.swift plugins/drizzle/DrizzleSky.swift plugins/fetchy/FetchyWatch.swift plugins/devices/DevicesList.swift
t prompter extensions/prompter/PrompterStore.swift
t crew extensions/crew/CrewJSON.swift extensions/crew/CrewAgents.swift extensions/crew/CrewReader.swift extensions/crew/CrewServer.swift extensions/crew/CrewProcess.swift extensions/crew/CrewStore.swift

status=0
for i in "${!names[@]}"; do
  wait "${jobs[$i]}" || { status=1; echo "FAILED: ${names[$i]}"; }
  cat "$out/${names[$i]}.log"
done
exit $status

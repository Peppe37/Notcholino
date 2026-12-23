// The rules that hide the notch: scripts/test.sh runs this.
import AppKit

@main struct HidingTests {
    static var failed = false
    static func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failed = true } }

    static func main() {
        let none = HideRules(), full = HideRules(inFullScreen: true), apps = HideRules(apps: ["com.apple.Keynote"])
        check(!none.hides(display: "A", fullScreen: ["A"], frontApp: "com.apple.Keynote"), "no rule never hides")
        check(full.hides(display: "A", fullScreen: ["A"], frontApp: nil), "full screen hides the notch of that display")
        check(!full.hides(display: "B", fullScreen: ["A"], frontApp: nil), "and leaves the other display alone")
        check(apps.hides(display: "B", fullScreen: [], frontApp: "com.apple.Keynote"), "a chosen app hides it")
        check(!apps.hides(display: "A", fullScreen: ["A"], frontApp: "com.apple.Safari"), "another app does not, even in full screen")

        func space(_ id: String, _ type: Int) -> [String: Any] { ["Display Identifier": id, "Current Space": ["type": type]] }
        check(FullScreen.displays(inSpaces: [space("A", 4), space("B", 0)], all: ["A", "B"]) == ["A"], "a full screen space is found")
        check(FullScreen.displays(inSpaces: [space("Main", 4)], all: ["A", "B"]) == ["A", "B"], "one space for all displays")
        check(FullScreen.displays(inSpaces: [["odd": 1]], all: ["A"]).isEmpty, "an answer it does not know is not full screen")

        let bounds = ["A": CGRect(x: 0, y: 0, width: 1512, height: 982), "B": CGRect(x: 1512, y: 0, width: 1920, height: 1080)]
        func window(_ r: CGRect, pid: Int = 7, layer: Int = 0, alpha: Double = 1) -> [String: Any] {
            [kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: layer, kCGWindowAlpha as String: alpha,
             kCGWindowBounds as String: r.dictionaryRepresentation]
        }
        func covered(_ w: [String: Any]) -> Set<String> { FullScreen.displays(coveredBy: [w], ofProcess: 7, among: bounds) }
        check(covered(window(bounds["B"]!)) == ["B"], "a window over the whole display is found")
        check(covered(window(CGRect(x: 0, y: 33, width: 1512, height: 949))).isEmpty, "an enlarged window is not full screen")
        check(covered(window(bounds["A"]!, pid: 8)).isEmpty, "the window of an app behind does not count")
        check(covered(window(bounds["A"]!, layer: -2147483603)).isEmpty, "nor does the desktop")
        check(covered(window(bounds["A"]!, alpha: 0)).isEmpty, "nor does an invisible window")
        exit(failed ? 1 : 0)
    }
}

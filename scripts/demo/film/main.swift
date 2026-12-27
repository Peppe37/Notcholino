// SPDX-License-Identifier: GPL-3.0-only
// The preview video (see film.sh). The notch is the app's own view, running for real; the stage, the pointer and the words are drawn here.
import AppKit
import AVFoundation
import EventKit
import ScreenCaptureKit
import SwiftUI
setvbuf(stdout, nil, _IONBF, 0)
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let outFile = URL(fileURLWithPath: CommandLine.arguments[1]), site = CommandLine.arguments[2], bundles = CommandLine.arguments[3], italian = CommandLine.arguments[4] == "it"
func tr(_ en: String, _ it: String) -> String { italian ? it : en }
CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: site + "/Notcholino/Fonts/BricolageGrotesque.ttf") as CFURL, .process, nil)
func themed(_ id: String) -> LevelTheme { try! JSONDecoder().decode(LevelTheme.self, from: Data(contentsOf: URL(fileURLWithPath: site + "/themes/\(id)/theme.json"))) }

// MARK: Made-up song and day
let demoMusic = MusicManager()
let cover = NSImage(size: NSSize(width: 400, height: 400), flipped: true) { _ in
    func f(_ c: UInt32, _ p: NSBezierPath) { NSColor(red: CGFloat(c >> 16 & 255)/255, green: CGFloat(c >> 8 & 255)/255, blue: CGFloat(c & 255)/255, alpha: 1).setFill(); p.fill() }
    f(0xe9dcc3, NSBezierPath(rect: NSRect(x: 0, y: 0, width: 400, height: 400)))
    f(0x23435a, NSBezierPath(rect: NSRect(x: 0, y: 258, width: 400, height: 142)))
    f(0xd9553a, NSBezierPath(ovalIn: NSRect(x: 167, y: 108, width: 166, height: 166)))
    let t = NSBezierPath(); t.move(to: .init(x: 0, y: 258)); t.line(to: .init(x: 108, y: 140)); t.line(to: .init(x: 190, y: 258)); t.close(); f(0x3f6f6a, t)
    return true }
let hues = CoverPalette.hues(of: cover.cgImage(forProposedRect: nil, context: nil, hints: nil)!)
let began = Date()
func play() {
    let m = demoMusic
    m.activePlayer = "Music"; m.trackName = "Sunset Harbour"; m.artistName = "Low Tide"; m.trackDuration = 200; m.trackPosition = 84 + Date().timeIntervalSince(began)
    if m.albumArt !== cover { m.albumArt = cover }
    m.primaryColor = Color(red: 0.75, green: 0.42, blue: 0.33); m.coverHues = hues; m.isPlaying = true
}
let cal = CalendarManager.shared, store = EKEventStore(), day = Calendar.current.startOfDay(for: Date())
func ev(_ t: String, _ a: Double, _ b: Double) -> EKEvent { let e = EKEvent(eventStore: store); e.title = t; e.startDate = day.addingTimeInterval(a*3600); e.endDate = day.addingTimeInterval(b*3600); return e }
cal.hasAccess = true
let nowH = Date().timeIntervalSince(day) / 3600
cal.todayEvents = [ev("Lunch with Marta", nowH + 0.7, nowH + 2)]

// MARK: The stage
final class Stage: ObservableObject {
    @Published var level: CGFloat = 0.50          // how much of the stage the liquid fills
    @Published var top = Color(red: 1, green: 0.812, blue: 0.247)
    @Published var ink = Color(red: 0.11, green: 0.09, blue: 0)
    @Published var line = ""
    @Published var big = ""
    @Published var card = false
    @Published var pointer = CGPoint(x: 700, y: 330)
    @Published var showsPointer = false
    @Published var pressed = false
}
let stage = Stage()
let W: CGFloat = 960, H: CGFloat = 540
struct Sea: Shape {
    var level: CGFloat, phase: CGFloat
    var animatableData: CGFloat { get { level } set { level = newValue } }
    func path(in r: CGRect) -> Path {
        var p = Path(); let y0 = r.height * (1 - level)
        p.move(to: CGPoint(x: 0, y: r.height)); p.addLine(to: CGPoint(x: 0, y: y0 + sin(phase) * 7))
        for x in stride(from: CGFloat(0), through: r.width, by: 3) { p.addLine(to: CGPoint(x: x, y: y0 + sin(x / 480 * 2 * .pi + phase) * 7)) }
        p.addLine(to: CGPoint(x: r.width, y: r.height)); p.closeSubpath(); return p
    }
}
struct Backdrop: View {
    @ObservedObject var s = stage
    var body: some View {
        ZStack {
            Color(red: 0.902, green: 0.89, blue: 0.851)
            TimelineView(.animation) { t in
                Sea(level: s.level, phase: CGFloat(t.date.timeIntervalSince(began)) * 1.1).fill(s.top)
            }
        }.frame(width: W, height: H)
    }
}
struct Words: View {
    @ObservedObject var s = stage
    func f(_ size: CGFloat, _ w: Level.Weight = .semibold) -> Font { Level.font(size, w) }
    var body: some View {
        ZStack {
            Text(s.big).font(f(64)).tracking(-1.6).id("b" + s.big).transition(.opacity).position(x: W/2, y: 398)
            Text(s.line).font(f(35)).tracking(-0.6).id(s.line).transition(.opacity).position(x: W/2, y: 484)
            if s.card {
                VStack(spacing: 14) {
                    Text("Notcholino").font(f(84)).tracking(-2.4)
                    Text(tr("Free and open source, for macOS 14 or later", "Gratuita e open source, per macOS 14 o successivi")).font(f(26, .medium))
                    Text("notcholino.giulapi.dev").font(f(26, .semibold)).padding(.top, 12)
                }.transition(.opacity).position(x: W/2, y: 300)
            }
            if s.showsPointer {
                Image(nsImage: NSCursor.arrow.image).resizable().interpolation(.high).frame(width: 25, height: 36)
                    .scaleEffect(s.pressed ? 0.8 : 1, anchor: .topLeading).position(x: s.pointer.x + 8, y: s.pointer.y + 13)
            }
        }.foregroundStyle(s.ink).frame(width: W, height: H)
    }
}
let notchID = UUID()
let win = NSWindow(contentRect: NSRect(x: 100, y: 60, width: W, height: H), styleMask: [.borderless], backing: .buffered, defer: false)
win.colorSpace = .sRGB
let root = NSView(frame: NSRect(x: 0, y: 0, width: W, height: H))
func add<V: View>(_ v: V) { let h = NSHostingView(rootView: v); h.sizingOptions = []; h.frame = root.bounds; root.addSubview(h) }
add(Backdrop()); add(NotchContentView(notchID: notchID, topInset: 32, hardwareWidth: 182)); add(Words())
win.contentView = root
// In front, or macOS slows its drawing down. It takes no clicks, and does not start while someone is using the Mac
let idle = [CGEventType.mouseMoved, .keyDown, .leftMouseDown, .scrollWheel].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min()!
guard idle > 120 else { print("someone is using the Mac", idle); exit(3) }
win.level = .floating; win.ignoresMouseEvents = true
win.orderFrontRegardless()

// MARK: The recorder
final class Recorder: NSObject, SCStreamOutput {
    let writer: AVAssetWriter, input: AVAssetWriterInput; var stream: SCStream!; var first: CMTime?; var frames = 0
    override init() {
        try? FileManager.default.removeItem(at: outFile)
        writer = try! AVAssetWriter(outputURL: outFile, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.proRes422, AVVideoWidthKey: 1920, AVVideoHeightKey: 1080])
        input.expectsMediaDataInRealTime = true; writer.add(input); super.init()
    }
    func start() async throws {
        let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let w = c.windows.first { $0.windowID == CGWindowID(win.windowNumber) }!
        let k = SCStreamConfiguration(); k.width = 1920; k.height = 1080; k.minimumFrameInterval = CMTime(value: 1, timescale: 60); k.showsCursor = false; k.ignoreShadowsSingleWindow = true; k.queueDepth = 8; k.colorSpaceName = CGColorSpace.sRGB
        k.pixelFormat = kCVPixelFormatType_32BGRA
        stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: w), configuration: k, delegate: nil)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "rec"))
        writer.startWriting(); try await stream.startCapture()
    }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of t: SCStreamOutputType) {
        guard b.isValid, b.imageBuffer != nil, let a = CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]], (a.first?[.status] as? Int) == SCFrameStatus.complete.rawValue else { return }
        if first == nil { first = b.presentationTimeStamp; writer.startSession(atSourceTime: first!) }
        if input.isReadyForMoreMediaData { input.append(b); frames += 1 } else { print("dropped") }
    }
    func stop() async { try? await stream.stopCapture(); input.markAsFinished(); await writer.finishWriting() }
}

// MARK: The scene
func post(_ n: Notification.Name, _ info: [String: Any]? = nil) { NotificationCenter.default.post(name: n, object: notchID, userInfo: info) }
func plug(_ id: String) -> NotcholinoPlugin? { PluginManager.shared.loadedPlugins.first { $0.pluginIdentifier == id } }
@MainActor func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
@MainActor func say(_ t: String) { withAnimation(.easeInOut(duration: 0.28)) { stage.line = t } }
@MainActor func move(_ x: CGFloat, _ y: CGFloat, _ d: Double = 0.55) async { withAnimation(.timingCurve(0.4, 0, 0.1, 1, duration: d)) { stage.pointer = CGPoint(x: x, y: y) }; await wait(d) }
@MainActor func click() async { withAnimation(.easeOut(duration: 0.08)) { stage.pressed = true }; await wait(0.09); withAnimation(.easeOut(duration: 0.14)) { stage.pressed = false } }
@MainActor func sea(_ l: CGFloat, _ r: Double = 0.7) { withAnimation(.spring(response: r, dampingFraction: 0.82)) { stage.level = l } }
@MainActor func open(_ id: String) { withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { post(.notchOpenPage, ["id": id]) } }
@MainActor func install(_ n: String) { withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) { _ = PluginManager.shared.load(bundleAt: URL(fileURLWithPath: "\(bundles)/\(n).bundle")) } }
@MainActor func wear(_ t: LevelTheme) {
    LevelThemes.use(t)
    withAnimation(.easeInOut(duration: 0.35)) { stage.top = LevelTheme.color(t.colors.accent); stage.ink = LevelTheme.color(t.colors.onAccent) }
}
let ticker = Timer(timeInterval: 0.2, repeats: true) { _ in play() }; RunLoop.main.add(ticker, forMode: .common)

Task { @MainActor in
    LevelThemes.use(.liquid); play()
    UserDefaults.standard.set(["tomato", "espresso", "batlife", "picker", "reader", "dusty"], forKey: "pluginOrder")
    let x = ExtensionManager.shared; x.developerMode = true; await wait(0.6)
    ["jotter", "prompter"].forEach { x.setHidden(false, $0); x.setEnabled(true, $0) }
    print("ext", x.loaded.map(\.extensionIdentifier), x.errors)
    // macOS checks a plugin the first time it is opened: before the recording, not during it
    for n in ["tomato", "espresso", "batlife", "picker", "reader", "dusty"] { Bundle(path: "\(bundles)/\(n).bundle")?.load() }
    await wait(1.0)
    let rec = Recorder(); try! await rec.start(); await wait(0.35)
    let t0 = Date(); func mark(_ s: String) { print(String(format: "%5.2f %@", Date().timeIntervalSince(t0), s)) }
    withAnimation(.easeOut(duration: 0.5)) { stage.big = tr("The notch you fill yourself", "Il notch lo riempi tu") }
    await wait(1.15); stage.showsPointer = true
    await move(500, 22, 0.7)
    mark("open"); withAnimation(.easeOut(duration: 0.2)) { stage.big = "" }; sea(0.205); post(.notchMouseEntered)
    await wait(0.5); say(tr("Add only the buttons you want", "Aggiungi solo i pulsanti che vuoi"))
    await move(640, 330, 0.5)
    for n in ["tomato","espresso","batlife","picker","reader","dusty"] { mark(n); install(n); await wait(0.42) }
    await wait(0.45)
    mark("click"); say(tr("One click starts them", "Si avviano con un clic"))
    await move(275, 232, 0.55); await click(); plug("espresso")?.performMenuAction("4h"); await wait(0.9)
    await move(160, 232, 0.4); await click(); plug("tomato")?.performMenuAction("start"); await wait(1.3)
    mark("pages"); say(tr("Bigger tools get their own page", "Gli strumenti più grandi hanno una pagina"))
    await move(597, 18, 0.5); await click(); open("jotter"); await wait(1.9)
    mark("home"); await move(299, 18, 0.45); await click(); open("home"); await wait(0.35)
    say(tr("Themes change the whole look", "I temi cambiano tutto l'aspetto")); await move(760, 440, 0.4)
    for t in [themed("pixel"), themed("spring"), { var n = themed("daylight").look(at: 22); n.hours = nil; return n }()] { mark(t.id); wear(t); await wait(1.25) }
    mark("end"); wear(.liquid); say(""); stage.showsPointer = false; post(.notchMouseLeft); await wait(0.45); sea(0.80, 0.9); await wait(0.45)
    withAnimation(.easeOut(duration: 0.35)) { stage.card = true }; await wait(2.5)
    mark("stop"); await rec.stop(); print("frames", rec.frames, rec.writer.status.rawValue, rec.writer.error as Any)
    plug("espresso")?.performMenuAction("off"); plug("tomato")?.performMenuAction("stop"); LevelThemes.use(.liquid)
    exit(0)
}
app.run()

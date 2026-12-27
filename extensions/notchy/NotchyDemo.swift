// SPDX-License-Identifier: GPL-3.0-only
#if DEBUG
import Foundation

/// For the demo video only, and only in a debug build (never in what is released): the video's script (scripts/demo) posts a
/// notification and Notchy plays a made-up answer, so the video shows Notchy's real interface without anyone's key, voice or data.
///   "com.giuseppe.Notcholino.demo" with userInfo ["think": seconds, "reply": "text"], or ["day": 1] for a made-up day
enum NotchyDemo {
    private static var observer: NSObjectProtocol?

    static func listen() {
        guard observer == nil else { return }
        observer = DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.giuseppe.Notcholino.demo"), object: nil, queue: .main) { note in
            let info = note.userInfo ?? [:]
            if info["day"] != nil {
                let now = Date()
                NotchyDay.shared.demo(timers: [NotchyTimer(label: "Pasta", start: now.addingTimeInterval(-200), end: now.addingTimeInterval(400))],
                    meetings: [.init(id: "m", title: "Design review", start: now.addingTimeInterval(1500), end: now.addingTimeInterval(5100), link: URL(string: "https://meet.google.com"))],
                    tasks: [.init(id: "1", title: "Send the invoice to Marta", due: now, hasTime: false, late: false), .init(id: "2", title: "Water the plants", due: now, hasTime: false, late: false)], done: 3)
                return
            }
            NotchyAssistant.shared.demoReply(thinking: (info["think"] as? NSNumber)?.doubleValue ?? 1.6, text: info["reply"] as? String ?? "")
        }
    }
}
#endif

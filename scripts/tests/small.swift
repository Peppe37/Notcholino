// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The reasoning inside the small plugins: Sippy, Breather, Pulse, Jetlag, Drizzle, Fetchy and Devices
@main struct Small {
    static var bad = 0
    static func check(_ ok: Bool, _ what: String) { if !ok { bad += 1; print("small: wrong: \(what)") } }

    static func main() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Rome")!
        func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }

        // Sippy
        var log = SippyLog()
        log.undo(on: at(27, 10), cal); check(log.total(on: at(27, 10), cal) == 0, "never less than none")
        log.add(250, on: at(27, 10), cal); log.add(500, on: at(27, 11), cal); log.add(250, on: at(28, 0, 1), cal)
        check(log.total(on: at(27, 23), cal) == 750 && log.total(on: at(28, 9), cal) == 250, "each day has its own glass")
        check(log.week(until: at(28, 12), cal).map(\.total) == [0, 0, 0, 0, 0, 750, 250], "the week ends today")
        log.undo(on: at(27, 12), cal); check(log.total(on: at(27, 12), cal) == 250, "the bottle is taken back whole")
        var flood = SippyLog(); for _ in 0..<50 { flood.add(500, on: at(27, 10), cal) }
        check(flood.total(on: at(27, 10), cal) == SippyLog.most, "there is a limit")
        check(SippyLog(glasses: ["2026-12-27": 3], size: 200).total(on: at(27, 10), cal) == 600, "the glasses counted before 0.2.0")
        for i in 0..<30 { log.add(250, on: cal.date(byAdding: .day, value: i, to: at(28, 12))!, cal) }
        check(log.drinks.count == 14, "old days are forgotten")
        func next(_ last: Date, _ now: Date, _ n: Int = 0, every: Int = 60) -> Date? { SippyLog.next(after: last, minutes: every, done: n >= 8, now: now, cal) }
        check(next(at(27, 10), at(27, 10, 5)) == at(27, 11), "an hour after the last glass")
        check(next(at(27, 10), at(27, 15)) == at(27, 15), "late is now")
        check(next(at(27, 10), at(27, 10), every: 0) == nil, "never when not asked")
        check(next(at(27, 10), at(27, 11), 8) == at(28, 9), "done for today")
        check(next(at(27, 20, 30), at(27, 20, 40)) == at(28, 9), "not at night")
        check(next(at(27, 1), at(27, 1, 10)) == at(27, 9), "not before nine")

        // Devices
        let report = #"{"SPBluetoothDataType":[{"device_connected":[{"My AirPods":{"device_batteryLevelLeft":"80%","device_batteryLevelRight":"75%","device_batteryLevelCase":"20 %","device_minorType":"Headset"}},{"MX KEYS MINI":{"device_minorType":"Keyboard"}}],"device_not_connected":[{"Old":{}}]}]}"#
        let bluetooth = DevicesList.report(Data(report.utf8), caseName: "Case")
        let accessories = DevicesList.accessories("Now drawing from 'AC Power'\n -InternalBattery-0 (id=23593059)\t24%; discharging; 6:07 remaining present: true\n -MX Master 3S (id=99)\t85%; discharging present: true\n")
        check(accessories == [Device(name: "MX Master 3S", kind: .mouse, parts: [.init(label: "", percent: 85)])], "accessories: \(accessories)")
        func hid(_ name: String, _ transport: String, _ page: Int = 1, _ usage: Int = 6, builtIn: Bool = false) -> Device? {
            DevicesList.input(["Product": name, "Transport": transport, "PrimaryUsagePage": page, "PrimaryUsage": usage, "Built-In": builtIn])
        }
        check(hid("Apple Internal Keyboard", "FIFO") == nil && hid("Keyboard", "USB", builtIn: true) == nil && hid("Studio Display", "USB", 0x80) == nil, "only what one connects")
        check(hid("Ulanzi Dial", "Bluetooth Low Energy")?.kind == .dial && hid("G502", "USB", 1, 2)?.kind == .mouse, "what they are")
        let all = DevicesList.merge(bluetooth, accessories, [hid("mx keys mini ", "Bluetooth Low Energy")!, hid("MX Master 3S", "Bluetooth Low Energy", 1, 2)!, hid("Ulanzi Dial", "Bluetooth Low Energy")!], [Device(name: "MX Keys Mini", parts: [.init(label: "", percent: 60)])])
        check(all.map(\.name) == ["My AirPods", "MX KEYS MINI", "MX Master 3S", "Ulanzi Dial"] && all.map(\.lowest) == [20, 60, 85, nil], "one of each, the lowest first: \(all)")

        // Breather
        let t = at(27, 10)
        func after(_ s: Double) -> Date { t.addingTimeInterval(s) }
        var b = BreatherClock(); b.work = 1500; b.rest = 60
        check(b.tick(t, idle: 0) == nil && b.left(t) == nil, "off is off")
        b.start(t)
        check(b.tick(after(1499), idle: 0) == nil, "not yet"); check(b.tick(after(1500), idle: 0) == .rest, "time for a break")
        check(b.left(after(1530)) == 30, "half of the break"); check(b.tick(after(1561), idle: 0) == .back, "back to work")
        check(b.left(after(1561)) == 1500, "the time starts again")
        check(b.tick(after(2000), idle: 200) == nil && b.left(after(2000)) == 1500, "time away is a break")

        // Pulse
        let s = PulseMeter.speed(from: (1000, 500, t), to: (3000, 500, after(2)))
        check(s.0 == 1000 && s.1 == 0, "bytes a second"); check(PulseMeter.speed(from: (1000, 0, t), to: (10, 0, after(1))).0 == 0, "a counter that goes back")
        check(PulseMeter.size(950) == "950 B" && PulseMeter.size(1_240_000) == "1.2 MB" && PulseMeter.size(48_000) == "48 KB" && PulseMeter.size(512e9) == "512 GB", "sizes")
        check(PulseMeter.parse(" 98,5 Final Cut Pro\n 12.0 ps\n  3.1 Safari\n  0.2 mds\n").map(\.name) == ["Final Cut Pro", "Safari"], "busy apps")
        var meter = PulseMeter(); _ = meter.read(); usleep(200_000); let r = meter.read()
        check((0...1).contains(r.cpu) && r.memory > 0.05 && r.memory <= 1 && r.disk > 0 && r.diskFree > 0, "this Mac: \(r)")

        // Jetlag
        let rome = TimeZone(identifier: "Europe/Rome")!, tokyo = JetlagCity(name: "Tokyo", zone: "Asia/Tokyo"), ny = JetlagCity(name: "New York", zone: "America/New_York")
        check(tokyo.difference(at: t, from: rome) == "+8 h" && ny.difference(at: t, from: rome) == "-6 h", "differences")
        check(JetlagCity(name: "Delhi", zone: "Asia/Kolkata").difference(at: t, from: rome) == "+4:30 h", "half hours")
        check(tokyo.day(at: at(27, 18), from: rome) == 1 && ny.day(at: at(27, 3), from: rome) == -1 && ny.day(at: t, from: rome) == 0, "days")
        check(tokyo.hour(at: t) == 18 && tokyo.isUp(at: t) && !ny.isUp(at: t), "who is up")
        check(JetlagCity.find("san fr").first?.name == "San Francisco" && JetlagCity.find("são").first?.name == "Sao Paulo" && JetlagCity.find(" ").isEmpty, "looking for a city")
        check(JetlagCity.all.allSatisfy { TimeZone(identifier: $0.zone) != nil }, "every city has a clock")

        // Drizzle
        let h = Int(t.timeIntervalSince1970)
        let json = """
        {"current":{"temperature_2m":11.4,"apparent_temperature":9,"weather_code":3,"is_day":1},
         "hourly":{"time":[\(h - 7200),\(h),\(h + 3600),\(h + 7200)],"temperature_2m":[9,11.4,12,null],"precipitation_probability":[0,10,70,90],"weather_code":[0,3,61,63],"is_day":[1,1,1,1]},
         "daily":{"temperature_2m_max":[13],"temperature_2m_min":[6],"sunrise":[\(h - 9000)],"sunset":[\(h + 24000)]}}
        """
        let sky = DrizzleSky.parse(Data(json.utf8), now: after(600))
        check(sky?.hours.count == 2 && sky?.low == 6, "hours gone and hours without a number are left out")
        check(sky?.rain(within: 2, from: after(600))?.date == after(3600), "rain is coming")
        check(DrizzleSky.parse(Data("{\"error\":true}".utf8)) == nil, "an answer that is not the weather")
        check(DrizzleClient.parsePlaces(Data("{}".utf8))?.isEmpty == true, "no such place")

        // Fetchy, with a real folder
        check(FetchyLedger.isPartial("a.zip.crdownload") && FetchyLedger.isPartial("b.part") && !FetchyLedger.isPartial("c.pdf"), "unfinished files")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fetchy-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try! Data("old".utf8).write(to: dir.appendingPathComponent("old.txt"))
        let watch = FetchyWatch(folder: dir); var got: [String] = []
        watch.arrived = { got += $0.map(\.name) }
        check(watch.start(), "a folder that can be read")
        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        wait(0.3)
        let part = dir.appendingPathComponent("film.zip.crdownload")
        try! Data(count: 1000).write(to: part); wait(1.8)
        check(got.isEmpty, "not while it downloads: \(got)")
        try! FileManager.default.moveItem(at: part, to: dir.appendingPathComponent("film.zip")); wait(2.5)
        check(got == ["film.zip"], "said once when it is whole: \(got)")
        try! FileManager.default.removeItem(at: dir.appendingPathComponent("old.txt")); wait(1)
        check(got == ["film.zip"], "a file thrown away is not a download"); watch.stop()
        check(!FetchyWatch(folder: dir.appendingPathComponent("none")).start(), "a folder that is not there")
        print(bad == 0 ? "small: ok" : "small: \(bad) wrong"); exit(bad == 0 ? 0 : 1)
    }
}

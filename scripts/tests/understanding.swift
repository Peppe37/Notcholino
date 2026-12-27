// SPDX-License-Identifier: GPL-3.0-only
import Foundation

@main struct Test {
    static func main() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome")!
        cal.locale = Locale(identifier: "it_IT")
        // Wednesday 14 October 2026, 11:20
        let now = cal.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 11, minute: 20))!
        func at(_ d: Int, _ h: Int = 0, _ m: Int = 0, month: Int = 10, year: Int = 2026) -> Date { cal.date(from: DateComponents(year: year, month: month, day: d, hour: h, minute: m))! }
        var bad = 0
        func check(_ line: String, _ want: NotchyIntent) {
            let got = NotchyUnderstanding.read(line, now: now, calendar: cal).first
            if got != want { bad += 1; print("\"\(line)\"\n   wanted \(want)\n   got    \(got.map { "\($0)" } ?? "nothing")") }
        }
        func sum(_ line: String, _ want: Double, _ unit: String = "") { check(line, .result(NotchySums.write(want) + unit, from: line)) }

        // Timers
        check("pasta 10 min", .timer(seconds: 600, label: "Pasta"))
        check("10 min pasta", .timer(seconds: 600, label: "Pasta"))
        check("timer 25", .timer(seconds: 1500, label: ""))
        check("25 minuti", .timer(seconds: 1500, label: ""))
        check("timer di 5 minuti per il tè", .timer(seconds: 300, label: "Tè"))
        check("set a timer for 20 minutes", .timer(seconds: 1200, label: ""))
        check("1h 30m bucato", .timer(seconds: 5400, label: "Bucato"))
        check("mezz'ora forno", .timer(seconds: 1800, label: "Forno"))
        check("tra 10 minuti chiama mamma", .timer(seconds: 600, label: "Chiama mamma"))
        check("fra un'ora stendere i panni", .timer(seconds: 3600, label: "Stendere i panni"))
        check("in 2 hours move the car", .timer(seconds: 7200, label: "Move the car"))
        check("90s plank", .timer(seconds: 90, label: "Plank"))

        // Reminders
        check("comprare il latte", .reminder(title: "Comprare il latte", due: at(14), hasTime: false))
        check("domani alle 9 dentista", .reminder(title: "Dentista", due: at(15, 9), hasTime: true))
        check("dentista domani", .reminder(title: "Dentista", due: at(15), hasTime: false))
        check("ricordami di chiamare Marta venerdì alle 15:30", .reminder(title: "Chiamare Marta", due: at(16, 15, 30), hasTime: true))
        check("remind me to call Anna on Friday at 3pm", .reminder(title: "Call Anna", due: at(16, 15), hasTime: true))
        check("ricordami tra 20 minuti di spegnere il forno", .reminder(title: "Spegnere il forno", due: now.addingTimeInterval(1200), hasTime: true))
        check("pagare bolletta il 30", .reminder(title: "Pagare bolletta", due: at(30), hasTime: false))
        check("bollo auto 3 marzo", .reminder(title: "Bollo auto", due: at(3, month: 3, year: 2027), hasTime: false))
        check("rent on Nov 1", .reminder(title: "Rent", due: at(1, month: 11), hasTime: false))
        check("visita 25/11 ore 17", .reminder(title: "Visita", due: at(25, 17, month: 11), hasTime: true))
        check("stasera portare fuori la spazzatura", .reminder(title: "Portare fuori la spazzatura", due: at(14, 20), hasTime: true))
        check("domani mattina palestra", .reminder(title: "Palestra", due: at(15, 9), hasTime: true))
        check("alle 9 chiamare la banca", .reminder(title: "Chiamare la banca", due: at(15, 9), hasTime: true))
        check("alle 3 riunione con Luca", .reminder(title: "Riunione con Luca", due: at(14, 15), hasTime: true))
        check("cena sabato alle 8 di sera", .reminder(title: "Cena", due: at(17, 20), hasTime: true))
        check("comprare 2 kg di mele", .reminder(title: "Comprare 2 kg di mele", due: at(14), hasTime: false))
        check("mercoledì lezione", .reminder(title: "Lezione", due: at(21), hasTime: false))
        check("tra 3 giorni ritirare il pacco", .reminder(title: "Ritirare il pacco", due: at(17, 11, 20), hasTime: false))
        check("alle 8 e mezza sveglia", .reminder(title: "Sveglia", due: at(15, 8, 30), hasTime: true))
        check("andare al mare", .reminder(title: "Andare al mare", due: at(14), hasTime: false))
        check("mandare il documento a Marta", .reminder(title: "Mandare il documento a Marta", due: at(14), hasTime: false))

        // Events
        check("riunione domani dalle 15 alle 16", .event(title: "Riunione", start: at(15, 15), end: at(15, 16)))
        check("riunione domani 15-16:30", .event(title: "Riunione", start: at(15, 15), end: at(15, 16, 30)))
        check("meeting tomorrow 3-4pm", .event(title: "Meeting", start: at(15, 15), end: at(15, 16)))
        check("meeting from 10 to 11:30 on Monday", .event(title: "Meeting", start: at(19, 10), end: at(19, 11, 30)))
        check("evento cena da Paolo sabato alle 20", .event(title: "Cena da Paolo", start: at(17, 20), end: at(17, 21)))
        check("call domani alle 10 30 min", .event(title: "Call", start: at(15, 10), end: at(15, 10, 30)))
        check("treno domani 23:30-1:15", .event(title: "Treno", start: at(15, 23, 30), end: at(16, 1, 15)))

        // Sums
        sum("12*7+3", 87); sum("(12,5 + 7.5) / 4", 5); sum("2^10", 1024); sum("240 + 22%", 292.8); sum("240 - 10%", 216)
        sum("18% di 240", 43.2); sum("what is 15% of 80?", 12); sum("1.250,50 + 1", 1251.5); sum("3 x 4", 12); sum("-3 + 5", 2)
        sum("5 km in miles", 3.107, " mi"); sum("30 c in f", 86, " °F"); sum("2 kg to lb", 4.409, " lb"); sum("10 pollici in cm", 25.4, " cm")
        check("1/0", .reminder(title: "1/0", due: at(14), hasTime: false))
        check("20 usd in eur", .money(amount: 20, from: "USD", to: "EUR"))
        check("$20 in euro", .money(amount: 20, from: "USD", to: "EUR"))

        // The rest
        check("apri Safari", .open("Safari")); check("open downloads", .open("downloads"))
        check("github.com/Peppe37", .site(URL(string: "https://github.com/Peppe37")!))
        check("che ore sono a tokyo?", .clock(place: "Tokyo")); check("time in new york", .clock(place: "New York"))
        check("meteo Bari", .weather("meteo Bari")); check("nota: idea per il logo", .note("idea per il logo"))
        check("come si fa il risotto?", .ask("come si fa il risotto?")); check("che ho in agenda domani?", .ask("che ho in agenda domani?"))
        check("traduci in inglese buongiorno a tutti", .ask("traduci in inglese buongiorno a tutti"))

        precondition(bad == 0, "\(bad) lines were not understood")
        print("understanding: ok")
    }
}

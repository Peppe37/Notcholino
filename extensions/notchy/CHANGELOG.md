# Notchy

## [0.5.4-beta] - 2026-12-27

### Fixed
- The message about a copied result was still in English on an Italian Mac.

## [0.5.3-beta] - 2026-12-27

- With VoiceOver you can pause, lengthen and remove a timer, and move a reminder to tomorrow: these were only under the pointer.
- VoiceOver says whose address the button removes, in the list of senders.

## [0.5.2-beta] - 2026-12-27

- In Italian, on a Mac in Italian. It needs Notcholino 1.13.0; before that it stays in English.

## [0.5.0-beta] - 2026-12-27

- A new Notchy: a soft little square with a notch in its head. It holds liquid, and fills up as you tick off your day.
- **It works without an AI.** Write one line, in Italian or English, and see what it understood before you press Return: timers (“pasta 10 min”), reminders (“call Anna tomorrow at 9”), events (“meeting Friday 3-4pm”), notes, sums and percentages, units, currencies, the weather, the time anywhere, and apps, folders and sites to open.
- Your timers, meetings and reminders are on its page. Tick them off, move them to tomorrow, join a meeting.
- While a timer runs Notchy stays beside the notch, and its liquid goes down with the time.
- “Write to Notchy” can have a keyboard shortcut, in Settings → Extensions: the notch opens with the field ready.
- Fixed: it said “Nothing else today” with reminders still to do.
- Exchange rates come from the European Central Bank through frankfurter.dev, which receives only the two currencies.

## [0.4.0-alpha] - 2026-12-26

- A new Notchy: a furry little monster with two horns and two teeth. Its eyes follow the pointer, its fur stands up when you speak, and it takes the color of your theme.
- Write to it on its page, and go on asking: it remembers the last few questions for a quarter of an hour.
- Drop a file on the right half of the notch to ask about it.
- Answers have room, can be selected and copied, and can become a reminder.
- The notch opens while you talk and closes after the answer. You can turn this off in Settings.
- Needs Notcholino 1.11.0.

## [0.3.3-alpha] - 2026-12-26

- Mail stays closed when you close it. Notchy used to open it again, hidden, to look for important emails; now it does so only if you turn on **Keep Mail open** in Settings.

## [0.3.2-alpha] - 2026-12-25

- Shorter texts in Settings.

## [0.3.1-alpha] - 2026-11-18

- Notchy handles only its own voice shortcut, so plugin shortcuts can work alongside it.

## [0.3.0-alpha] - 2026-10-19

- **Ask about any day**, not only today: “che ho in agenda domani?”, “what is on my calendar on Friday?”, “cosa devo fare questa settimana?”. Notchy reads the calendars you ticked in Notcholino and the reminders it shows, for the days you asked, and answers in a few words, with the times. If there is nothing, it says so in your language. (Needs Notcholino 0.28.0.)
- The agenda of today is no longer added to every spoken request: it is read when you ask for it.

## [0.2.0-alpha] - 2026-10-19

- **Add things by voice.** Say it outright, in any language: “aggiungi al calendario dentista martedì alle 15”, “ricordami di chiamare Marco domani alle 10”, “annotati: comprare il latte”, “remind me to call Anna on Friday”. One AI call turns the sentence into a small JSON object (event, reminder, note, or just an answer), and plain code puts it in Calendar, Reminders or Notes. What was added is shown, with **Undo**. It only acts when you ask outright; otherwise it answers as before.
- Choose the calendar and the reminders list it writes to in Settings → Notchy → Day & email (or leave the Mac's defaults).

## [0.1.1-alpha] - 2026-10-19

- The store no longer lists capabilities Notchy does not have (running commands, Calendar access: the app reads the agenda for it).

## [0.1.0-alpha] - 2026-10-19

- Notchy is now an extension: installed from the Plugin Store and removed from it, like a plugin, instead of being part of the app. Its settings and keys are kept when you remove it, so installing it again picks up where you left off.
- Everything it already did: summaries of text, notes, code, PDFs and images (right-click → Send to Notchy), your day planned from the calendars you ticked, the weather and the time, a look at the screen, voice with a shortcut you record, email alerts through Mail, the cube with its moods and accessories, Silent / Normal / Lively.

// SPDX-License-Identifier: GPL-3.0-only
// Tests Crew: what it understands of each agent, how it changes their settings, and the socket they talk to. Everything happens in a
// temporary folder. Run by scripts/test.sh.
import Foundation

@main
struct CrewTests {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failures += 1 } }
    static func read(_ agent: String, _ json: String) -> CrewReport? { CrewReader.read(Data(json.utf8), from: agent) }
    static func wait(_ seconds: Double = 3, until done: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    }

    static func main() throws {
        // Short: the path of a socket cannot be longer than 103 characters
        let dir = URL(fileURLWithPath: "/tmp/crew-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: dir) }
        settingsFiles(try wiring(dir))
        reading()
        try store(try wiring(dir))
        print(failures == 0 ? "crew: all good" : "crew: \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    static func wiring(_ dir: URL) throws -> CrewWiring {
        CrewWiring(home: dir.appendingPathComponent("home"), folder: dir.appendingPathComponent("Notcholino/Crew"))
    }

    // MARK: Settings

    static func settingsFiles(_ w: CrewWiring) {
        let fm = FileManager.default
        func url(_ a: CrewAgent) -> URL { w.home.appendingPathComponent(a.file) }
        func put(_ text: String, _ a: CrewAgent) {
            try! fm.createDirectory(at: url(a).deletingLastPathComponent(), withIntermediateDirectories: true)
            try! Data(text.utf8).write(to: url(a))
        }
        func get(_ a: CrewAgent) -> String { (try? String(contentsOf: url(a), encoding: .utf8)) ?? "" }
        let claude = CrewAgent.all[0]

        let mine = """
        {
          "zebra": 1.50,
          "model": "opus \\u00e8 / ok",
          "hooks": {
            "Stop": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "say done"
                  }
                ]
              }
            ]
          },
          "apple": []
        }

        """
        put(mine, claude)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url(claude).path)
        try! w.connect(claude)
        let connected = get(claude)
        check(w.isConnected(claude) && connected.contains("say done") && connected.contains("1.50") && connected.contains("\\u00e8 / ok"), "connecting keeps what was there, as it was written")
        check(connected.range(of: "zebra")!.lowerBound < connected.range(of: "apple")!.lowerBound, "and in the same order")
        check((try? JSONSerialization.jsonObject(with: Data(connected.utf8))) != nil, "the result is JSON")
        check((try? fm.attributesOfItem(atPath: url(claude).path))?[.posixPermissions] as? Int == 0o600, "a private file stays private")
        try! w.connect(claude)
        check(get(claude) == connected, "connecting twice is the same as once")
        try! w.disconnect(claude)
        check(get(claude) == mine && !w.isConnected(claude), "disconnecting gives back the same file")
        check((try? String(contentsOf: w.folder.appendingPathComponent("before-claude.json"), encoding: .utf8)) == mine, "a copy of the first one is kept")

        put("{\n  // mine\n  \"a\": 1\n}", claude)
        var refused = false
        do { try w.connect(claude) } catch { refused = true }
        check(refused && get(claude).contains("// mine"), "a file with comments is left alone")
        put("{\"hooks\": []}", claude); refused = false
        do { try w.connect(claude) } catch { refused = true }
        check(refused && get(claude) == "{\"hooks\": []}", "so is one with hooks in another form")

        let real = w.home.appendingPathComponent("dotfiles.json")
        try! Data("{}".utf8).write(to: real)
        try! fm.removeItem(at: url(claude)); try! fm.createSymbolicLink(at: url(claude), withDestinationURL: real)
        try! w.connect(claude)
        check((try? fm.destinationOfSymbolicLink(atPath: url(claude).path)) != nil && w.isConnected(claude), "a linked settings file stays a link")
        try! w.disconnect(claude)
        check((try? String(contentsOf: real, encoding: .utf8)) == "{}\n", "and is empty again after")

        for a in CrewAgent.all where a.id != "claude" {
            try! w.connect(a)
            let on = w.isConnected(a), text = get(a)
            let valid = a.wiring == .plugin || (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil
            try! w.disconnect(a)
            check(on && valid && !w.isConnected(a) && a.events.allSatisfy { text.contains("\"\($0)\"") }, "\(a.name) connects and disconnects")
        }
        check(CrewWiring.shell("/Users/o'neil/x") == "'/Users/o'\\''neil/x'", "an apostrophe in the home folder is fine")
    }

    // MARK: Reading

    static func reading() {
        let c = "\"session_id\":\"s\",\"cwd\":\"/w/app\""
        func sig(_ agent: String, _ json: String) -> CrewSignal? { read(agent, json)?.signal }
        check(sig("claude", "{\(c),\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":\"Fix it\"}") == .prompt("Fix it"), "Claude Code: a prompt")
        check(sig("claude", "{\(c),\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"make\",\"description\":\"Build the app\"}}") == .tool("Build the app"), "what a command is for")
        check(sig("claude", "{\(c),\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"/w/app/a.swift\"}}") == .tool("Editing a.swift"), "the file it edits")
        check(sig("codex", "{\(c),\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"apply_patch\",\"tool_input\":{\"command\":\"*** Begin Patch\\n*** Update File: src/b.rs\\n\"}}") == .tool("Editing b.rs"), "Codex: the file in a patch")
        check(sig("claude", "{\(c),\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"mcp__my_db__query\",\"tool_input\":{}}") == .tool("Using my db"), "a connected server")
        check(sig("claude", "{\(c),\"hook_event_name\":\"SubagentStop\",\"agent_id\":\"h\",\"agent_type\":\"Explore\"}") == .helperStopped("h"), "a helper that ends is not the agent that ends")
        check(sig("claude", "{\(c),\"hook_event_name\":\"Stop\",\"last_assistant_message\":\"Done.\",\"background_tasks\":[{\"type\":\"shell\"}]}") == .finished("Done."), "finished")
        check(sig("claude", "{\(c),\"hook_event_name\":\"Stop\",\"background_tasks\":[{\"type\":\"subagent\"}]}") == .background, "not finished while helpers work")
        check(sig("claude", "{\(c),\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"TodoWrite\",\"tool_input\":{\"todos\":[{\"status\":\"completed\"},{\"status\":\"pending\"}]}}") == .steps([.init(id: "0", done: true), .init(id: "1", done: false)]), "its plan")
        check(sig("claude", "{\(c),\"hook_event_name\":\"Notification\",\"notification_type\":\"idle_prompt\"}") == nil, "an idle reminder is not news")
        check(sig("gemini", "{\(c),\"hook_event_name\":\"BeforeAgent\",\"prompt\":\"Hi\"}") == .prompt("Hi"), "Gemini CLI: a prompt")
        check(sig("gemini", "{\(c),\"hook_event_name\":\"AfterTool\",\"tool_name\":\"read_file\",\"tool_input\":{\"file_path\":\"/w/x.md\"}}") == .tool("Reading x.md"), "Gemini CLI: what it did")
        check(sig("gemini", "{\(c),\"hook_event_name\":\"Notification\",\"notification_type\":\"ToolPermission\",\"message\":\"Allow?\"}") == .attention("Allow?"), "Gemini CLI: needs you")
        check(read("cursor", "{\"conversation_id\":\"k\",\"workspace_roots\":[\"/w/app\"],\"hook_event_name\":\"stop\",\"status\":\"aborted\"}") == CrewReport(agent: "cursor", name: "Cursor", session: "k", folder: "/w/app", signal: .interrupted), "Cursor: stopped by the user")
        check(sig("antigravity", "{\"conversationId\":\"a\",\"cwd\":\"/w\",\"hookEventName\":\"PreInvocation\",\"invocationNum\":0,\"lastUserInput\":\"Go\"}") == .prompt("Go"), "Antigravity: a prompt")
        check(sig("antigravity", "{\"conversationId\":\"b\",\"rootConversationId\":\"a\",\"hookEventName\":\"Stop\",\"terminationReason\":\"NO_TOOL_CALL\",\"fullyIdle\":true}") == .helperStopped("b"), "Antigravity: a helper that ends")
        check(sig("copilot", "{\(c),\"hook_event_name\":\"PermissionRequest\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls\"}}") == .attention("It asks for permission"), "only agents it was tried with are answered")
        check(read("claude", "[1]") == nil && read("claude", "{}") == nil && read("claude", "nope") == nil, "nonsense is ignored")

        let ask = "{\(c),\"hook_event_name\":\"PermissionRequest\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"rm -rf build\\nls\"},\"permission_suggestions\":[{\"type\":\"addRules\",\"behavior\":\"allow\",\"destination\":\"localSettings\",\"rules\":[{\"toolName\":\"Bash\",\"ruleContent\":\"rm:*\"}]}]}"
        guard case .asks(let q)? = sig("claude", ask) else { return check(false, "a permission request") }
        check(q.body == "rm -rf build\nls" && q.wants == "run a command" && q.always == "Bash(rm:*)", "a permission request shows the whole command, and what always means")
        guard case .asks(let mode)? = sig("claude", ask.replacingOccurrences(of: "addRules", with: "setMode")) else { return check(false, "mode") }
        check(mode.always == nil, "always is not offered when it would change more than a rule")
        func answer(_ a: CrewReader.Answer?, _ agent: String, _ json: String) -> [String: Any]? {
            (try? JSONSerialization.jsonObject(with: CrewReader.reply(a, to: Data(json.utf8), from: agent))) as? [String: Any]
        }
        func decision(_ o: [String: Any]?) -> [String: Any]? { (o?["hookSpecificOutput"] as? [String: Any])?["decision"] as? [String: Any] }
        check(decision(answer(.allow, "claude", ask)).map { $0.count == 1 && $0["behavior"] as? String == "allow" } == true, "allow allows this once and nothing more")
        check((decision(answer(.always, "claude", ask))?["updatedPermissions"] as? [Any])?.count == 1, "always passes on the rule")
        check(decision(answer(.always, "codex", ask))?["updatedPermissions"] == nil, "but not to Codex, which refuses it")
        check(decision(answer(.deny, "codex", ask))?["behavior"] as? String == "deny", "deny denies")
        check(CrewReader.reply(nil, to: Data(ask.utf8), from: "claude").isEmpty, "no answer is no opinion")
        check(answer(.deny, "opencode", ask)?["decision"] as? String == "reject", "OpenCode has its own words")

        let choose = "{\(c),\"hook_event_name\":\"PermissionRequest\",\"tool_name\":\"AskUserQuestion\",\"tool_input\":{\"questions\":[{\"question\":\"Which?\",\"header\":\"H\",\"options\":[{\"label\":\"A\",\"description\":\"a\"},{\"label\":\"B\",\"description\":\"b\"}],\"multiSelect\":false}]}}"
        if case .asks(let q)? = sig("claude", choose), case .choices(let l) = q.kind { check(l.count == 1 && l[0].options.map(\.label) == ["A", "B"], "a question with answers") } else { check(false, "a question with answers") }
        let sent = decision(answer(.choices(["Which?": "B"]), "claude", choose))?["updatedInput"] as? [String: Any]
        check((sent?["answers"] as? [String: String]) == ["Which?": "B"] && sent?["questions"] != nil, "the answer goes back with the question")

        let form = CrewReader.form(Data("event=ask&text=Which+%22set%22%3F&id=%2Fw&cwd=%2Fw&name=train".utf8))
        check(CrewReader.script(form) == CrewReport(agent: "script", name: "train", session: "/w", folder: "/w", signal: .attention("Which \"set\"?")), "a script asks")

        let limits = CrewLimits.read(Data("cut\"}\n{\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"rate_limits\":{\"primary\":{\"used_percent\":12.0,\"window_minutes\":300,\"resets_at\":1798032148},\"secondary\":{\"used_percent\":29.0,\"window_minutes\":10080,\"resets_at\":1798389524}}}}\n{\"type\":\"x\"}\n".utf8))
        check(limits?.windows.map(\.name) == ["5 hours", "week"] && limits?.windows.map(\.used) == [12, 29], "how much of the Codex plan is used")
        let stopped = "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"text\",\"text\":\"[Request interrupted by user]\"}]}}"
        check(CrewLimits.wasInterrupted(Data("\(stopped)\n{\"type\":\"summary\"}\n".utf8)), "Esc in Claude Code")
        check(!CrewLimits.wasInterrupted(Data("\(stopped)\n{\"type\":\"user\",\"message\":{\"content\":\"go on\"}}\n".utf8)), "but not one that was before")
        check(!CrewLimits.wasInterrupted(Data("{\"type\":\"user\",\"message\":{\"content\":[{\"type\":\"tool_result\",\"content\":\"[Request interrupted by user]\"}]}}\n".utf8)), "nor a file that talks about it")
    }

    // MARK: The store and the socket

    static func store(_ w: CrewWiring) throws {
        let suite = "crew-test-\(UUID().uuidString)", d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let s = CrewStore(wiring: w, defaults: d)
        var said: [String] = [], wing = false, time = Date(), front = false, held = false
        s.say = { said.append($0["title"] as? String ?? "") }
        s.showWing = { wing = $0 }
        s.holdOpen = { held = $0 }
        s.isInFront = { _ in front }
        s.now = { time }
        func tell(_ signal: CrewSignal, _ session: String = "1", helper: String? = nil) {
            s.take(CrewReport(agent: "claude", name: "Claude Code", session: session, folder: "/w/app", helper: helper, signal: signal))
        }
        func one(_ session: String = "1") -> CrewSession? { s.sessions.first { $0.id == "claude:\(session)" } }

        tell(.started); check(one()?.state == .idle && !wing, "an open session needs no light")
        tell(.prompt("Fix it")); check(one()?.state == .working && wing, "one that works has a light")
        tell(.helperStarted("h")); tell(.tool("Reading"), helper: "h"); tell(.helperStopped("h"))
        check(said.isEmpty && one()?.doing == "Thinking" && one()?.helpers.isEmpty == true, "helpers come and go in silence")
        time += 5; tell(.finished("Ok")); check(said.isEmpty && one()?.state == .done, "a quick answer is not announced")
        tell(.busy, helper: "h"); check(one()?.state == .done, "a helper that goes on does not start it again")
        tell(.prompt("More")); time += 60; tell(.finished("All fixed\nmore")); check(said == ["Claude Code has finished"] && one()?.doing == "All fixed", "a long one is")
        check(wing && s.lights == [.done], "it finished: a green light")
        time += CrewStore.green; s.settingsChanged(); check(!wing && one()?.state == .done, "which goes out by itself")
        tell(.prompt("Go")); time += 1; tell(.failed("No")); time += 60; s.settingsChanged(); check(wing && s.lights == [.failed], "a red one stays"); said.removeLast(said.count - 1)
        s.pageAppeared(true); time += 1; s.pageAppeared(false); check(!wing, "until the page was seen")
        tell(.prompt("Again")); tell(.attention("It has a question")); tell(.attention("It has a question"))
        check(said.count == 2 && one()?.state == .waiting, "it says once that it needs you")
        tell(.busy); check(one()?.state == .working, "and goes on")
        tell(.interrupted); check(one()?.state == .idle, "Esc stops it")
        d.set(true, forKey: CrewStore.Key.quiet); front = true
        tell(.prompt("x")); tell(.attention("Look")); check(said.count == 2, "quiet while you are in its app, if you want")
        d.set(false, forKey: CrewStore.Key.quiet); front = false
        d.set(true, forKey: CrewStore.Key.awake); tell(.busy); check(s.keepsAwake, "keeps the Mac awake while it works")
        tell(.finished(nil)); check(!s.keepsAwake, "and lets it sleep after")
        time += CrewStore.keep + 1; s.prune(); check(s.sessions.isEmpty, "old ones leave the list")

        // The real thing: the command the agents run, against the real socket
        s.start()
        check(s.problem == nil, "it listens")
        check((try? FileManager.default.attributesOfItem(atPath: w.socket.path))?[.posixPermissions] as? Int == 0o600, "only for this user")
        final class Run { let p = Process(); let out = Pipe(); var ended = false; var text = "" }
        func run(_ url: URL, _ args: [String], _ input: String = "") -> Run {
            let r = Run(), i = Pipe()
            r.p.executableURL = url; r.p.arguments = args; r.p.standardInput = i; r.p.standardOutput = r.out
            try! r.p.run()
            DispatchQueue.global().async {
                try? i.fileHandleForWriting.write(contentsOf: Data(input.utf8)); try? i.fileHandleForWriting.close()
                let data = r.out.fileHandleForReading.readDataToEndOfFile(); r.p.waitUntilExit()
                DispatchQueue.main.async { r.text = String(decoding: data, as: UTF8.self); r.ended = true }
            }
            return r
        }
        func ask(_ id: String, _ agent: String = "claude") -> Run {
            run(w.hook, [agent], "{\"session_id\":\"\(id)\",\"cwd\":\"/w/app\",\"hook_event_name\":\"PermissionRequest\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"echo \(id)\"}}")
        }
        let big = String(repeating: "x", count: 3 << 20)
        let r0 = run(w.hook, ["claude"], "{\"session_id\":\"big\",\"cwd\":\"/w/app\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"/w/b.txt\",\"content\":\"\(big)\"}}")
        wait { r0.ended }
        check(r0.ended && r0.p.terminationStatus == 0 && r0.text.isEmpty && one("big")?.doing == "Editing b.txt", "a big file goes through, with nothing said back")

        let a = ask("a"), b = ask("b"), c = ask("c")
        wait { s.questions.count == 3 }
        check(s.questions.count == 3 && !a.ended, "three at once wait for you, none takes the place of another")
        func question(_ id: String) -> UUID { s.questions.first { $0.session == "claude:\(id)" }!.id }
        s.reply(.allow, to: question("a")); s.reply(.deny, to: question("b"))
        wait { a.ended && b.ended }
        check(a.text.contains("\"allow\"") && b.text.contains("\"deny\"") && !c.ended, "each gets its own answer")
        c.p.interrupt(); wait { s.questions.isEmpty }
        check(s.questions.isEmpty && one("c")?.state == .working, "one answered in its own window leaves the notch")

        s.shortcut("allow"); check(!held, "the shortcut does nothing with nothing to allow")
        let e = ask("e"); wait { !s.questions.isEmpty }
        s.shortcut("allow"); check(held && s.questions.count == 1, "the first press shows the question")
        s.pageAppeared(true); s.shortcut("allow"); wait { e.ended }
        check(e.text.contains("\"allow\"") && !held, "the second allows it, and the notch closes")
        s.pageAppeared(false)

        front = true
        let x = ask("x", "codex"); wait { x.ended }
        check(x.text.isEmpty && s.questions.isEmpty && s.sessions.contains { $0.id == "codex:x" && $0.state == .waiting }, "Codex asks in its own window if you are looking at it")
        front = false
        let y = ask("y", "codex"); wait { !s.questions.isEmpty }
        s.letGo(s.questions[0].id); wait { y.ended }
        check(y.ended && y.text.isEmpty, "and can be sent back there")

        let make = run(w.say, ["run", "sh", "-c", "echo \"it's fine\"; exit 3"]); wait { make.ended }
        check(make.p.terminationStatus == 3 && make.text == "it's fine\n", "crew run gives back what the command gave")
        wait { s.sessions.contains { $0.agent == "script" && $0.state == .failed } }
        check(s.sessions.contains { $0.agent == "script" && $0.name == "sh" && $0.state == .failed }, "and the notch knows it failed")

        let z = ask("z"); wait { !s.questions.isEmpty }
        s.stop(); wait { z.ended }
        check(z.ended && z.text.isEmpty && z.p.terminationStatus == 0, "closing Notcholino leaves nobody waiting")
        let off = ask("off"); wait { off.ended }
        check(off.p.terminationStatus == 0 && off.text.isEmpty, "with Notcholino closed the agents notice nothing")
        check(CrewPlace.script(app: "com.apple.Terminal", tty: "x\" & evil") == nil, "only a real terminal name goes into a script")
    }
}

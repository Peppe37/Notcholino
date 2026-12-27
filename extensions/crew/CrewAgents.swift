// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// An AI agent Crew knows, and how to ask it to report what it does. Each of them can run a command when something happens (a "hook");
/// Crew adds its own command to that list, and takes only that one away again.
struct CrewAgent: Identifiable, Equatable {
    enum Wiring: Equatable {
        /// { "hooks": { "Event": [ { "hooks": [ { type, command, timeout } ] } ] } }, in a file shared with other settings
        case groups(milliseconds: Bool)
        /// { "version": 1, "hooks": { "event": [ { command } ] } }
        case flat
        /// { "notcholino": { "Event": [...] } }, tool events with a matcher and the others without
        case named
        /// A file of Crew's own, which can just be deleted
        case hooksFile
        case plugin
    }

    let id: String
    let name: String
    /// The folder that says the agent is on this Mac, from the home folder
    let home: String
    /// The file that is changed, from the home folder
    let file: String
    let wiring: Wiring
    let events: [String]
    /// Permission requests can be answered in the notch. Only for agents this was tried with.
    var answers = false
    /// What is left for the user to do after connecting
    var next: String?

    static let all: [CrewAgent] = [
        CrewAgent(id: "claude", name: "Claude Code", home: ".claude", file: ".claude/settings.json", wiring: .groups(milliseconds: false),
                  events: ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest", "Notification",
                           "SubagentStart", "SubagentStop", "Stop", "StopFailure", "SessionEnd"], answers: true),
        CrewAgent(id: "codex", name: "Codex", home: ".codex", file: ".codex/hooks.json", wiring: .groups(milliseconds: false),
                  events: ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
                           "SubagentStart", "SubagentStop", "Stop", "Interrupt", "SessionEnd"], answers: true,
                  next: String(localized: "Codex runs new hooks only after you trust them: open Codex, type /hooks and trust the ones from Notcholino.")),
        CrewAgent(id: "opencode", name: "OpenCode", home: ".config/opencode", file: ".config/opencode/plugins/notcholino.js",
                  wiring: .plugin, events: [], answers: true, next: String(localized: "Needs OpenCode 2 or later. Run \"opencode service restart\" once after connecting.")),
        CrewAgent(id: "cursor", name: "Cursor", home: ".cursor", file: ".cursor/hooks.json", wiring: .flat,
                  events: ["sessionStart", "beforeSubmitPrompt", "postToolUse", "afterAgentResponse", "subagentStop", "stop", "sessionEnd"]),
        CrewAgent(id: "copilot", name: "GitHub Copilot CLI", home: ".copilot", file: ".copilot/hooks/notcholino.json", wiring: .hooksFile,
                  events: ["SessionStart", "UserPromptSubmit", "PostToolUse", "Notification", "Stop", "ErrorOccurred", "SessionEnd"]),
        CrewAgent(id: "gemini", name: "Gemini CLI", home: ".gemini/settings.json", file: ".gemini/settings.json", wiring: .groups(milliseconds: true),
                  events: ["SessionStart", "BeforeAgent", "AfterTool", "Notification", "AfterAgent", "SessionEnd"]),
        CrewAgent(id: "antigravity", name: "Antigravity", home: ".gemini/antigravity", file: ".gemini/config/hooks.json", wiring: .named,
                  events: ["SessionStart", "PreInvocation", "PostToolUse", "Stop"]),
        CrewAgent(id: "droid", name: "Factory Droid", home: ".factory", file: ".factory/settings.json", wiring: .groups(milliseconds: false),
                  events: ["SessionStart", "UserPromptSubmit", "PostToolUse", "Notification", "Stop", "SessionEnd"]),
        CrewAgent(id: "qwen", name: "Qwen Code", home: ".qwen", file: ".qwen/settings.json", wiring: .groups(milliseconds: false),
                  events: ["SessionStart", "UserPromptSubmit", "PostToolUse", "Notification", "SubagentStart", "SubagentStop", "Stop",
                           "StopFailure", "SessionEnd"]),
    ]

    static func name(of id: String) -> String { all.first { $0.id == id }?.name ?? id }
}

/// Connects and disconnects agents, by editing their settings
struct CrewWiring {
    struct Problem: LocalizedError { let errorDescription: String? }

    /// How long an agent waits for an answer from the notch. Codex shows nothing in the terminal while it waits, so it waits less.
    static func patience(_ agent: String) -> Int { agent == "codex" ? 60 : 600 }

    let home: URL
    /// Where the command, the socket and the copies of the changed files are
    let folder: URL

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory()), folder: URL? = nil) {
        self.home = home
        self.folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Notcholino/Crew")
    }

    var hook: URL { folder.appendingPathComponent("hook") }
    var say: URL { folder.appendingPathComponent("crew") }
    var socket: URL { folder.appendingPathComponent("crew.sock") }

    static func shell(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    private func command(_ agent: CrewAgent) -> String { "\(Self.shell(hook.path)) \(agent.id)" }
    /// The file itself, also when it is a link (people keep their settings in a repository of dotfiles)
    private func file(_ agent: CrewAgent) -> URL { home.appendingPathComponent(agent.file).resolvingSymlinksInPath() }

    func isInstalled(_ agent: CrewAgent) -> Bool { FileManager.default.fileExists(atPath: home.appendingPathComponent(agent.home).path) }

    func isConnected(_ agent: CrewAgent) -> Bool {
        guard let data = try? Data(contentsOf: file(agent)) else { return false }
        if agent.wiring == .plugin { return true }
        guard let json = try? CrewJSON.read(data) else { return false }
        return without(json, agent) != json
    }

    /// Writes the command agents run. Done at every start, so it is always the one that goes with this version.
    func prepare() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        for (url, text) in [(hook, Self.hookScript), (say, Self.sayScript)] {
            if (try? Data(contentsOf: url)) != Data(text.utf8) { try Data(text.utf8).write(to: url, options: .atomic) }
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
    }

    func connect(_ agent: CrewAgent) throws {
        try prepare()
        let url = file(agent)
        switch agent.wiring {
        case .plugin:
            try write(Self.openCodePlugin(socket: socket.path), to: url)
        case .hooksFile:
            let entry = CrewJSON.object([.init(key: "type", value: .string("command")), .init(key: "bash", value: .string(command(agent))),
                                         .init(key: "timeoutSec", value: .number(5))])
            try write(CrewJSON.object([.init(key: "version", value: .number(1)),
                                       .init(key: "hooks", value: .object(agent.events.map { .init(key: $0, value: .array([entry])) }))]).written() + "\n", to: url)
        case .groups, .flat, .named:
            var json = without(try current(agent) ?? .object([]), agent)
            add(to: &json, agent)
            try write(json.written() + "\n", to: url)
        }
    }

    func disconnect(_ agent: CrewAgent) throws {
        let url = file(agent)
        switch agent.wiring {
        case .plugin, .hooksFile:
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        case .groups, .flat, .named:
            guard let json = try current(agent) else { return }
            let clean = without(json, agent)
            if clean != json { try write(clean.written() + "\n", to: url) }
        }
    }

    // MARK: The files

    private func current(_ agent: CrewAgent) throws -> CrewJSON? {
        let url = file(agent)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        if data.allSatisfy({ [0x20, 0x0A, 0x0D, 0x09].contains($0) }) { return nil }
        guard let json = try? CrewJSON.read(data), case .object = json else {
            throw Problem(errorDescription: String(localized: "~/\(agent.file) could not be read (it may contain comments). Nothing was changed."))
        }
        if let hooks = json["hooks"], agent.wiring != .named {
            guard case .object = hooks else { throw Problem(errorDescription: String(localized: "The hooks in ~/\(agent.file) are not in the usual form. Nothing was changed.")) }
        }
        // The first version Crew ever saw is kept, in case the user wants it back
        let copy = folder.appendingPathComponent("before-\(agent.id).json")
        if !FileManager.default.fileExists(atPath: copy.path) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: copy, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
        }
        return json
    }

    private func write(_ text: String, to url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let mode = (try? fm.attributesOfItem(atPath: url.path))?[.posixPermissions]
        try Data(text.utf8).write(to: url, options: .atomic)
        if let mode { try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path) }
    }

    private func isOurs(_ handler: CrewJSON) -> Bool {
        guard let c = (handler["command"] ?? handler["bash"])?.text else { return false }
        return c.contains("Notcholino/Crew/hook") || c.contains(hook.path)
    }

    private func add(to json: inout CrewJSON, _ agent: CrewAgent) {
        func handler(_ event: String) -> CrewJSON {
            var seconds = event == "PermissionRequest" ? Self.patience(agent.id) + 15 : 5
            if event == "Interrupt" { seconds = 2 }
            if agent.wiring == .groups(milliseconds: true) { seconds *= 1000 }
            return .object([.init(key: "type", value: .string("command")), .init(key: "command", value: .string(command(agent))),
                            .init(key: "timeout", value: .number(seconds))])
        }
        if agent.wiring == .named {
            json["notcholino"] = .object(agent.events.map { event in
                let tool = event.hasSuffix("ToolUse")
                return .init(key: event, value: .array([tool ? .object([.init(key: "matcher", value: .string("*")), .init(key: "hooks", value: .array([handler(event)]))])
                                                             : handler(event)]))
            })
            return
        }
        if agent.wiring == .flat, json["version"] == nil { json["version"] = .number(1) }
        var hooks = json["hooks"] ?? .object([])
        for event in agent.events {
            let entry: CrewJSON = agent.wiring == .flat ? .object([.init(key: "command", value: .string(command(agent)))])
                                                        : .object([.init(key: "hooks", value: .array([handler(event)]))])
            hooks[event] = .array((hooks[event]?.items ?? []) + [entry])
        }
        json["hooks"] = hooks
    }

    /// The same settings with Crew's own entries gone, and nothing else touched
    private func without(_ json: CrewJSON, _ agent: CrewAgent) -> CrewJSON {
        var json = json
        if agent.wiring == .named { json["notcholino"] = nil; return json }
        guard case .object(let events)? = json["hooks"] else { return json }
        var kept: [CrewJSON.Member] = [], removed = false
        for event in events {
            guard let entries = event.value.items else { kept.append(event); continue }
            var left: [CrewJSON] = []
            for var entry in entries {
                if isOurs(entry) { removed = true; continue }
                if let handlers = entry["hooks"]?.items, handlers.contains(where: isOurs) {
                    removed = true
                    let others = handlers.filter { !isOurs($0) }
                    if others.isEmpty { continue }
                    entry["hooks"] = .array(others)
                }
                left.append(entry)
            }
            if !left.isEmpty || entries.isEmpty { kept.append(.init(key: event.key, value: .array(left))) }
        }
        guard removed else { return json }
        json["hooks"] = kept.isEmpty ? nil : .object(kept)
        return json
    }

    // MARK: What the agents run

    /// Quick, silent and harmless: with Notcholino closed it does nothing, and it never makes an agent fail.
    static let hookScript = """
    #!/bin/sh
    # Notcholino Crew: tells the notch what an AI agent is doing. Everything stays on this Mac.
    # It does nothing while Notcholino is closed. To remove it: Notcholino, Settings, Extensions, Crew, Disconnect.
    s="${0%/*}/crew.sock"
    case "$1" in codex) t=\(patience("codex") + 10) ;; *) t=\(patience("claude") + 10) ;; esac
    if [ -S "$s" ]; then
      /usr/bin/curl -s --connect-timeout 1 --max-time "$t" --unix-socket "$s" -H 'Expect:' -H "X-Agent: $1" -H "X-Pid: $PPID" \\
        -H "X-App: $__CFBundleIdentifier" --data-binary @- http://localhost/hook 2>/dev/null
    else
      cat >/dev/null
    fi
    case "$1" in gemini|antigravity) echo '{}' ;; esac
    exit 0

    """

    /// For anything that is not in the list: a script, a build, an agent of your own
    static let sayScript = """
    #!/bin/sh
    # Notcholino Crew: shows your own scripts and agents in the notch.
    #   crew run make test            shows the command while it runs, and how it ended
    #   crew start "Training"         something began here
    #   crew step "Epoch 3 of 10"     what it is doing now
    #   crew ask "Which dataset?"     it needs you
    #   crew done "Finished"          it ended (or: crew fail "Out of memory")
    # Set CREW_NAME to change the name shown, and CREW_ID to follow more than one thing in the same folder.
    s="${0%/*}/crew.sock"
    id="${CREW_ID:-$PWD}"
    say() {
      [ -S "$s" ] || return 0
      /usr/bin/curl -s --max-time 5 --unix-socket "$s" -H "X-Agent: script" -H "X-Pid: $PPID" -H "X-App: $__CFBundleIdentifier" \\
        --data-urlencode "event=$1" --data-urlencode "text=$2" --data-urlencode "id=$id" --data-urlencode "cwd=$PWD" \\
        --data-urlencode "name=${CREW_NAME:-$name}" http://localhost/say >/dev/null 2>&1 || true
    }
    case "$1" in
      run)
        shift
        [ $# -gt 0 ] || { echo "usage: crew run <command>" >&2; exit 2; }
        name="${1##*/}"; id="${CREW_ID:-run-$$}"
        say start "$*"
        "$@"; code=$?
        if [ "$code" -eq 0 ]; then say done "$*"; else say fail "$* (exit $code)"; fi
        exit "$code" ;;
      start|step|ask|done|fail) say "$1" "$2" ;;
      *) sed -n '3,8p' "$0" | cut -c5-; exit 2 ;;
    esac

    """

    /// OpenCode has plugins instead of hooks. It speaks to the notch in the same words as the others.
    static func openCodePlugin(socket: String) -> String {
        """
        // Notcholino Crew: tells the notch what OpenCode is doing. Everything stays on this Mac.
        // To remove it: Notcholino, Settings, Extensions, Crew, Disconnect (or delete this file).
        import http from "node:http"

        const socketPath = \(CrewJSON.quoted(socket))
        const shared = (globalThis.__notcholinoCrew ??= { all: new Set(), seen: new Set(), sessions: new Map(), tools: new Map(), waiting: new Map() })

        // Resolves with the answer, or null: with Notcholino closed nothing happens
        function send(body, waiting) {
          return new Promise((resolve) => {
            const data = JSON.stringify(body)
            const req = http.request({ socketPath, path: "/hook", method: "POST", headers: {
              "X-Agent": "opencode", "X-Pid": String(process.pid), "X-App": process.env.__CFBundleIdentifier ?? "",
              "Content-Length": Buffer.byteLength(data) } }, (res) => {
              let text = ""
              res.on("data", (d) => (text += d))
              res.on("end", () => { try { resolve(JSON.parse(text)) } catch { resolve(null) } })
              res.on("error", () => resolve(null))
            })
            req.on("error", () => resolve(null))
            if (waiting) shared.waiting.set(waiting, req)
            else req.setTimeout(3000, () => req.destroy())
            req.end(data)
          })
        }

        // A session belongs to one of the folders, and only the plugin loaded for that folder can reach it
        async function first(ask) {
          for (const ctx of shared.all) { try { return (await ask(ctx)) ?? {} } catch {} }
          return null
        }

        async function heard(ctx, e) {
          const d = e.data ?? {}
          // Every folder OpenCode works in loads this plugin, and each hears everything: the first one speaks
          if (e.id) {
            if (shared.seen.has(e.id)) return
            shared.seen.add(e.id)
            if (shared.seen.size > 4000) shared.seen = new Set([...shared.seen].slice(-1000))
          }
          let id = d.sessionID ?? d.form?.sessionID
          if (!id) return
          if (e.type === "session.created") shared.sessions.set(id, { cwd: d.location?.directory, parent: d.parentID, title: d.title })
          let s = shared.sessions.get(id)
          if (!s && /^(session\\.(execution|tool|renamed)|permission|form)/.test(e.type)) {
            let info = await first((c) => c.session.get({ sessionID: id }))
            info = info?.data ?? info
            s = { cwd: info?.location?.directory ?? ctx.location?.directory, parent: info?.parentID, title: info?.title }
            shared.sessions.set(id, s)
          }
          if (!s) return
          const base = { session_id: s.parent ?? id, cwd: s.cwd, ...(s.parent ? { agent_id: id } : {}) }
          const say = (name, more) => send({ ...base, hook_event_name: name, ...more })
          switch (e.type) {
            case "session.renamed": s.title = d.title; return say("SessionTitle", { title: d.title })
            case "session.inbox.enqueued": if (d.item?.type === "user") return say("UserPromptSubmit", { prompt: d.item.payload?.text }); return
            case "session.execution.started": return say(s.parent ? "SubagentStart" : "TurnStart")
            case "session.tool.input.started": shared.tools.set(d.id, d.name); return
            case "session.tool.called": return say("PreToolUse", { tool_name: shared.tools.get(d.id) ?? "", tool_input: d.input })
            case "session.tool.success": case "session.tool.failed": shared.tools.delete(d.id); return say("PostToolUse", {})
            case "session.text.ended": s.last = d.text; return
            case "session.execution.succeeded": return say(s.parent ? "SubagentStop" : "Stop", { last_assistant_message: s.last })
            case "session.execution.failed": return say(s.parent ? "SubagentStop" : "StopFailure", { error: d.error?.message })
            case "session.execution.interrupted": return say(s.parent ? "SubagentStop" : "Interrupt")
            case "session.deleted": case "session.archived": shared.sessions.delete(id); return s.parent ? undefined : say("SessionEnd")
            case "form.created": return say("Notification", { notification_type: "elicitation_dialog", message: d.form.title })
            case "form.replied": case "form.cancelled": return say("PostToolUse", {})
            case "permission.replied": {
              const req = shared.waiting.get(d.requestID)
              shared.waiting.delete(d.requestID)
              req?.destroy()
              return say("PostToolUse", {})
            }
            case "permission.asked": {
              const answer = await send({ ...base, hook_event_name: "PermissionRequest", tool_name: d.action,
                tool_input: { command: (d.resources ?? []).join("\\n") }, always: d.save, message: d.message }, d.id)
              if (!shared.waiting.delete(d.id)) return
              if (["once", "always", "reject"].includes(answer?.decision))
                await first((c) => c.permission.reply({ sessionID: id, requestID: d.id, decision: answer.decision }))
            }
          }
        }

        export default {
          id: "notcholino.crew",
          setup(ctx) {
            const stop = new AbortController()
            shared.all.add(ctx)
            ;(async () => {
              // One after the other, so that things arrive in the order they happened; a question does not hold up the rest
              for await (const e of ctx.event.subscribe({ signal: stop.signal })) {
                const done = heard(ctx, e).catch(() => {})
                if (e.type !== "permission.asked") await done
              }
            })().catch(() => {})
            return () => { shared.all.delete(ctx); stop.abort() }
          },
        }

        """
    }
}

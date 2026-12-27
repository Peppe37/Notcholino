// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What an agent wants to know
struct CrewQuestion: Identifiable, Equatable {
    struct Choice: Equatable {
        struct Option: Equatable { let label: String; let detail: String }
        let question: String
        let options: [Option]
        let several: Bool
    }
    enum Kind: Equatable {
        case permission
        /// One or more questions with ready answers
        case choices([Choice])
    }
    let id = UUID()
    var kind = Kind.permission
    /// "run a command"
    let wants: String
    /// The whole command, or whatever else it is about. Shown in full: nobody should allow something they cannot read.
    let body: String
    /// What "Always allow" would allow, in the agent's words. Nil when it cannot be offered.
    var always: String?
}

/// What happened, in the same words for every agent
enum CrewSignal: Equatable {
    case started
    case prompt(String)
    /// A turn began, or goes on
    case busy
    case tool(String)
    /// Steps of the agent's own plan
    case steps([CrewStep])
    case step(CrewStep)
    case asks(CrewQuestion)
    /// It waits for the user in its own window
    case attention(String)
    case helperStarted(String), helperStopped(String)
    case title(String)
    case finished(String?)
    /// It stopped talking but some of its helpers still work
    case background
    case failed(String?)
    case interrupted
    case ended
}

struct CrewStep: Equatable { let id: String; var done: Bool }

struct CrewReport: Equatable {
    var agent: String
    var name: String
    var session: String
    var folder: String?
    /// From one of the agent's helpers (subagents)
    var helper: String?
    var transcript: String?
    var signal: CrewSignal
}

/// Turns what the agents send into reports. They mostly agree on the words, which is why one extension can do all of them.
enum CrewReader {
    typealias Fields = [String: Any]

    static func read(_ data: Data, from agent: String) -> CrewReport? {
        guard let f = try? JSONSerialization.jsonObject(with: data) as? Fields else { return nil }
        return read(f, from: agent)
    }

    static func read(_ f: Fields, from agent: String) -> CrewReport? {
        func s(_ keys: String...) -> String? { keys.lazy.compactMap { f[$0] as? String }.first { !$0.isEmpty } }
        guard let event = s("hook_event_name", "hookEventName"),
              let session = s("rootConversationId", "session_id", "sessionId", "conversation_id", "conversationId") else { return nil }
        let folders = (f["workspace_roots"] ?? f["workspacePaths"]) as? [String]
        var helper = s("agent_id")
        if let own = s("conversationId"), let root = s("rootConversationId"), own != root { helper = own }
        guard let signal = signal(event, f, agent, helper) else { return nil }
        return CrewReport(agent: agent, name: CrewAgent.name(of: agent), session: session, folder: s("cwd") ?? folders?.first, helper: helper,
                          transcript: s("transcript_path"), signal: signal)
    }

    private static func signal(_ event: String, _ f: Fields, _ agent: String, _ helper: String?) -> CrewSignal? {
        func s(_ keys: String...) -> String? { keys.lazy.compactMap { f[$0] as? String }.first { !$0.isEmpty } }
        let call = f["toolCall"] as? Fields
        let tool = s("tool_name") ?? call?["name"] as? String ?? ""
        let input = (f["tool_input"] ?? call?["args"]) as? Fields ?? [:]

        switch event {
        case "SessionStart", "sessionStart":
            // Compaction starts a session "again" in the middle of the work
            return s("source") == "compact" ? .busy : .started
        case "UserPromptSubmit", "beforeSubmitPrompt", "BeforeAgent": return .prompt(s("prompt") ?? "")
        case "PreInvocation": return (f["invocationNum"] as? Int ?? 0) == 0 && helper == nil ? .prompt(s("lastUserInput") ?? "") : .busy
        case "TurnStart": return .busy
        case "SessionTitle": return s("title").map { .title($0) }
        case "PreToolUse":
            // Asked in the agent's own window as well; the question itself arrives as a permission request where there is one
            return plan(tool, input, f) ?? .tool(doing(tool, input))
        case "PostToolUse", "postToolUse", "AfterTool":
            if let steps = plan(tool, input, f) { return steps }
            return agentTellsBefore(agent) || tool.isEmpty ? .busy : .tool(doing(tool, input))
        case "PermissionRequest": return request(tool, input, f, agent)
        case "Notification":
            switch s("notification_type") ?? "" {
            case "permission_prompt", "ToolPermission": return .attention(s("message") ?? String(localized: "It asks for permission"))
            case "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input": return .attention(s("message") ?? String(localized: "It has a question"))
            default: return nil
            }
        case "SubagentStart": return helper.map { .helperStarted($0) }
        case "SubagentStop", "subagentStop": return helper.map { .helperStopped($0) }
        case "Stop", "stop", "AfterAgent":
            switch s("status", "terminationReason") ?? "" {
            case "aborted", "USER_CANCELED": return .interrupted
            case "error", "ERROR": return .failed(s("error"))
            default: break
            }
            if helper != nil, f["conversationId"] != nil { return .helperStopped(helper!) }
            if f["fullyIdle"] as? Bool == false { return .background }
            let tasks = (f["background_tasks"] as? [Fields] ?? []).compactMap { $0["type"] as? String }
            if tasks.contains(where: { ["subagent", "workflow", "teammate"].contains($0) }) { return .background }
            return .finished(s("last_assistant_message", "prompt_response"))
        case "afterAgentResponse": return .busy
        case "StopFailure", "ErrorOccurred": return .failed(s("error_message", "message", "error"))
        case "Interrupt": return .interrupted
        case "SessionEnd", "sessionEnd": return .ended
        default: return nil
        }
    }

    /// The agents that say what they are about to do. For the others, what they just did is the best there is.
    private static func agentTellsBefore(_ agent: String) -> Bool { ["claude", "codex", "opencode"].contains(agent) }

    // MARK: What it is doing

    static func doing(_ tool: String, _ input: Fields) -> String {
        func s(_ keys: String...) -> String? { keys.lazy.compactMap { input[$0] as? String }.first { !$0.isEmpty } }
        let file = s("file_path", "filePath", "path", "Path", "notebook_path", "target_file").map { ($0 as NSString).lastPathComponent }
        switch tool.lowercased() {
        case "bash", "shell", "execute", "run_shell_command", "run_command", "exec_command", "powershell":
            if let what = s("description", "toolSummary") { return line(what) }
            return s("command", "CommandLine", "cmd").map { String(localized: "Running \(line($0))") } ?? String(localized: "Running a command")
        case "read", "read_file", "readfile", "view": return file.map { String(localized: "Reading \($0)") } ?? String(localized: "Reading")
        case "edit", "write", "multiedit", "notebookedit", "write_file", "edit_file", "replace", "create", "strreplace", "applypatch", "apply_patch", "patch":
            if let file { return String(localized: "Editing \(file)") }
            if let patch = s("command", "patch", "patchText"), let name = patched(patch) { return String(localized: "Editing \(name)") }
            return String(localized: "Editing files")
        case "grep", "glob", "search", "ls", "list", "codesearch", "semanticsearch", "grep_search", "search_file_content", "list_directory":
            return s("pattern", "query").map { String(localized: "Looking for \(line($0))") } ?? String(localized: "Looking through the files")
        case "webfetch", "web_fetch", "fetch": return s("url").flatMap { URL(string: $0)?.host }.map { String(localized: "Reading \($0)") } ?? String(localized: "Reading a web page")
        case "websearch", "web_search", "search_web", "google_web_search": return s("query").map { String(localized: "Searching the web for \(line($0))") } ?? String(localized: "Searching the web")
        case "agent", "task", "subagent", "invoke_subagent": return s("description").map { String(localized: "Helper: \(line($0))") } ?? String(localized: "Working with a helper")
        case "askuserquestion", "ask_question", "question": return String(localized: "Asking you something")
        case "exitplanmode": return String(localized: "Showing you its plan")
        case "": return String(localized: "Working")
        default:
            let parts = tool.components(separatedBy: "__")
            if parts.count >= 3, parts[0] == "mcp" { return String(localized: "Using \(parts[1].replacingOccurrences(of: "_", with: " "))") }
            return String(localized: "Using \(tool)")
        }
    }

    /// The first line, without the spaces around it
    static func line(_ text: String, _ most: Int = 160) -> String {
        let first = text.split(whereSeparator: \.isNewline).lazy.map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        return first.count > most ? first.prefix(most) + "…" : first
    }

    private static func patched(_ patch: String) -> String? {
        for l in patch.split(whereSeparator: \.isNewline) {
            for mark in ["*** Update File: ", "*** Add File: ", "*** Delete File: "] where l.hasPrefix(mark) {
                return (String(l.dropFirst(mark.count)) as NSString).lastPathComponent
            }
        }
        return nil
    }

    // MARK: Its plan

    private static func plan(_ tool: String, _ input: Fields, _ f: Fields) -> CrewSignal? {
        let name = tool.lowercased()
        if ["todowrite", "todo_write", "write_todos", "update_plan"].contains(name) {
            let list = (input["todos"] ?? input["plan"]) as? [Fields] ?? []
            return list.isEmpty ? nil : .steps(list.enumerated().map { CrewStep(id: String($0.offset), done: $0.element["status"] as? String == "completed") })
        }
        guard f["hook_event_name"] as? String == "PostToolUse" else { return nil }
        if name == "taskcreate" {
            let made = (f["tool_response"] as? Fields)?["task"] as? Fields
            return (made?["id"] as? String).map { .step(CrewStep(id: $0, done: false)) }
        }
        if name == "taskupdate", let id = input["taskId"] as? String, let status = input["status"] as? String {
            return .step(CrewStep(id: id, done: status == "completed" || status == "deleted"))
        }
        return nil
    }

    // MARK: What it asks

    private static func request(_ tool: String, _ input: Fields, _ f: Fields, _ agent: String) -> CrewSignal? {
        let known = CrewAgent.all.first { $0.id == agent }
        guard known?.answers == true else { return .attention(String(localized: "It asks for permission")) }
        switch tool {
        case "AskUserQuestion":
            let list = (input["questions"] as? [Fields] ?? []).compactMap { q -> CrewQuestion.Choice? in
                guard let text = q["question"] as? String, let options = q["options"] as? [Fields] else { return nil }
                let labels = options.compactMap { o in (o["label"] as? String).map { CrewQuestion.Choice.Option(label: $0, detail: o["description"] as? String ?? "") } }
                return labels.isEmpty ? nil : .init(question: text, options: labels, several: q["multiSelect"] as? Bool ?? false)
            }
            guard !list.isEmpty, list.count == (input["questions"] as? [Fields])?.count else { return .attention(String(localized: "It has a question")) }
            return .asks(CrewQuestion(kind: .choices(list), wants: String(localized: "ask you something"), body: ""))
        case "ExitPlanMode":
            return .attention(String(localized: "Its plan is ready for you to read"))
        default:
            return .asks(CrewQuestion(wants: wants(tool), body: body(tool, input), always: always(f)))
        }
    }

    private static func wants(_ tool: String) -> String {
        switch tool.lowercased() {
        case "bash", "shell": return String(localized: "run a command")
        case "edit", "write", "multiedit", "apply_patch", "notebookedit": return String(localized: "change a file")
        case "read": return String(localized: "read a file")
        case "webfetch", "web_fetch", "websearch": return String(localized: "use the web")
        case "external_directory": return String(localized: "work outside its folder")
        default:
            let parts = tool.components(separatedBy: "__")
            return parts.count >= 3 && parts[0] == "mcp" ? String(localized: "use \(parts[2]) of \(parts[1])") : tool.isEmpty ? String(localized: "go on") : "use \(tool)"
        }
    }

    private static func body(_ tool: String, _ input: Fields) -> String {
        if let command = input["command"] as? String {
            let why = (input["description"] as? String).map { "\n\n\($0)" } ?? ""
            return command + why
        }
        let path = (input["file_path"] ?? input["path"]) as? String
        if let path, let old = input["old_string"] as? String, let new = input["new_string"] as? String {
            func marked(_ t: String, _ m: String) -> String { t.split(separator: "\n", omittingEmptySubsequences: false).map { m + $0 }.joined(separator: "\n") }
            return "\(path)\n\n\(marked(old, "- "))\n\(marked(new, "+ "))"
        }
        if let path, let content = input["content"] as? String { return "\(path)\n\n\(content)" }
        if let url = input["url"] as? String { return url }
        guard !input.isEmpty, let data = try? JSONSerialization.data(withJSONObject: input, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        else { return tool }
        return String(decoding: data, as: UTF8.self)
    }

    /// Only plain "allow this from now on" rules. Anything else an agent suggests (a different mode, more folders) is for its own window.
    private static func always(_ f: Fields) -> String? {
        if let patterns = f["always"] as? [String], !patterns.isEmpty { return patterns.joined(separator: ", ") }
        guard let list = f["permission_suggestions"] as? [Fields], !list.isEmpty,
              list.allSatisfy({ $0["type"] as? String == "addRules" && $0["behavior"] as? String == "allow" }) else { return nil }
        let rules = list.flatMap { $0["rules"] as? [Fields] ?? [] }.compactMap { r in
            (r["toolName"] as? String).map { t in (r["ruleContent"] as? String).map { "\(t)(\($0))" } ?? "every \(t)" }
        }
        return rules.isEmpty ? nil : rules.joined(separator: ", ")
    }

    // MARK: Answers, in the agent's own words

    enum Answer: Equatable { case allow, always, deny, choices([String: String]) }

    /// Empty means "no opinion": the agent goes on asking in its own window
    static func reply(_ answer: Answer?, to data: Data, from agent: String) -> Data {
        guard let answer, let f = try? JSONSerialization.jsonObject(with: data) as? Fields else { return Data() }
        if agent == "opencode" {
            let word: String
            switch answer { case .allow, .choices: word = "once"; case .always: word = "always"; case .deny: word = "reject" }
            return Data("{\"decision\":\"\(word)\"}".utf8)
        }
        var decision: Fields
        switch answer {
        case .deny: decision = ["behavior": "deny", "message": "The user said no to this in Notcholino."]
        case .allow: decision = ["behavior": "allow"]
        case .always:
            decision = ["behavior": "allow"]
            if agent == "claude", let rules = f["permission_suggestions"] { decision["updatedPermissions"] = rules }
        case .choices(let answers):
            guard var input = f["tool_input"] as? Fields else { return Data() }
            input["answers"] = answers
            decision = ["behavior": "allow", "updatedInput": input]
        }
        return (try? JSONSerialization.data(withJSONObject: ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision] as Fields])) ?? Data()
    }

    // MARK: Scripts

    /// `crew start "Training"`: a form, because a shell script can send one without having to quote anything
    static func script(_ form: [String: String]) -> CrewReport? {
        guard let event = form["event"], let id = form["id"], !id.isEmpty else { return nil }
        let text = form["text"] ?? ""
        let signal: CrewSignal
        switch event {
        case "start": signal = .prompt(text)
        case "step": signal = .tool(line(text))
        case "ask": signal = .attention(line(text))
        case "done": signal = .finished(text)
        case "fail": signal = .failed(text)
        default: return nil
        }
        let name = form["name"].flatMap { $0.isEmpty ? nil : $0 } ?? "Script"
        return CrewReport(agent: "script", name: line(name, 40), session: id, folder: form["cwd"], signal: signal)
    }

    static func form(_ body: Data) -> [String: String] {
        var out: [String: String] = [:]
        for pair in String(decoding: body, as: UTF8.self).split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map {
                $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            }
            if parts.count == 2 { out[parts[0]] = parts[1] }
        }
        return out
    }
}

// MARK: - Limits

/// How much of the plan is used, as Codex writes it in its own record of the session
struct CrewLimits: Equatable {
    struct Window: Equatable { let name: String; let used: Double; let resets: Date }
    let windows: [Window]

    /// From the end of a session file: the last line that has it
    static func read(_ tail: Data) -> CrewLimits? {
        for line in tail.split(separator: 0x0A).reversed() where line.range(of: Data("\"rate_limits\"".utf8)) != nil {
            guard let e = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let limits = (e["payload"] as? [String: Any])?["rate_limits"] as? [String: Any] else { continue }
            let found = ["primary", "secondary"].compactMap { key -> Window? in
                guard let w = limits[key] as? [String: Any], let used = w["used_percent"] as? Double,
                      let minutes = w["window_minutes"] as? Int, let resets = w["resets_at"] as? Double else { return nil }
                let name = minutes >= 10080 ? String(localized: "week") : minutes >= 1440 ? String(localized: "\(minutes / 1440) days") : String(localized: "\(max(1, minutes / 60)) hours")
                return Window(name: name, used: min(max(used, 0), 100), resets: Date(timeIntervalSince1970: resets))
            }
            if !found.isEmpty { return CrewLimits(windows: found) }
        }
        return nil
    }

    /// Claude Code says nothing when Esc stops it; its record of the session does
    static func wasInterrupted(_ tail: Data) -> Bool {
        for line in tail.split(separator: 0x0A).reversed() {
            guard let e = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any], let type = e["type"] as? String,
                  type == "user" || type == "assistant" else { continue }
            guard type == "user", let content = (e["message"] as? [String: Any])?["content"] else { return false }
            let text = content as? String ?? (content as? [[String: Any]])?.last?["text"] as? String ?? ""
            return text.hasPrefix("[Request interrupted by user")
        }
        return false
    }
}

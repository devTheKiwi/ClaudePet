import XCTest
@testable import ClaudePetCore

/// Antigravity 훅 스크립트를 임시 디렉터리에서 실행해 확인한다(실제 /tmp 는 건드리지 않는다).
final class AntigravityHookScriptTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/python3") else { throw XCTSkip("/usr/bin/python3 없음") }
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("claudepet-aghook-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let prefix = AntigravityHookScript.outputPrefix
        XCTAssertTrue(AntigravityHookScript.source.contains(prefix))
        let replaced = AntigravityHookScript.source.replacingOccurrences(of: prefix, with: dir.path + "/claudepet-")
        XCTAssertFalse(replaced.contains(prefix))
        try replaced.write(to: dir.appendingPathComponent("hook.sh"), atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws {
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    private func run(_ event: String?, _ input: String) throws -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [dir.appendingPathComponent("hook.sh").path] + (event.map { [$0] } ?? [])
        let inPipe = Pipe(), outPipe = Pipe()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = Pipe()
        try p.run()
        inPipe.fileHandleForWriting.write(Data(input.utf8))
        try inPipe.fileHandleForWriting.close()
        let out = outPipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: out, as: UTF8.self))
    }

    private func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") || $0.hasSuffix(".tmp") }
    }

    func testEventsWriteAntigravityFileWithClaudeStatusNames() throws {
        let expected = ["SessionStart": "SessionStart", "PreInvocation": "UserPromptSubmit", "PostToolUse": "PostToolUse", "Stop": "Stop"]
        XCTAssertEqual(AntigravityHookScript.statusOfEvent, expected)
        for (event, status) in expected {
            let sid = "3f2a9c10-aaaa-bbbb-cccc-\(event.count)"
            let input = #"{"conversationId":"\#(sid)","workspacePaths":["/work/x","/work/y"],"lastUserInput":"비밀","modelName":"m"}"#
            let r = try run(event, input)
            XCTAssertEqual(r.status, 0)
            XCTAssertEqual(r.out, "{}\n", "표준출력은 결정을 내리지 않는 빈 JSON 하나")
            let data = try XCTUnwrap(FileManager.default.contents(atPath: dir.appendingPathComponent("claudepet-\(sid).json").path), event)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(json["agent"] as? String, "antigravity")
            XCTAssertEqual(json["status"] as? String, status)
            XCTAssertEqual(json["session_id"] as? String, sid)
            XCTAssertEqual(json["cwd"] as? String, "/work/x")
            XCTAssertNotNil(json["ts"] as? Int)
            XCTAssertGreaterThan(json["pid"] as? Int ?? 0, 0)
            XCTAssertEqual(json["agent_pid"] as? Int, 0, "Antigravity 밖에서 부른 훅은 앱 프로세스를 모른다(끝남 판정에 쓰지 않는다)")
            XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("비밀"), "대화 본문은 남기지 않는다")
            XCTAssertEqual(AgentKind.parse(json["agent"]), .antigravity)
            XCTAssertEqual(json["tool"] as? String, "none")   // 도구 이름은 PostToolUse 에서만
        }
    }

    /// 도구 사건은 Claude 도구 이름으로 바꿔 남겨, 앱이 Claude 세션처럼 도구 말풍선을 띄운다. 인자·결과는 남기지 않는다.
    func testPostToolUseRecordsMappedToolNameOnly() throws {
        let cases = [("run_command", "Bash"), ("view_file", "Read"), ("replace_file_content", "Edit"), ("mcp_tool_x", "mcp_tool_x"), ("bad name!", "none")]
        for (i, (name, want)) in cases.enumerated() {
            let sid = "tool-\(i)"
            let input = #"{"conversationId":"\#(sid)","toolCall":{"name":"\#(name)","args":{"CommandLine":"rm -rf 비밀"}},"stepIdx":3}"#
            let r = try run("PostToolUse", input)
            XCTAssertEqual(r.out, "{}\n")
            let data = try XCTUnwrap(FileManager.default.contents(atPath: dir.appendingPathComponent("claudepet-\(sid).json").path), name)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(json["status"] as? String, "PostToolUse")
            XCTAssertEqual(json["tool"] as? String, want, name)
            XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("비밀"), "도구 인자는 남기지 않는다")
        }
        for (k, v) in AntigravityHookScript.toolNames {
            XCTAssertTrue(AntigravityHookScript.source.contains("'\(k)': '\(v)'"), "스크립트와 상수가 같아야 한다: \(k)")
        }
    }

    /// 도구 사건 뒤 바로 오는 모델 호출은 도구 이름을 지우지 않고 이어 남긴다(앱이 2초마다 읽어도 놓치지 않게). 끝(Stop)은 지운다.
    func testPreInvocationKeepsTheLastToolAndStopClearsIt() throws {
        let sid = "carry-1"
        let path = dir.appendingPathComponent("claudepet-\(sid).json").path
        func tool() throws -> String? {
            let data = try XCTUnwrap(FileManager.default.contents(atPath: path))
            return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["tool"] as? String
        }
        _ = try run("PreInvocation", #"{"conversationId":"\#(sid)"}"#)
        XCTAssertEqual(try tool(), "none")
        _ = try run("PostToolUse", #"{"conversationId":"\#(sid)","toolCall":{"name":"view_file"}}"#)
        XCTAssertEqual(try tool(), "Read")
        _ = try run("PreInvocation", #"{"conversationId":"\#(sid)"}"#)
        XCTAssertEqual(try tool(), "Read", "다음 모델 호출이 도구 이름을 덮지 않는다")
        _ = try run("Stop", #"{"conversationId":"\#(sid)"}"#)
        XCTAssertEqual(try tool(), "none")
    }

    /// 이어 남기지 않는 경우: 다른 에이전트·다른 세션·깨진 파일·이상한 도구 이름·오래된(10초 넘은) 기록.
    func testPreInvocationDoesNotCarryFromForeignBrokenOrStaleRecords() throws {
        let now = Int(Date().timeIntervalSince1970)
        let cases: [(String, String)] = [
            ("other-agent", #"{"session_id":"other-agent","agent":"claude","tool":"Bash","ts":\#(now)}"#),
            ("other-sid", #"{"session_id":"someone-else","agent":"antigravity","tool":"Bash","ts":\#(now)}"#),
            ("broken", "{not json"),
            ("bad-tool", #"{"session_id":"bad-tool","agent":"antigravity","tool":"a b c","ts":\#(now)}"#),
            ("stale", #"{"session_id":"stale","agent":"antigravity","tool":"Bash","ts":\#(now - 60)}"#),
            ("no-ts", #"{"session_id":"no-ts","agent":"antigravity","tool":"Bash"}"#),
        ]
        for (sid, prev) in cases {
            let path = dir.appendingPathComponent("claudepet-\(sid).json").path
            try prev.write(toFile: path, atomically: true, encoding: .utf8)
            _ = try run("PreInvocation", #"{"conversationId":"\#(sid)"}"#)
            let data = try XCTUnwrap(FileManager.default.contents(atPath: path))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any], sid)
            XCTAssertEqual(json["tool"] as? String, "none", sid)
        }
    }

    func testIgnoredInputsWriteNothingButStillAnswer() throws {
        let cases: [(String?, String)] = [
            (nil, #"{"conversationId":"abc"}"#),
            ("PreToolUse", #"{"conversationId":"abc"}"#),
            ("PostInvocation", #"{"conversationId":"abc"}"#),
            ("Stop", #"{"conversationId":"../x"}"#),
            ("Stop", #"{"conversationId":"a/b"}"#),
            ("Stop", #"{"conversationId":7}"#),
            ("Stop", "{not json"),
            ("Stop", "[1,2]"),
            ("Stop", ""),
        ]
        for (event, input) in cases {
            let r = try run(event, input)
            XCTAssertEqual(r.status, 0, input)
            XCTAssertEqual(r.out, "{}\n", input)
        }
        XCTAssertEqual(files(), [])
    }

    func testMissingWorkspaceGivesEmptyCwd() throws {
        _ = try run("Stop", #"{"conversationId":"nows"}"#)
        let data = try XCTUnwrap(FileManager.default.contents(atPath: dir.appendingPathComponent("claudepet-nows.json").path))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["cwd"] as? String, "")
    }
}

final class AntigravityHookConfigTests: XCTestCase {
    private let script = "/Users/u/.gemini/config/hooks/claudepet-antigravity-hook.sh"

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testEmptyCreatesOurEntryOnly() throws {
        for input in [nil, Data(), Data("  \n".utf8)] {
            guard case .updated(let data) = AntigravityHookConfig.merge(existing: input, scriptPath: script) else { return XCTFail("updated 가 아님") }
            let root = try object(data)
            XCTAssertEqual(Array(root.keys), ["claudepet-antigravity"])
            let entry = try XCTUnwrap(root["claudepet-antigravity"] as? [String: Any])
            XCTAssertEqual(Set(entry.keys), ["SessionStart", "PreInvocation", "PostToolUse", "Stop"])
            XCTAssertFalse(entry.keys.contains("PreToolUse"), "결정이 필수인 사건은 쓰지 않는다")
            for event in AntigravityHookConfig.events {
                let list = try XCTUnwrap(entry[event] as? [[String: Any]])
                XCTAssertEqual(list.count, 1)
                var handler = list[0]
                if event == "PostToolUse" {   // 도구 사건은 {matcher, hooks} 묶음
                    XCTAssertEqual(handler["matcher"] as? String, ".*")
                    let hooks = try XCTUnwrap(handler["hooks"] as? [[String: Any]])
                    XCTAssertEqual(hooks.count, 1)
                    handler = hooks[0]
                }
                XCTAssertEqual(handler["type"] as? String, "command")
                XCTAssertEqual(handler["command"] as? String, "\(script) \(event)")
                XCTAssertEqual(handler["timeout"] as? Int, 10)
            }
        }
    }

    /// 기존 항목의 글자·순서는 그대로 두고 맨 끝에만 끼운다.
    func testAppendsAtTheEndKeepingExistingTextAndOrder() throws {
        let existing = """
        {
          "session-footer": {"Stop": [{"type": "command", "command": "/a.sh"}]},
          "block-no-verify": {"PreToolUse": [{"matcher": "run_command", "hooks": [{"type": "command", "command": "/b.sh"}]}]}
        }

        """
        guard case .updated(let data) = AntigravityHookConfig.merge(existing: Data(existing.utf8), scriptPath: script) else { return XCTFail() }
        let text = String(decoding: data, as: UTF8.self)
        let keptHead = """
        {
          "session-footer": {"Stop": [{"type": "command", "command": "/a.sh"}]},
          "block-no-verify": {"PreToolUse": [{"matcher": "run_command", "hooks": [{"type": "command", "command": "/b.sh"}]}]}
        """
        XCTAssertTrue(text.hasPrefix(keptHead + ","), text)
        let footer = try XCTUnwrap(text.range(of: "session-footer")).lowerBound
        let block = try XCTUnwrap(text.range(of: "block-no-verify")).lowerBound
        let ours = try XCTUnwrap(text.range(of: "claudepet-antigravity")).lowerBound
        XCTAssertLessThan(footer, block)
        XCTAssertLessThan(block, ours)
        let root = try object(data)
        XCTAssertEqual(root.count, 3)
        XCTAssertNotNil(root["session-footer"])
    }

    func testEmptyObjectGetsNoLeadingComma() throws {
        guard case .updated(let data) = AntigravityHookConfig.merge(existing: Data("{}".utf8), scriptPath: script) else { return XCTFail() }
        XCTAssertEqual(try object(data).count, 1)
    }

    func testExistingEntryIsLeftAloneEvenIfDisabledOrDifferent() {
        let disabled = #"{"claudepet-antigravity": {"enabled": false, "Stop": []}}"#
        XCTAssertEqual(AntigravityHookConfig.merge(existing: Data(disabled.utf8), scriptPath: script), .unchanged)
        guard case .updated(let first) = AntigravityHookConfig.merge(existing: nil, scriptPath: script) else { return XCTFail() }
        XCTAssertEqual(AntigravityHookConfig.merge(existing: first, scriptPath: script), .unchanged)   // 두 번 해도 같다
    }

    func testUnknownShapesAreNotTouched() {
        for bad in ["{not json", "[1]", "\"x\"", "{\"a\":1} trailing"] {
            XCTAssertEqual(AntigravityHookConfig.merge(existing: Data(bad.utf8), scriptPath: script), .unparseable, bad)
        }
    }

    func testUnsafeScriptPathIsRefused() {
        for path in ["relative/hook.sh", "/Users/a b/hook.sh", "/x/$(rm).sh", "/x/`a`.sh", "/x/'q'.sh", "/x/a;b.sh", "/x/#a.sh", "/x/a|b.sh", "/x/한글.sh"] {
            XCTAssertFalse(AntigravityHookConfig.isSafeScriptPath(path), path)
            XCTAssertEqual(AntigravityHookConfig.merge(existing: nil, scriptPath: path), .unparseable, path)
        }
        XCTAssertTrue(AntigravityHookConfig.isSafeScriptPath(script))
    }
}

final class AntigravitySessionTests: XCTestCase {
    func testStuckWorkingTurnsIdleAfterHalfAnHour() {
        XCTAssertEqual(AntigravitySession.stuckAfterSeconds, CodexRollout.stuckAfterSeconds)
        XCTAssertTrue(AntigravitySession.stillWorking(recordedAt: 1000, now: 1000))
        XCTAssertTrue(AntigravitySession.stillWorking(recordedAt: 1000, now: 1000 + 1800))
        XCTAssertFalse(AntigravitySession.stillWorking(recordedAt: 1000, now: 1000 + 1801))
    }
}

final class AntigravitySessionEndTests: XCTestCase {
    func testSessionEndsWhenTheRecordedProcessIsGone() {
        XCTAssertTrue(AntigravitySession.ended(pid: 22445, processExists: { _ in false }))
        XCTAssertFalse(AntigravitySession.ended(pid: 22445, processExists: { _ in true }))
        XCTAssertFalse(AntigravitySession.ended(pid: 22445, processExists: { _ in nil }), "모르면 끝난 것으로 보지 않는다")
        XCTAssertFalse(AntigravitySession.ended(pid: 0, processExists: { _ in false }))
        XCTAssertFalse(AntigravitySession.ended(pid: -3, processExists: { _ in false }))
        XCTAssertFalse(AntigravitySession.ended(pid: Int(Int32.max) + 1, processExists: { _ in false }))
    }
}

final class AntigravityHookEntryPresenceTests: XCTestCase {
    func testHasEntry() {
        XCTAssertFalse(AntigravityHookConfig.hasEntry(nil))
        XCTAssertFalse(AntigravityHookConfig.hasEntry(Data("{not json".utf8)))
        XCTAssertFalse(AntigravityHookConfig.hasEntry(Data(#"{"other": {}}"#.utf8)))
        XCTAssertTrue(AntigravityHookConfig.hasEntry(Data(#"{"claudepet-antigravity": {}}"#.utf8)))
    }
}

/// Antigravity 앱을 끄면 그 앱의 세션 펫도 퇴장한다
final class AntigravityAppGoneTests: XCTestCase {
    private let ts = 1_795_700_000
    private func gone(pid: Int = 0, app: String = "com.google.antigravity", alive: Bool? = true,
                      presence: AntigravitySession.AppPresence) -> Bool {
        AntigravitySession.appGone(agentPid: pid, app: app, recordedAt: ts,
                                   processExists: { _ in alive }, presence: { _ in presence })
    }
    private func at(_ offset: Int) -> AntigravitySession.AppPresence { .running(launchedAt: Date(timeIntervalSince1970: Double(ts + offset))) }

    /// 앱이 같은 실행으로 떠 있으면 언어 서버(agent_pid)만 끝나도 빼지 않는다. 앱 상태를 모를 때만 pid 로 본다.
    func testServerPidIsOnlyAFallbackToTheAppState() {
        XCTAssertFalse(gone(pid: 22445, alive: false, presence: at(-600)), "앱이 같은 실행으로 떠 있으면 서버만 다시 떠도 남는다")
        XCTAssertTrue(gone(pid: 22445, alive: false, presence: at(60)), "다시 켠 앱이면 끝났다")
        XCTAssertTrue(gone(pid: 22445, alive: false, presence: .running(launchedAt: nil)), "켜진 시각을 모르면 pid 로 본다")
        XCTAssertFalse(gone(pid: 22445, alive: true, presence: .running(launchedAt: nil)))
        XCTAssertTrue(gone(pid: 22445, app: "", alive: false, presence: .notRunning), "앱 값이 없으면 pid 로 본다")
    }

    func testAppNotRunningMeansGoneForBothAppAndIde() {
        XCTAssertTrue(gone(presence: .notRunning))
        XCTAssertTrue(gone(app: "com.google.antigravity-ide", presence: .notRunning))
        XCTAssertTrue(gone(pid: 22445, alive: nil, presence: .notRunning), "pid 를 모르면 앱으로 판정한다")
    }

    /// 앱이 켜져 있는 동안 쉬는 세션 펫은 남는다.
    func testRunningAppKeepsItsSessions() {
        XCTAssertFalse(gone(presence: at(-600)))
        XCTAssertFalse(gone(presence: at(2)), "기록과 거의 같은 때 켜진 것은 같은 실행으로 본다")
        XCTAssertFalse(gone(presence: .running(launchedAt: nil)), "켜진 시각을 모르면 빼지 않는다")
    }

    /// 다시 켠 앱은 그 전 실행의 기록을 넘겨받지 않는다(같은 대화를 이어 쓰면 훅이 새로 기록해 다시 나온다).
    func testRecordFromAnEarlierRunIsGoneAfterRelaunch() {
        XCTAssertTrue(gone(presence: at(60)))
    }

    /// 앱과 IDE 는 따로 본다: 앱만 꺼지고 IDE 가 켜져 있으면 IDE 세션은 남고 앱 세션만 빠진다.
    func testAppAndIdeAreJudgedSeparately() {
        let presence: (String) -> AntigravitySession.AppPresence = { $0 == "com.google.antigravity-ide" ? self.at(-600) : .notRunning }
        XCTAssertTrue(AntigravitySession.appGone(agentPid: 0, app: "com.google.antigravity", recordedAt: ts,
                                                 processExists: { _ in nil }, presence: presence))
        XCTAssertFalse(AntigravitySession.appGone(agentPid: 0, app: "com.google.antigravity-ide", recordedAt: ts,
                                                  processExists: { _ in nil }, presence: presence))
    }

    /// Antigravity 앱이 아닌 번들(환경 변수로 들어온 값 등)과 빈 값은 앱 판정에 쓰지 않는다.
    func testUnknownAppIsNeverJudged() {
        XCTAssertFalse(gone(app: "", presence: .notRunning))
        XCTAssertFalse(gone(app: "com.apple.Terminal", presence: .notRunning))
        XCTAssertEqual(AntigravitySession.appBundleIds, ["com.google.antigravity", "com.google.antigravity-ide"])
    }
}

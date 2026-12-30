import XCTest
@testable import ClaudePetCore

final class CodexRolloutTests: XCTestCase {
    private let rollout = "rollout-2025-01-02T03-04-05-00000000-0000-7000-8000-000000000001.jsonl"
    private let id = "00000000-0000-7000-8000-000000000001"

    private func head(source: String, threadSource: String?, cwd: String = "/home/me/proj") -> String {
        let thread = threadSource.map { ",\"thread_source\":\"\($0)\"" } ?? ""
        return "{\"timestamp\":\"2025-01-02T03:04:05.000Z\",\"ordinal\":0,\"type\":\"session_meta\",\"payload\":{\"id\":\"\(id)\","
            + "\"cwd\":\"\(cwd)\",\"originator\":\"Codex Desktop\",\"source\":\(source)\(thread),\"base_instructions\":{\"text\":\"잘린 긴 글"
    }

    private func event(_ type: String) -> String {
        "{\"timestamp\":\"2025-01-02T03:05:00.000Z\",\"ordinal\":9,\"type\":\"event_msg\",\"payload\":{\"type\":\"\(type)\",\"turn_id\":\"t\"}}"
    }

    func testSessionIdFromFileName() {
        XCTAssertEqual(CodexRollout.sessionId(fileName: rollout), id)
        XCTAssertNil(CodexRollout.sessionId(fileName: "rollout-short.jsonl"))
        XCTAssertNil(CodexRollout.sessionId(fileName: "notes-\(id).jsonl"))
        XCTAssertNil(CodexRollout.sessionId(fileName: "rollout-2025-01-02T03-04-05-\(id).json"))
        XCTAssertNil(CodexRollout.sessionId(fileName: "rollout-2025-01-02T03-04-05-zz000000-0000-7000-8000-000000000001.jsonl"))
    }

    func testUserThreadIsShown() {
        let meta = CodexRollout.meta(fileName: rollout, head: head(source: "\"vscode\"", threadSource: "user"))
        XCTAssertEqual(meta, CodexRollout.Meta(sessionId: id, cwd: "/home/me/proj", isUserThread: true, origin: .desktop))
    }

    func testSubagentAndGuardianAreNotShown() {
        let guardian = head(source: "{\"subagent\":{\"other\":\"guardian\"}}", threadSource: "guardian_review")
        XCTAssertEqual(CodexRollout.meta(fileName: rollout, head: guardian)?.isUserThread, false)
        let spawned = head(source: "{\"subagent\":{\"thread_spawn\":{\"depth\":1}}}", threadSource: "subagent")
        XCTAssertEqual(CodexRollout.meta(fileName: rollout, head: spawned)?.isUserThread, false)
        let agentMade = head(source: "\"vscode\"", threadSource: "agent_created_thread")
        XCTAssertEqual(CodexRollout.meta(fileName: rollout, head: agentMade)?.isUserThread, true)
        let unknown = head(source: "\"vscode\"", threadSource: "something_new")
        XCTAssertEqual(CodexRollout.meta(fileName: rollout, head: unknown)?.isUserThread, false)
    }

    func testOldRecordWithoutThreadSourceCountsAsUser() {
        XCTAssertEqual(CodexRollout.meta(fileName: rollout, head: head(source: "\"cli\"", threadSource: nil))?.isUserThread, true)
    }

    func testCwdIsUnescaped() {
        let meta = CodexRollout.meta(fileName: rollout, head: head(source: "\"cli\"", threadSource: "user", cwd: "/home/me/My\\u00b7App/a \\\"b\\\""))
        XCTAssertEqual(meta?.cwd, "/home/me/My·App/a \"b\"")
    }

    func testOrigin() {
        XCTAssertEqual(CodexRollout.Origin.parse(originator: "Codex Desktop"), .desktop)
        XCTAssertEqual(CodexRollout.Origin.parse(originator: "codex-tui"), .terminal)
        XCTAssertEqual(CodexRollout.Origin.parse(originator: "codex_vscode"), .other)
        XCTAssertEqual(CodexRollout.Origin.parse(originator: nil), .other)
    }

    func testNotASessionRecord() {
        XCTAssertNil(CodexRollout.meta(fileName: rollout, head: "{\"type\":\"event_msg\"}"))
        XCTAssertNil(CodexRollout.meta(fileName: "other.jsonl", head: head(source: "\"cli\"", threadSource: "user")))
    }

    func testLastTaskEvent() {
        XCTAssertEqual(CodexRollout.lastTaskEvent(tail: [event("task_started"), event("token_count")].joined(separator: "\n")), .working)
        XCTAssertEqual(CodexRollout.lastTaskEvent(tail: [event("task_started"), event("task_complete"), ""].joined(separator: "\n")), .idle)
        XCTAssertEqual(CodexRollout.lastTaskEvent(tail: [event("task_complete"), event("task_started")].joined(separator: "\n")), .working)
        XCTAssertEqual(CodexRollout.lastTaskEvent(tail: [event("task_started"), event("turn_aborted")].joined(separator: "\n")), .idle)
        XCTAssertNil(CodexRollout.lastTaskEvent(tail: [event("item_completed"), event("token_count")].joined(separator: "\n")))
        XCTAssertNil(CodexRollout.lastTaskEvent(tail: ""))
    }

    /// 사용자가 쓴 글에 같은 낱말이 있어도 작업 줄로 세지 않는다 (본문 속 따옴표는 \" 로 적힌다)
    func testTaskWordsInsideMessageTextAreIgnored() {
        let message = "{\"timestamp\":\"t\",\"ordinal\":3,\"type\":\"response_item\",\"payload\":{\"type\":\"message\","
            + "\"text\":\"{\\\"type\\\":\\\"event_msg\\\",\\\"payload\\\":{\\\"type\\\":\\\"task_started\\\"}}\"}}"
        XCTAssertEqual(CodexRollout.lastTaskEvent(tail: [event("task_complete"), message].joined(separator: "\n")), .idle)
    }

    func testActivity() {
        XCTAssertEqual(CodexRollout.activity(lastEvent: .working, secondsSinceWrite: 600), .working)
        XCTAssertEqual(CodexRollout.activity(lastEvent: .working, secondsSinceWrite: CodexRollout.stuckAfterSeconds + 1), .idle)
        XCTAssertEqual(CodexRollout.activity(lastEvent: .idle, secondsSinceWrite: 0), .idle)
        XCTAssertEqual(CodexRollout.activity(lastEvent: nil, secondsSinceWrite: 30), .working)
        XCTAssertEqual(CodexRollout.activity(lastEvent: nil, secondsSinceWrite: CodexRollout.recentWriteSeconds + 1), .idle)
    }
}

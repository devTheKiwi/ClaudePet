import XCTest
@testable import ClaudePetCore

final class CodexSessionScannerTests: XCTestCase {
    private var root: URL!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("codex-scan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("2025/01/02"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func id(_ n: Int) -> String { String(format: "00000000-0000-7000-8000-%012d", n) }

    private func file(_ n: Int) -> URL {
        root.appendingPathComponent("2025/01/02/rollout-2025-01-02T03-04-05-\(id(n)).jsonl")
    }

    private func head(_ n: Int, source: String = "\"vscode\"", thread: String = "user", originator: String = "Codex Desktop") -> String {
        "{\"timestamp\":\"t\",\"ordinal\":0,\"type\":\"session_meta\",\"payload\":{\"id\":\"\(id(n))\",\"cwd\":\"/work/p\(n)\","
            + "\"originator\":\"\(originator)\",\"source\":\(source),\"thread_source\":\"\(thread)\",\"base_instructions\":{}}}\n"
    }

    private func event(_ type: String) -> String {
        "{\"timestamp\":\"t\",\"ordinal\":1,\"type\":\"event_msg\",\"payload\":{\"type\":\"\(type)\"}}\n"
    }

    private func write(_ n: Int, _ text: String, age: Int = 0) throws {
        try Data(text.utf8).write(to: file(n))
        try touch(n, age: age)
    }

    private func append(_ n: Int, _ text: String, age: Int = 0) throws {
        let handle = try FileHandle(forWritingTo: file(n))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
        try handle.close()
        try touch(n, age: age)
    }

    private func touch(_ n: Int, age: Int) throws {
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-Double(age))], ofItemAtPath: file(n).path)
    }

    private func scan(_ scanner: CodexSessionScanner, hide: Int = 900, excluding: Set<String> = []) -> [String: CodexRollout.Activity] {
        Dictionary(uniqueKeysWithValues: scanner.scan(now: now, idleHideAfter: hide, excluding: excluding).map { ($0.sessionId, $0.activity) })
    }

    func testFindsUserSessionsAndSkipsSubagents() throws {
        try write(1, head(1) + event("task_started"))
        try write(2, head(2) + event("task_started") + event("task_complete"))
        try write(3, head(3, source: "{\"subagent\":{\"other\":\"guardian\"}}", thread: "guardian_review") + event("task_started"))
        try write(4, head(4, thread: "agent_created_thread") + event("task_started"))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [id(1): .working, id(2): .idle, id(4): .working])
        XCTAssertEqual(scanner.knownIds, [id(1), id(2), id(4)])
    }

    func testExcludedSessionIsNotShownTwice() throws {
        try write(1, head(1) + event("task_started"))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner, excluding: [id(1)]), [:])
        XCTAssertEqual(scanner.knownIds, [id(1)])
    }

    func testIdleSessionHidesButIsRemembered_untilKeepWindowEnds() throws {
        try write(1, head(1) + event("task_complete"), age: 1000)
        try write(2, head(2) + event("task_complete"), age: 8000)
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner, hide: 900), [:])
        XCTAssertEqual(scanner.knownIds, [id(1)])
        XCTAssertEqual(scan(scanner, hide: 7200), [id(1): .idle])
    }

    /// Codex 가 파일을 만들고 첫 줄을 쓰기 전에 훑어도, 첫 줄이 쓰이면 세션이 나타난다
    func testFileSeenBeforeItsFirstLineIsReadAgain() throws {
        try write(1, "")
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [:])
        try write(1, String(head(1).prefix(40)))
        XCTAssertEqual(scan(scanner), [:])
        try write(1, head(1) + event("task_started"))
        XCTAssertEqual(scan(scanner), [id(1): .working])
    }

    /// 한 턴이 아주 길어 작업 줄이 멀리 있어도, 한 번 본 `task_started` 는 `task_complete` 를 볼 때까지 유지된다 (상태가 깜박이지 않게)
    func testLongTurnStaysWorkingWhileRecordGoesQuiet() throws {
        try write(1, head(1) + event("task_started"))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [id(1): .working])
        let filler = String(repeating: event("item_completed"), count: 30_000)   // 약 2MB
        try append(1, filler, age: 300)
        XCTAssertEqual(scan(scanner), [id(1): .working])
        try append(1, event("task_complete"), age: 0)
        XCTAssertEqual(scan(scanner), [id(1): .idle])
    }

    func testLineSplitAcrossTwoReadsIsJoined() throws {
        try write(1, head(1) + event("task_started"))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [id(1): .working])
        let line = event("task_complete")
        try append(1, String(line.prefix(60)))
        XCTAssertEqual(scan(scanner), [id(1): .working])
        try append(1, String(line.dropFirst(60)))
        XCTAssertEqual(scan(scanner), [id(1): .idle])
    }

    /// 앱을 켰을 때 이미 아주 긴 턴 중이라 작업 줄을 못 본 경우: 기록이 늘고 있으면 작업 중
    func testNoTaskLineSeenFallsBackToRecentWrite() throws {
        try write(1, head(1) + event("item_completed"), age: 10)
        try write(2, head(2) + event("item_completed"), age: 300)
        XCTAssertEqual(scan(CodexSessionScanner(root: root)), [id(1): .working, id(2): .idle])
    }

    func testRewrittenShorterFileStartsOver() throws {
        try write(1, head(1) + event("task_started") + String(repeating: event("item_completed"), count: 50))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [id(1): .working])
        try write(1, head(1) + event("task_complete"))
        XCTAssertEqual(scan(scanner), [id(1): .idle])
    }

    func testDesktopOriginIsReported() throws {
        try write(1, head(1) + event("task_started"))
        try write(2, head(2, originator: "codex_vscode") + event("task_started"))
        let found = CodexSessionScanner(root: root).scan(now: now, idleHideAfter: 900)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: found.map { ($0.sessionId, $0.isDesktop) }), [id(1): true, id(2): false])
        XCTAssertEqual(found.first(where: { $0.sessionId == id(1) })?.cwd, "/work/p1")
    }

    func testLinkedRecordIsNotFollowed() throws {
        let outside = root.appendingPathComponent("outside.txt")
        try Data((head(1) + event("task_started")).utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: file(1), withDestinationURL: outside)
        XCTAssertEqual(scan(CodexSessionScanner(root: root)), [:])
    }

    // MARK: - 끝부분만 읽는 경로 (시험에서는 창을 4KB 로 줄인다)

    private let window: UInt64 = 4096
    private func filler(_ bytes: Int) -> String {
        String(repeating: event("item_completed"), count: bytes / event("item_completed").utf8.count + 1)
    }

    func testFirstSightOfBigFileReadsOnlyTheEnd() throws {
        try write(1, head(1) + event("task_complete") + filler(20_000) + event("task_started") + filler(1_000), age: 300)
        try write(2, head(2) + event("task_started") + filler(20_000), age: 300)   // 작업 줄이 창 밖 → 기록이 멈췄으니 쉬는 중
        try write(3, head(3) + event("task_started") + filler(20_000), age: 10)    // 작업 줄이 창 밖 → 기록이 늘고 있으니 작업 중
        let scanner = CodexSessionScanner(root: root, bootstrapBytes: window)
        XCTAssertEqual(scan(scanner), [id(1): .working, id(2): .idle, id(3): .working])
    }

    /// 한꺼번에 창보다 많이 늘면 그 사이를 건너뛰므로, 전에 본 작업 줄을 믿지 않는다
    func testBigJumpForgetsTheOldTaskLine() throws {
        try write(1, head(1) + event("task_started") + event("task_complete"))
        let scanner = CodexSessionScanner(root: root, bootstrapBytes: window)
        XCTAssertEqual(scan(scanner), [id(1): .idle])
        try append(1, event("task_started") + filler(20_000), age: 5)
        XCTAssertEqual(scan(scanner), [id(1): .working])
        try append(1, filler(20_000) + event("task_complete") + filler(500), age: 5)
        XCTAssertEqual(scan(scanner), [id(1): .idle])
    }

    func testWindowStartingExactlyAtLineStartKeepsThatLine() throws {
        let tail = event("task_started") + filler(3_000)
        let padded = tail + String(repeating: event("item_completed"), count: 0)
        let need = Int(window) - padded.utf8.count
        XCTAssertGreaterThan(need, 0)
        // 창 크기에 딱 맞게 끝부분을 만든다: [앞부분][task_started 줄 … 끝] 에서 뒤쪽이 정확히 window 바이트
        let body = event("task_started") + String(repeating: "x", count: need - 1) + "\n" + String(filler(3_000).dropFirst(0))
        let exact = String(body.utf8.suffix(Int(window)))!
        XCTAssertTrue(exact.hasPrefix("{\"timestamp\""))
        try write(1, head(1) + event("task_complete") + filler(10_000) + exact, age: 300)
        XCTAssertEqual(scan(CodexSessionScanner(root: root, bootstrapBytes: window)), [id(1): .working])
    }

    /// 훅 상태 파일 때문에 빠져 있던 세션은, 훅 파일이 사라지면 그동안 늘어난 기록을 따라잡는다
    func testCatchesUpAfterHookStateFileGoesAway() throws {
        try write(1, head(1) + event("task_started"))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [id(1): .working])
        try append(1, filler(2_000) + event("task_complete"))
        XCTAssertEqual(scan(scanner, excluding: [id(1)]), [:])
        try append(1, filler(2_000))
        XCTAssertEqual(scan(scanner), [id(1): .idle])
    }

    func testVeryLongLineWithoutBreakIsDropped() throws {
        try write(1, head(1) + event("task_started"))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [id(1): .working])
        try append(1, String(repeating: "x", count: 1_100_000))
        XCTAssertEqual(scan(scanner), [id(1): .working])
        try append(1, "\n" + event("task_complete"))
        XCTAssertEqual(scan(scanner), [id(1): .idle])
    }

    /// 첫 줄이 쓰이는 중이면 출처 표시가 아직 없을 수 있다 → 줄이 끝날 때까지 판정을 미룬다 (하위 에이전트를 사용자 세션으로 굳히지 않게)
    func testHalfWrittenFirstLineIsNotJudgedYet() throws {
        let line = head(3, source: "{\"subagent\":{\"other\":\"guardian\"}}", thread: "guardian_review")
        let cut = line.range(of: "\"source\"")!.lowerBound
        try write(1, String(line[..<cut]).replacingOccurrences(of: id(3), with: id(1)))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scan(scanner), [:])
        XCTAssertEqual(scanner.knownIds, [])
        try write(1, line.replacingOccurrences(of: id(3), with: id(1)) + event("task_started"))
        XCTAssertEqual(scan(scanner), [:])
        XCTAssertEqual(scanner.knownIds, [])
    }

    // MARK: - 끝난 터미널 세션 빼기

    private func live(_ n: Int, _ activity: CodexRollout.Activity, age: Int, cwd: String = "/w/a", terminal: Bool = true) -> CodexLiveSession {
        CodexLiveSession(sessionId: id(n), cwd: cwd, activity: activity, modified: now.addingTimeInterval(-Double(age)),
                         isDesktop: !terminal, isTerminal: terminal)
    }

    private func kept(_ sessions: [CodexLiveSession], _ cwds: [String]) -> [String] {
        CodexSessionScanner.liveTerminalSessions(sessions, terminalCwds: cwds).map(\.sessionId)
    }

    func testEndedTerminalSessionLeavesWhenItsProcessIsGone() {
        XCTAssertEqual(kept([live(1, .idle, age: 5)], []), [])
        XCTAssertEqual(kept([live(1, .idle, age: 5)], ["/w/a"]), [id(1)])
        XCTAssertEqual(kept([live(1, .idle, age: 5)], ["/w/a/"]), [id(1)])
    }

    func testDesktopSessionsAreUntouched() {
        XCTAssertEqual(kept([live(1, .idle, age: 5, terminal: false), live(2, .idle, age: 9)], []), [id(1)])
    }

    func testWorkingTerminalSessionAlwaysStays() {
        XCTAssertEqual(kept([live(1, .working, age: 5)], []), [id(1)])
    }

    /// 폴더가 다르면 어느 창이 끝났는지 정확히 가려진다: 방금까지 쓰던 세션을 끝내도 오래 쉰 다른 창의 세션이 남는다
    func testDifferentFoldersAreMatchedExactly() {
        let sessions = [live(1, .idle, age: 5, cwd: "/w/a"), live(2, .idle, age: 2000, cwd: "/w/b")]
        XCTAssertEqual(kept(sessions, ["/w/b"]), [id(2)])
        XCTAssertEqual(kept(sessions, ["/w/a"]), [id(1)])
        XCTAssertEqual(kept(sessions, ["/w/a", "/w/b"]), [id(1), id(2)])
    }

    /// 같은 폴더에서 터미널 둘 중 하나를 끝내면 가장 오래 쉰 쪽이 빠진다. 순서는 그대로 둔다
    func testSameFolderOldestIdleLeavesFirst() {
        let sessions = [live(1, .idle, age: 300), live(2, .idle, age: 20), live(3, .idle, age: 100)]
        XCTAssertEqual(kept(sessions, ["/w/a", "/w/a", "/w/a"]), [id(1), id(2), id(3)])
        XCTAssertEqual(kept(sessions, ["/w/a", "/w/a"]), [id(2), id(3)])
        XCTAssertEqual(kept(sessions, ["/w/a"]), [id(2)])
    }

    /// 일하는 세션이 프로세스 하나를 차지하므로, 같은 폴더의 쉬는 세션 자리는 그만큼 준다
    func testWorkingSessionUsesOneProcessSlot() {
        let sessions = [live(1, .idle, age: 20), live(2, .working, age: 1), live(3, .idle, age: 100)]
        XCTAssertEqual(kept(sessions, ["/w/a", "/w/a"]), [id(1), id(2)])
        XCTAssertEqual(kept(sessions, ["/w/a"]), [id(2)])
    }

    /// 일하는 세션이 프로세스보다 많으면(일하던 창을 그냥 닫아 끝 줄이 안 남은 경우) 일하는 세션은 모두 남고 쉬는 세션 자리는 없다
    func testMoreWorkingSessionsThanProcesses() {
        let sessions = [live(1, .working, age: 1), live(2, .working, age: 400), live(3, .idle, age: 5)]
        XCTAssertEqual(kept(sessions, ["/w/a"]), [id(1), id(2)])
        XCTAssertEqual(kept(sessions, ["/w/a", "/w/a", "/w/a"]), [id(1), id(2), id(3)])
    }

    /// 다른 폴더에서 연 프로세스(`--cd` 등)나 폴더를 못 읽은 프로세스는 남는 자리로 쳐서, 살아 있는 세션을 잘못 빼지 않는다
    func testProcessInUnknownFolderKeepsAnUnmatchedSession() {
        let sessions = [live(1, .idle, age: 50, cwd: "/w/a"), live(2, .idle, age: 5, cwd: "/w/b")]
        XCTAssertEqual(kept(sessions, ["/elsewhere"]), [id(2)])
        XCTAssertEqual(kept(sessions, [""]), [id(2)])
        XCTAssertEqual(kept(sessions, ["/w/a", "/elsewhere"]), [id(1), id(2)])
        XCTAssertEqual(kept(sessions, ["/w/a"]), [id(1)])   // 짝이 맞는 프로세스는 남는 자리가 아니다
    }

    /// 한 폴더에서 세션보다 많이 도는 프로세스도 남는 자리다 (그 폴더에서 `--cd` 로 다른 폴더의 세션을 연 경우)
    func testSurplusProcessInAMatchedFolderKeepsAnUnmatchedSession() {
        let sessions = [live(1, .idle, age: 50, cwd: "/w/a"), live(2, .idle, age: 5, cwd: "/w/x")]
        XCTAssertEqual(kept(sessions, ["/w/a", "/w/a"]), [id(1), id(2)])
        XCTAssertEqual(kept([live(1, .working, age: 1, cwd: "/w/a"), live(2, .idle, age: 5, cwd: "/w/x")], ["/w/a", "/w/a"]), [id(1), id(2)])
        XCTAssertEqual(kept(sessions, ["/w/a"]), [id(1)])
    }

    func testScanDropsEndedTerminalSessionOnlyWhenProcessesAreKnown() throws {
        try write(1, head(1, originator: "codex-tui") + event("task_started") + event("task_complete"))
        try write(2, head(2) + event("task_complete"))
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(Set(scanner.scan(now: now, idleHideAfter: 900).map(\.sessionId)), [id(1), id(2)])
        XCTAssertEqual(scanner.scan(now: now, idleHideAfter: 900, terminalCwds: []).map(\.sessionId), [id(2)])
        XCTAssertEqual(Set(scanner.scan(now: now, idleHideAfter: 900, terminalCwds: ["/work/p1"]).map(\.sessionId)), [id(1), id(2)])
        XCTAssertEqual(scanner.knownIds, [id(1), id(2)])   // 다시 이어 열면 색·작업시간을 이어 쓴다
    }

    /// 오래 쉬어 숨은 터미널 세션도 살아 있으면 프로세스 자리를 차지한다 → 같은 폴더에서 방금 끝낸 세션이 그 자리로 남는 것은
    /// 가려낼 수 없지만(한계), 프로세스가 없으면 둘 다 빠진다
    func testHiddenIdleTerminalSessionIsJudgedBeforeHiding() throws {
        try write(1, head(1, originator: "codex-tui") + event("task_complete"), age: 5)
        try write(2, head(2, originator: "codex-tui") + event("task_complete"), age: 2000)
        let scanner = CodexSessionScanner(root: root)
        // 2번 폴더에서만 프로세스가 돈다 → 방금 끝낸 1번은 빠지고, 2번은 살아 있지만 오래 쉬어 숨는다
        XCTAssertEqual(scanner.scan(now: now, idleHideAfter: 900, terminalCwds: ["/work/p2"]).map(\.sessionId), [])
        XCTAssertEqual(scanner.scan(now: now, idleHideAfter: 3000, terminalCwds: ["/work/p2"]).map(\.sessionId), [id(2)])
        XCTAssertEqual(scanner.scan(now: now, idleHideAfter: 900, terminalCwds: ["/work/p1"]).map(\.sessionId), [id(1)])
    }

    func testOtherPathsExcludedSessionsAreNotJudged() throws {
        try write(1, head(1, originator: "codex-tui") + event("task_complete"), age: 30)
        let scanner = CodexSessionScanner(root: root)
        XCTAssertEqual(scanner.scan(now: now, idleHideAfter: 900, excluding: [id(1)], terminalCwds: ["/work/p1"]).map(\.sessionId), [])
    }

    // MARK: - Codex 데스크톱 앱이 꺼졌을 때

    func testDesktopSessionsLeaveWhenTheAppQuits() {
        let sessions = [live(1, .idle, age: 5, terminal: false), live(2, .working, age: 1, terminal: false), live(3, .idle, age: 5)]
        XCTAssertEqual(CodexSessionScanner.liveDesktopSessions(sessions, desktopRunning: true).map(\.sessionId), [id(1), id(2), id(3)])
        XCTAssertEqual(CodexSessionScanner.liveDesktopSessions(sessions, desktopRunning: false).map(\.sessionId), [id(3)])
    }

    /// 앱이 꺼지면 데스크톱 세션은 일하던 것까지 빠지고, 터미널·VS Code 세션은 남는다. 앱 상태를 모르면(nil) 아무것도 빼지 않는다
    func testScanDropsDesktopSessionsOnlyWhenTheAppIsKnownToBeOff() throws {
        try write(1, head(1) + event("task_complete"))
        try write(2, head(2) + event("task_started"))
        try write(3, head(3, originator: "codex-tui") + event("task_complete"))
        try write(4, head(4, originator: "codex_vscode") + event("task_complete"))
        let scanner = CodexSessionScanner(root: root)
        let all: Set<String> = [id(1), id(2), id(3), id(4)]
        XCTAssertEqual(Set(scanner.scan(now: now, idleHideAfter: 900).map(\.sessionId)), all)
        XCTAssertEqual(Set(scanner.scan(now: now, idleHideAfter: 900, desktopRunning: true).map(\.sessionId)), all)
        XCTAssertEqual(Set(scanner.scan(now: now, idleHideAfter: 900, desktopRunning: false).map(\.sessionId)), [id(3), id(4)])
        XCTAssertEqual(scanner.knownIds, all)   // 앱을 다시 켜면 색·작업시간을 이어 쓴다
        XCTAssertEqual(Set(scanner.scan(now: now, idleHideAfter: 900, terminalCwds: [], desktopRunning: false).map(\.sessionId)), [id(4)])
    }

    func testMissingFolder() {
        let scanner = CodexSessionScanner(root: root.appendingPathComponent("none"))
        XCTAssertEqual(scan(scanner), [:])
        XCTAssertEqual(scanner.knownIds, [])
    }
}

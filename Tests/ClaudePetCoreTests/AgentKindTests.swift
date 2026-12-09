import XCTest
@testable import ClaudePetCore

final class AgentKindTests: XCTestCase {
    func testKnownValues() {
        XCTAssertEqual(AgentKind.parse("claude"), .claude)
        XCTAssertEqual(AgentKind.parse("codex"), .codex)
        XCTAssertEqual(AgentKind.parse("antigravity"), .antigravity)
    }

    func testMissingOrUnknownFallsBackToClaude() {
        XCTAssertEqual(AgentKind.parse(nil), .claude)
        XCTAssertEqual(AgentKind.parse(42), .claude)
        XCTAssertEqual(AgentKind.parse(["codex"]), .claude)
        XCTAssertEqual(AgentKind.parse(""), .claude)
        XCTAssertEqual(AgentKind.parse("Codex"), .claude)   // 대소문자까지 정확히 맞아야 한다
        XCTAssertEqual(AgentKind.parse("gemini"), .claude)
    }

    func testCodexTakesTheOtherShape() {
        XCTAssertEqual(AgentKind.claude.petShape(claude: .potato), .potato)
        XCTAssertEqual(AgentKind.claude.petShape(claude: .goguma), .goguma)
        XCTAssertEqual(AgentKind.codex.petShape(claude: .potato), .goguma)
        XCTAssertEqual(AgentKind.codex.petShape(claude: .goguma), .potato)
    }

    func testCodexIsOffUntilTurnedOn() {
        XCTAssertFalse(CodexChoice.resolve(nil))
        XCTAssertFalse(CodexChoice.resolve("yes"))
        XCTAssertFalse(CodexChoice.resolve(false))
        XCTAssertTrue(CodexChoice.resolve(true))
    }

    func testOnlyAntigravityHasItsOwnLook() {
        XCTAssertFalse(AgentKind.claude.hasOwnLook)
        XCTAssertFalse(AgentKind.codex.hasOwnLook)
        XCTAssertTrue(AgentKind.antigravity.hasOwnLook)
    }

    func testAntigravityIsOffUntilTurnedOn() {
        XCTAssertFalse(AntigravityChoice.resolve(nil))
        XCTAssertFalse(AntigravityChoice.resolve(1))
        XCTAssertTrue(AntigravityChoice.resolve(true))
    }
}

import XCTest
@testable import ClaudePetCore

final class SessionRulesTests: XCTestCase {
    func testKeepsAsLastClaudePet() {
        // Codex 펫 없음: 기존 동작(Claude 펫 1마리면 남김, 2마리 이상이면 지움)
        XCTAssertTrue(SessionRules.keepsAsLastClaudePet(isClaude: true, claudeCount: 1))
        XCTAssertFalse(SessionRules.keepsAsLastClaudePet(isClaude: true, claudeCount: 2))
        // Codex 펫 섞임: Codex 펫은 항상 지우고, Claude 펫 수에 끼지 않는다(호출부가 Claude 펫만 센다)
        XCTAssertFalse(SessionRules.keepsAsLastClaudePet(isClaude: false, claudeCount: 1))
        XCTAssertFalse(SessionRules.keepsAsLastClaudePet(isClaude: false, claudeCount: 3))
        // codex-desktop 만 있음: Claude 펫 0마리여도 Codex 펫은 남기지 않는다
        XCTAssertFalse(SessionRules.keepsAsLastClaudePet(isClaude: false, claudeCount: 0))
    }

    func testInheritsDefaultPet() {
        // Codex 펫 없음: Claude 세션이 default 만 있을 때 물려받는다(기존 동작)
        XCTAssertTrue(SessionRules.inheritsDefaultPet(agent: .claude, hasDefault: true, otherClaudeCount: 0))
        XCTAssertFalse(SessionRules.inheritsDefaultPet(agent: .claude, hasDefault: true, otherClaudeCount: 1))
        XCTAssertFalse(SessionRules.inheritsDefaultPet(agent: .claude, hasDefault: false, otherClaudeCount: 0))
        // Codex 세션은 물려받지 않는다
        XCTAssertFalse(SessionRules.inheritsDefaultPet(agent: .codex, hasDefault: true, otherClaudeCount: 0))
        // codex-desktop 만 있음(Claude 펫은 default 뿐): Claude 세션은 여전히 물려받는다
        XCTAssertTrue(SessionRules.inheritsDefaultPet(agent: .claude, hasDefault: true, otherClaudeCount: 0))
    }
}

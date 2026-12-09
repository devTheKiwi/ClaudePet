import Foundation

/// 세션 동기화의 펫 판정. 앱의 펫 창을 몰라도 되게 Bool·개수로 받는다.
public enum SessionRules {
    /// 사라진 세션을 지우지 않고 "마지막 Claude 펫"로 남길지.
    /// Claude 펫이고 Claude 펫이 이 하나뿐일 때만 남긴다. Codex 펫은 쉬는 펫이 남지 않게 항상 지운다.
    public static func keepsAsLastClaudePet(isClaude: Bool, claudeCount: Int) -> Bool {
        isClaude && claudeCount <= 1
    }

    /// 새 세션이 세션 없이 살아 있는 기본 펫("default")을 물려받을지.
    /// Claude 세션만 탄다(Codex 는 항상 새 펫을 만든다). 기본 펫 외의 Claude 펫이 없을 때만.
    public static func inheritsDefaultPet(agent: AgentKind, hasDefault: Bool, otherClaudeCount: Int) -> Bool {
        agent == .claude && hasDefault && otherClaudeCount == 0
    }
}

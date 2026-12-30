import Foundation

/// 세션을 띄운 에이전트 종류. 상태 파일(`/tmp/claudepet-<세션>.json`)의 `agent` 값으로 구분한다.
/// 값이 없거나 모르는 값이면 Claude 로 본다 → 지금까지의 훅이 쓴 파일은 그대로 Claude 세션이다.
public enum AgentKind: String {
    case claude
    case codex

    public static func parse(_ raw: Any?) -> AgentKind {
        guard let text = raw as? String, let kind = AgentKind(rawValue: text) else { return .claude }
        return kind
    }

    /// 이 에이전트의 펫 모양. Claude 는 "펫 모양" 설정을 따르고, Codex 는 그 반대라 둘이 늘 구별된다.
    public func petShape(claude: PetShape) -> PetShape {
        switch self {
        case .claude: return claude
        case .codex: return claude == .potato ? .goguma : .potato
        }
    }
}

/// "에이전트" 메뉴의 Codex 켜기 설정. 기본은 꺼짐: 켜기 전에는 Codex 기록을 읽지 않는다.
public enum CodexChoice {
    public static let defaultsKey = "claudepet_codex_enabled"

    public static func resolve(_ raw: Any?) -> Bool {
        (raw as? Bool) ?? false
    }
}

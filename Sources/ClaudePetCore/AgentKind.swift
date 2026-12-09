import Foundation

/// 세션을 띄운 에이전트 종류. 상태 파일(`/tmp/claudepet-<세션>.json`)의 `agent` 값으로 구분한다.
/// 값이 없거나 모르는 값이면 Claude 로 본다 → 지금까지의 훅이 쓴 파일은 그대로 Claude 세션이다.
public enum AgentKind: String {
    case claude
    case codex
    case antigravity   // Antigravity 앱·IDE. 연동 훅이 상태 파일에 "antigravity" 를 남긴다

    public static func parse(_ raw: Any?) -> AgentKind {
        guard let text = raw as? String, let kind = AgentKind(rawValue: text) else { return .claude }
        return kind
    }

    /// 이 에이전트의 펫 모양. Claude 는 "펫 모양" 설정을 따르고, Codex 는 그 반대라 둘이 늘 구별된다.
    /// Antigravity 는 모양 대신 자기 그림(알감자)을 쓰므로(`hasOwnLook`) Claude 모양을 그대로 돌려준다.
    public func petShape(claude: PetShape) -> PetShape {
        switch self {
        case .claude, .antigravity: return claude
        case .codex: return claude == .potato ? .goguma : .potato
        }
    }

    /// "펫 모양" 설정과 관계없이 자기 그림을 쓰는가 (Antigravity = 알감자)
    public var hasOwnLook: Bool { self == .antigravity }
}

/// "에이전트" 메뉴의 Codex 켜기 설정. 기본은 꺼짐: 켜기 전에는 Codex 기록을 읽지 않는다.
public enum CodexChoice {
    public static let defaultsKey = "claudepet_codex_enabled"

    public static func resolve(_ raw: Any?) -> Bool {
        (raw as? Bool) ?? false
    }
}

/// "에이전트" 메뉴의 Antigravity 켜기 설정. 기본은 꺼짐: 켤 때 연동 훅 설치를 묻는다.
public enum AntigravityChoice {
    public static let defaultsKey = "claudepet_antigravity_enabled"

    public static func resolve(_ raw: Any?) -> Bool {
        (raw as? Bool) ?? false
    }
}

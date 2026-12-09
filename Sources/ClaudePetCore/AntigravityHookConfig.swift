import Foundation

/// `~/.gemini/config/hooks.json`(Antigravity 앱·IDE·CLI 가 함께 읽는 전역 훅 파일)에 우리 훅을 더하는 순수 병합.
///
/// 파일의 맨 위는 `{ "<훅 이름>": { "<사건>": [ {type, command, timeout} ] } }` 모양이다(공식 문서 antigravity.google/docs/hooks).
/// 우리 훅은 이름 하나(`entryName`) 아래에 모은다. 기존 항목의 내용·순서는 건드리지 않으려고 파일을 다시 쓰지 않고
/// 맨 끝 `}` 앞에 우리 항목만 글자로 끼워 넣는다(다시 쓰면 키 순서가 바뀌어 다른 훅의 실행 순서가 달라질 수 있다 — 순서 규칙은 문서에 없어 미확인).
/// 같은 이름이 이미 있으면(사용자가 고쳤거나 `"enabled": false` 로 꺼 둔 것 포함) 손대지 않는다.
public enum AntigravityHookConfig {
    public enum Result: Equatable {
        case unchanged          // 이미 우리 항목이 있다
        case updated(Data)      // 이 내용으로 바꿔 쓴다
        case unparseable        // 해석할 수 없거나 안전하지 않다 → 손대지 않는다
    }

    /// 우리 항목의 이름(맨 위 키).
    public static let entryName = "claudepet-antigravity"

    /// 우리가 등록하는 사건. matcher 가 없는 사건은 처리기를 사건 배열에 바로 두고,
    /// 도구 사건(PostToolUse)은 문서 모양대로 `{matcher, hooks: [...]}` 묶음으로 둔다.
    /// PreToolUse 는 쓰지 않는다: 그 사건은 표준출력에 결정(decision)이 반드시 있어야 해서 끼어들 위험이 있다.
    public static let events = ["SessionStart", "PreInvocation", "PostToolUse", "Stop"]
    /// 도구 사건의 matcher. 문서상 도구 이름 정규식이라 모든 도구에 맞는 `.*` 를 쓴다.
    public static let toolMatcher = ".*"
    static let toolEvents: Set<String> = ["PostToolUse"]

    public static let timeout = 10

    /// 사건마다 등록할 명령: `<스크립트 경로> <사건>`. Antigravity 는 표준입력에 사건 이름을 주지 않아 인자로 넘긴다.
    public static func command(scriptPath: String, event: String) -> String { "\(scriptPath) \(event)" }

    /// 우리 항목. 사건 → 처리기 하나.
    public static func entry(scriptPath: String) -> [String: Any] {
        var out: [String: Any] = [:]
        for event in events {
            let handler: [String: Any] = ["type": "command", "command": command(scriptPath: scriptPath, event: event), "timeout": timeout]
            out[event] = toolEvents.contains(event) ? [["matcher": toolMatcher, "hooks": [handler]]] : [handler]
        }
        return out
    }

    /// 스크립트 경로가 영문·숫자와 `/ . _ -` 로만 된 절대 경로일 때만 등록한다(허용 목록). 명령을 셸로 해석하는지 문서에 없어
    /// 미확인이라, 셸로 해석되든 공백으로만 쪼개든 같은 뜻이 되는 경로만 쓴다.
    public static func isSafeScriptPath(_ path: String) -> Bool {
        path.hasPrefix("/") && path.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "/._-".contains($0)) }
    }

    /// hooks.json 에 우리 이름의 항목이 이미 있는가.
    public static func hasEntry(_ existing: Data?) -> Bool {
        guard let existing, let root = try? JSONSerialization.jsonObject(with: existing, options: []) as? [String: Any] else { return false }
        return root[entryName] != nil
    }

    public static func merge(existing: Data?, scriptPath: String) -> Result {
        guard isSafeScriptPath(scriptPath) else { return .unparseable }
        let ours = entry(scriptPath: scriptPath)

        guard let existing, !isBlank(existing) else {
            return serialize([entryName: ours]).map { .updated($0) } ?? .unparseable
        }
        guard let parsed = try? JSONSerialization.jsonObject(with: existing, options: []),
              let root = parsed as? [String: Any],
              let text = String(data: existing, encoding: .utf8) else { return .unparseable }
        if root[entryName] != nil { return .unchanged }

        // 맨 끝 `}` 앞에 끼운다. 그 뒤에는 공백만 있어야 한다(맨 위 객체의 닫는 괄호).
        guard let close = text.lastIndex(of: "}"),
              text[text.index(after: close)...].allSatisfy({ $0.isWhitespace }),
              let block = serialize([entryName: ours]).flatMap({ String(data: $0, encoding: .utf8) }) else { return .unparseable }
        // `{\n  "이름" : {...}\n}` 에서 바깥 괄호를 벗긴 속(들여쓰기 포함)
        let inner = block.trimmingCharacters(in: .whitespacesAndNewlines).dropFirst().dropLast()
            .trimmingCharacters(in: .newlines)
        var head = String(text[..<close])
        while let last = head.last, last.isWhitespace { head.removeLast() }
        let joined = head + (root.isEmpty ? "" : ",") + "\n" + inner + "\n}\n"
        let data = Data(joined.utf8)

        // 끼운 결과가 "기존 항목 그대로 + 우리 항목"인지 다시 읽어 확인한다. 아니면 손대지 않는다.
        var expected = root
        expected[entryName] = ours
        guard let check = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
              NSDictionary(dictionary: check).isEqual(to: expected) else { return .unparseable }
        return .updated(data)
    }

    private static func serialize(_ object: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    private static func isBlank(_ data: Data) -> Bool {
        data.allSatisfy { $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }
    }
}

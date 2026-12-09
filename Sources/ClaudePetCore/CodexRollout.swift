import Foundation

/// Codex 세션 기록(`~/.codex/sessions/YYYY/MM/DD/rollout-<시각>-<세션>.jsonl`)에서 세션과 상태를 읽는다.
///
/// 훅을 쓰지 않는다: Codex 는 새로 더한 훅을 사용자가 검토하기 전에는 실행하지 않고("hooks need review before they can run"),
/// 세션 끝(SessionEnd) 사건도 없어 훅만으로는 세션이 끝났는지 알 수 없다.
/// 기록 파일은 Codex 가 늘 쓰므로 이것만으로 세션을 알아낸다. 대화 내용은 읽지 않고 줄 종류만 본다.
public enum CodexRollout {
    public struct Meta: Equatable {
        public let sessionId: String
        public let cwd: String
        /// 펫으로 띄울 세션인가. 하위 에이전트·guardian 검토 세션은 펫으로 띄우지 않는다
        /// (기록 폴더에는 사용자 세션 말고도 guardian 검토 세션, 하위 에이전트 세션, 에이전트가 만든 세션
        /// `agent_created_thread` 가 섞여 있고, 검토·하위 에이전트 세션이 훨씬 많아 넣으면 펫이 폭증한다).
        /// 에이전트가 만든 세션은 Codex 앱 사이드바에 보통 세션처럼 보이고 실제로 일을 하므로 띄운다. 처음 보는 종류는 뺀다.
        public let isUserThread: Bool
        /// 세션을 연 곳. 더블클릭했을 때 어느 앱을 띄울지, 세션이 끝났는지를 어떻게 알아낼지가 여기서 갈린다
        public let origin: Origin

        /// Codex 데스크톱 앱에서 연 세션인가. VS Code 확장(`codex_vscode`)·터미널 세션은 더블클릭해도 데스크톱 앱을 띄우지 않는다
        public var isDesktop: Bool { origin == .desktop }

        public init(sessionId: String, cwd: String, isUserThread: Bool, origin: Origin) {
            self.sessionId = sessionId
            self.cwd = cwd
            self.isUserThread = isUserThread
            self.origin = origin
        }
    }

    public enum Origin: Equatable {
        case desktop    // originator "Codex Desktop"
        case terminal   // originator "codex-tui" (터미널에서 `codex` 로 연 세션)
        case other      // VS Code 확장 등

        public static func parse(originator: String?) -> Origin {
            switch originator {
            case "Codex Desktop": return .desktop
            case "codex-tui": return .terminal
            default: return .other
            }
        }
    }

    public enum Activity: Equatable {
        case working
        case idle
    }

    /// 마지막 작업 줄이 `task_started` 인데 이만큼 기록이 멈춰 있으면 끝난 것으로 본다 (앱이 죽어 `task_complete` 가 안 남은 경우)
    public static let stuckAfterSeconds = 1800
    /// 작업 줄을 한 번도 못 봤을 때(앱을 켰을 때 이미 아주 긴 턴 중) 이 안에 기록이 늘었으면 작업 중으로 본다
    public static let recentWriteSeconds = 120

    /// 파일 이름 끝의 세션 번호. Codex 훅이 주는 `session_id` 와 같은 값이다.
    /// (관찰한 바로는 Codex 데스크톱 세션에서 다른 Codex 훅이 받은 세션 번호가 그 세션의 기록 파일 이름과 같았다.)
    public static func sessionId(fileName: String) -> String? {
        guard fileName.hasPrefix("rollout-"), fileName.hasSuffix(".jsonl") else { return nil }
        let stem = fileName.dropLast(".jsonl".count)
        guard stem.count >= 36 else { return nil }
        let id = String(stem.suffix(36))
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [8, 4, 4, 4, 12],
              id.allSatisfy({ $0 == "-" || $0.isHexDigit }) else { return nil }
        return id
    }

    /// 펫으로 띄우는 `thread_source`. 하위 에이전트 출처(`"source":{"subagent"...}`)면 이 값과 관계없이 뺀다.
    static let shownThreadSources: Set<String> = ["user", "agent_created_thread"]

    /// 첫 줄(session_meta) 앞부분에서 세션 정보를 읽는다. 첫 줄은 수십 KB 라 통째로 읽지 않고 앞부분 글자만 본다.
    public static func meta(fileName: String, head: String) -> Meta? {
        guard let id = sessionId(fileName: fileName), head.contains("\"type\":\"session_meta\"") else { return nil }
        let subagent = head.contains("\"source\":{\"subagent\"")
        let threadSource = stringValue(key: "thread_source", in: head)
        let isUser = !subagent && (threadSource.map(shownThreadSources.contains) ?? true)
        return Meta(sessionId: id, cwd: stringValue(key: "cwd", in: head) ?? "", isUserThread: isUser,
                    origin: Origin.parse(originator: stringValue(key: "originator", in: head)))
    }

    /// 끝부분에서 마지막 작업 줄을 찾는다. 줄 종류만 보며, 글 내용 속 따옴표는 `\"` 로 적히므로 본문과 헷갈리지 않는다.
    public static func lastTaskEvent(tail: String) -> Activity? {
        var last: Activity?
        for line in tail.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let range = line.range(of: "\"type\":\"event_msg\",\"payload\":{\"type\":\"") else { continue }
            let rest = line[range.upperBound...]
            if rest.hasPrefix("task_started\"") {
                last = .working
            } else if rest.hasPrefix("task_complete\"") || rest.hasPrefix("turn_aborted\"") {
                last = .idle
            }
        }
        return last
    }

    public static func activity(lastEvent: Activity?, secondsSinceWrite: Int) -> Activity {
        switch lastEvent {
        case .working: return secondsSinceWrite > stuckAfterSeconds ? .idle : .working
        case .idle: return .idle
        case nil: return secondsSinceWrite <= recentWriteSeconds ? .working : .idle
        }
    }

    /// `"key":"값"` 의 값. JSON 글자 표기(`\"`, `·` 등)를 풀어 돌려준다.
    private static func stringValue(key: String, in text: String) -> String? {
        guard let start = text.range(of: "\"\(key)\":\"") else { return nil }
        var end = start.upperBound
        var escaped = false
        while end < text.endIndex {
            let ch = text[end]
            if escaped { escaped = false } else if ch == "\\" { escaped = true } else if ch == "\"" { break }
            end = text.index(after: end)
        }
        guard end < text.endIndex else { return nil }
        let literal = "\"" + text[start.upperBound..<end] + "\""
        guard let data = literal.data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String else { return nil }
        return value
    }
}

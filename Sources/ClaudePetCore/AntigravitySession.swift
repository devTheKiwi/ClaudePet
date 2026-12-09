import Foundation

/// Antigravity 연동에서 앱 타깃 밖으로 뺀 순수 판정.
public enum AntigravitySession {
    /// 작업 중 상태가 이 시간(초) 넘게 새로 찍히지 않으면 쉬는 중으로 본다.
    /// 일하는 동안에는 모델 호출(PreInvocation)마다 시각이 새로 찍히는데, Antigravity 에는 세션 끝 사건이 없어
    /// 앱이 죽거나 Stop 없이 끊기면 마지막 '작업 중'이 남는다. Codex 의 `CodexRollout.stuckAfterSeconds` 와 같은 값이다.
    public static let stuckAfterSeconds = 1800

    /// 상태 파일의 '작업 중'을 그대로 믿을지: 마지막 기록에서 stuckAfterSeconds 가 지났으면 false(쉬는 중으로 본다).
    public static func stillWorking(recordedAt ts: Int, now: Int) -> Bool {
        now - ts <= stuckAfterSeconds
    }

    /// 상태 파일을 남긴 Antigravity 프로세스(언어 서버)가 끝났는가. 앱 상태로 판단할 수 없을 때 `appGone` 이 보조로 쓴다(세션 끝 사건이 없다).
    /// 훅이 남긴 pid 는 Antigravity 의 언어 서버이며 앱을 끄면 함께 끝난다.
    /// pid 가 0 이거나 살아 있는지 모르면(권한 등) 끝난 것으로 보지 않는다.
    public static func ended(pid: Int, processExists: (Int32) -> Bool?) -> Bool {
        guard pid > 0, pid <= Int(Int32.max), let exists = processExists(Int32(pid)) else { return false }
        return !exists
    }

    /// Antigravity 데스크톱 앱. 떠 있는 동안 Antigravity 메인 펫이 나온다.
    public static let appBundleId = "com.google.antigravity"

    /// 앱 번들 id 가 Antigravity 앱(앱·IDE) 가운데 하나인가. 그 밖의 값(환경 변수로 들어온 다른 앱 등)은 앱 판정에 쓰지 않는다.
    public static let appBundleIds: Set<String> = [appBundleId, "com.google.antigravity-ide"]

    /// 상태 파일을 남긴 Antigravity 앱이 지금 어떤가.
    public enum AppPresence: Equatable {
        case notRunning
        case running(launchedAt: Date?)
    }

    /// 이 세션을 띄운 Antigravity 앱이 꺼졌는가. 꺼졌으면 Claude 의 세션 종료처럼 세션 펫이 인사하고 퇴장한다.
    /// - 기록된 앱(app)이 Antigravity 앱·IDE 이면 앱 상태가 먼저다: 꺼져 있거나 기록보다 나중에 다시 켜졌으면(지난 실행의 기록) 끝났고,
    ///   같은 실행으로 떠 있으면 끝나지 않았다. 다시 켠 앱에서 같은 대화를 이어 쓰면 훅이 새로 기록하므로 펫이 다시 나온다.
    /// - 앱 상태로 판단할 수 없을 때(앱 값이 없거나 모르는 값, 켜진 시각을 모름)만 훅이 남긴 `agent_pid` 를 본다.
    ///   이 pid 는 앱 본체가 아니라 앱 번들 안의 언어 서버다. 앱이 떠 있는데 서버만 다시 뜬 경우에 펫을 빼지 않으려고 보조로만 쓴다.
    /// - 어느 쪽도 판단할 수 없으면 끝난 것으로 보지 않는다(펫을 잘못 빼지 않는다).
    public static func appGone(agentPid: Int, app: String, recordedAt ts: Int,
                               processExists: (Int32) -> Bool?, presence: (String) -> AppPresence) -> Bool {
        if appBundleIds.contains(app) {
            switch presence(app) {
            case .notRunning:
                return true
            case .running(let launchedAt?):
                // 시계 차이·기록 지연을 감안해 2초 여유를 둔다
                return launchedAt.timeIntervalSince1970 > Double(ts) + 2
            case .running(nil):
                break   // 켜진 시각을 모르면 pid 로 본다
            }
        }
        return ended(pid: agentPid, processExists: processExists)
    }
}

import Foundation
import Cocoa
import ClaudePetCore

enum ClaudeStatus: Equatable {
    case notRunning
    case idle
    case working
    case waitingForPermission
}

struct SessionInfo: Equatable {
    let sessionId: String
    let status: ClaudeStatus
    let cwd: String
    let tool: String
    let timestamp: Int
    // 세션이 열린 창 찾기용 (훅 v2부터, SessionJump)
    var pid: Int32 = 0           // claude 프로세스
    var app: String = ""         // 세션을 띄운 앱 (__CFBundleIdentifier)
    var term: String = ""        // TERM_PROGRAM
    var orcaTerminal: String = "" // ORCA_TERMINAL_HANDLE
    var agent: AgentKind = .claude // 세션을 띄운 에이전트 (Codex 세션은 기록 파일에서 찾은 것. 없으면 Claude)

    static func == (lhs: SessionInfo, rhs: SessionInfo) -> Bool {
        return lhs.sessionId == rhs.sessionId && lhs.status == rhs.status
    }
}

class ClaudeMonitor {
    private let staleTimeout: Int = 7200 // 2시간 이상 업데이트 없으면 정리

    /// 쉬는 세션을 몇 분 뒤 화면에서 뺄지 (설정 → 쉬는 펫 숨기기). 상태 파일은 두므로 다시 일하면 감자가 돌아온다.
    /// 데스크톱 앱은 사이드바에 열린 세션마다 claude 프로세스를 살려 둬서 쉬는 감자가 수십 마리 쌓이기도 한다(2026-11-19 실측 22마리).
    /// 기본 120분은 위 2시간 정리와 같아서, 따로 고르지 않으면 예전과 똑같다.
    static let idleHideOptions = [15, 30, 60, 120]
    static let defaultIdleHideMinutes = 120
    static var idleHideMinutes: Int {
        get {
            let minutes = UserDefaults.standard.integer(forKey: "claudepet_idle_hide_minutes")
            return minutes > 0 ? minutes : defaultIdleHideMinutes
        }
        set { UserDefaults.standard.set(newValue, forKey: "claudepet_idle_hide_minutes") }
    }

    /// 앱이 켜진 뒤 한 번이라도 일한 세션. 대화를 압축하면 같은 세션으로 SessionStart가 다시 오는데
    /// (2026-11-20 세션 기록으로 확인), 이걸 '시작만 한 세션'으로 보고 숨기면 일하던 감자가 나갔다가 다시 나온다.
    /// 상태 파일이 없어진 세션은 잊는다.
    private var workedSessions = Set<String>()

    /// 상태 파일이 남아 있는 세션 (숨긴 세션 포함). 숨었다 다시 나오는 감자의 색·작업시간을 언제까지 기억할지 정할 때 쓴다
    private(set) var sessionsOnDisk = Set<String>()

    /// Codex 세션은 Codex 가 남기는 기록 파일(~/.codex/sessions)에서 찾는다. 훅을 설치하지 않는다
    private let codexScanner = CodexSessionScanner()
    /// "에이전트" 메뉴에서 Codex 를 켰는가. false 면 기록 파일을 읽지 않는다. 앱이 동기화마다 정한다
    var codexEnabled = false
    /// "에이전트" 메뉴에서 Antigravity 를 켰는가. false 면 연동 훅이 남긴 상태 파일을 쓰지 않는다
    var antigravityEnabled = false

    func isDesktopRunning() -> Bool {
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.anthropic.claudefordesktop"
        }
    }

    /// Codex 데스크톱 앱이 떠 있는가. Codex 메인 펫을 띄우는 판정(AppDelegate.syncCodexDesktop)과 같은 기준이다
    func isCodexDesktopRunning() -> Bool {
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == SessionJump.codexBundleId
        }
    }

    /// Antigravity 데스크톱 앱이 떠 있는가. Antigravity 메인 펫을 띄우는 판정과 같은 기준이다
    func isAntigravityRunning() -> Bool {
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == AntigravitySession.appBundleId
        }
    }

    /// 앱(번들 id)이 지금 떠 있는가와 켜진 시각. 같은 번들이 여러 개면 가장 최근에 켜진 것.
    static func appPresence(_ bundleId: String) -> AntigravitySession.AppPresence {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == bundleId && !$0.isTerminated }
        guard !apps.isEmpty else { return .notRunning }
        return .running(launchedAt: apps.compactMap { $0.launchDate }.max())
    }

    /// 프로세스가 있는가: kill(pid, 0) 이 성공하면 있음, ESRCH 면 없음, 그 밖(권한 등)은 모름.
    static func processExists(_ pid: Int32) -> Bool? {
        if kill(pid, 0) == 0 { return true }
        return errno == ESRCH ? false : nil
    }

    func checkSessions() -> [SessionInfo] {
        var sessions: [SessionInfo] = []
        let fileManager = FileManager.default

        guard let files = try? fileManager.contentsOfDirectory(atPath: "/tmp") else {
            return sessions
        }

        let now = Int(Date().timeIntervalSince1970)
        let idleHideAfter = ClaudeMonitor.idleHideMinutes * 60
        var onDisk = Set<String>()   // 상태 파일이 남아 있는 세션 (훅이 쓰는 중이라 못 읽은 파일도 포함)
        // 앱(번들)이 떠 있는지는 이번 확인에서 번들마다 한 번만 묻는다(파일이 많아도 실행 중 앱 목록을 되풀이해 읽지 않게)
        var presenceCache: [String: AntigravitySession.AppPresence] = [:]
        let presence: (String) -> AntigravitySession.AppPresence = { bundle in
            if let cached = presenceCache[bundle] { return cached }
            let value = Self.appPresence(bundle)
            presenceCache[bundle] = value
            return value
        }

        for file in files {
            guard file.hasPrefix("claudepet-") && file.hasSuffix(".json") else { continue }
            let fileId = String(file.dropFirst("claudepet-".count).dropLast(".json".count))
            onDisk.insert(fileId)

            let path = "/tmp/\(file)"
            guard let data = fileManager.contents(atPath: path),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let event = json["status"] as? String,
                  let sessionId = json["session_id"] as? String,
                  let ts = json["ts"] as? Int else { continue }

            // 오래된 상태 파일 정리
            if now - ts > staleTimeout {
                try? fileManager.removeItem(atPath: path)
                onDisk.remove(fileId)
                continue
            }

            let agent = AgentKind.parse(json["agent"])
            if agent == .antigravity {
                // Antigravity 를 끈 동안에는 연동 훅의 기록을 쓰지 않는다
                guard antigravityEnabled else {
                    onDisk.remove(fileId)
                    continue
                }
                // 세션을 띄운 앱이 꺼졌으면 그 세션은 끝난 것으로 보고 목록에서 뺀다 → 세션 퇴장 흐름(작별 말풍선 → 땅속)을 탄다.
                // 파일은 지우지 않는다(2시간 정리 규칙). 다시 켠 앱이 같은 대화를 이어 쓰면 다시 나온다.
                if AntigravitySession.appGone(agentPid: json["agent_pid"] as? Int ?? 0, app: json["app"] as? String ?? "", recordedAt: ts,
                                              processExists: Self.processExists, presence: presence) {
                    continue
                }
            }

            let cwd = json["cwd"] as? String ?? ""
            let tool = json["tool"] as? String ?? "none"

            var status: ClaudeStatus
            switch event {
            case "UserPromptSubmit", "PreToolUse":
                status = .working
            case "PostToolUse", "SubagentStop":
                // 도구 하나 끝났지만 아직 작업 중일 수 있음
                status = .working
            case "Stop":
                // Claude가 응답 완료 → 진짜 작업 끝
                status = .idle
            case "PermissionRequest":
                status = .waitingForPermission
            case "SessionStart":
                status = .idle
            default:
                status = .idle
            }

            // Antigravity 는 세션 끝 사건이 없다. 오래(30분) 새로 찍히지 않은 '작업 중'은 쉬는 중으로 돌린다.
            if agent == .antigravity, status == .working, !AntigravitySession.stillWorking(recordedAt: ts, now: now) {
                status = .idle
            }

            // 시작만 하고 요청을 받은 적 없는 세션(자동·백그라운드 세션 포함)은 감자를 띄우지 않는다.
            // 일한 적 있는 세션에 SessionStart가 오면 대화 압축이라 그대로 둔다.
            if event != "SessionStart" { workedSessions.insert(sessionId) }
            if event == "SessionStart" && !workedSessions.contains(sessionId) { continue }
            if status == .idle && now - ts > idleHideAfter { continue }
            sessions.append(SessionInfo(
                sessionId: sessionId,
                status: status,
                cwd: cwd,
                tool: tool,
                timestamp: ts,
                pid: Int32(truncatingIfNeeded: json["pid"] as? Int ?? 0),
                app: json["app"] as? String ?? "",
                term: json["term"] as? String ?? "",
                orcaTerminal: json["orca_terminal"] as? String ?? "",
                agent: agent
            ))
        }

        workedSessions.formIntersection(onDisk)
        sessionsOnDisk = onDisk

        // Codex 를 켰을 때만 Codex 세션을 기록 파일에서 찾는다. 같은 번호의 Claude 상태 파일이 있으면(있을 수 없지만) 그쪽을 둔다
        guard codexEnabled else { return sessions }
        for live in codexScanner.scan(now: Date(), idleHideAfter: idleHideAfter, excluding: onDisk,
                                      terminalCwds: CodexProcesses.terminalCwds(),
                                      desktopRunning: isCodexDesktopRunning()) {
            sessions.append(SessionInfo(
                sessionId: live.sessionId,
                status: live.activity == .working ? .working : .idle,
                cwd: live.cwd,
                tool: "none",
                timestamp: Int(live.modified.timeIntervalSince1970),
                app: live.isDesktop ? SessionJump.codexBundleId : "",
                agent: .codex
            ))
        }
        sessionsOnDisk.formUnion(codexScanner.knownIds)
        return sessions
    }
}

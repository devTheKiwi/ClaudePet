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

    /// 세션별 직전 상태. SubagentStop 은 상태를 바꾸지 않고 이 값을 잇는다.
    private var lastStatus: [String: ClaudeStatus] = [:]

    /// Codex 세션은 Codex 가 남기는 기록 파일(~/.codex/sessions)에서 찾는다. 훅을 설치하지 않는다
    private let codexScanner = CodexSessionScanner()   // codexQueue 안에서만 쓴다
    private let codexQueue = DispatchQueue(label: "claudepet.codex", qos: .utility)
    private var codexScanning = false
    private var codexFound: (sessions: [CodexLiveSession], known: Set<String>) = ([], [])
    /// "에이전트" 메뉴에서 Codex 를 켰는가. false 면 기록 파일을 읽지 않는다. 앱이 동기화마다 정한다
    var codexEnabled = false {
        didSet { if !codexEnabled { codexFound = ([], []) } }
    }
    /// 뒤에서 읽어 보니 Codex 세션이 늘거나 줄거나 상태가 바뀌었을 때 부른다 (다음 확인을 기다리지 않게)
    var onCodexChange: (() -> Void)?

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

    func checkSessions() -> [SessionInfo] {
        var sessions: [SessionInfo] = []
        let fileManager = FileManager.default

        guard let files = try? fileManager.contentsOfDirectory(atPath: "/tmp") else {
            return sessions
        }

        let now = Int(Date().timeIntervalSince1970)
        let idleHideAfter = ClaudeMonitor.idleHideMinutes * 60
        var onDisk = Set<String>()   // 상태 파일이 남아 있는 세션 (훅이 쓰는 중이라 못 읽은 파일도 포함)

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

            let cwd = json["cwd"] as? String ?? ""
            let tool = json["tool"] as? String ?? "none"

            // 다른 도구가 설치한 훅이 Codex 세션을 상태 파일로 남겼어도, Codex 를 끈 동안에는 띄우지 않는다
            let agent = AgentKind.parse(json["agent"])
            if agent == .codex && !codexEnabled { continue }

            let status: ClaudeStatus
            switch event {
            case "UserPromptSubmit", "PreToolUse":
                status = .working
            case "PostToolUse":
                // 도구 하나 끝났지만 아직 작업 중일 수 있음
                status = .working
            case "SubagentStop":
                // 하위 작업 하나가 끝났을 뿐이라 상태를 바꾸지 않는다. 답을 마친 Stop 뒤 몇 초 있다가
                // SubagentStop 이 오면, 끝난 세션이 '작업 중'으로 되돌아가 계속 일하는 것처럼 보였다.
                // 직전 상태를 모르면(앱을 막 켠 때) 쉬는 중으로 본다.
                status = lastStatus[sessionId] ?? .idle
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

            lastStatus[sessionId] = status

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
        lastStatus = lastStatus.filter { onDisk.contains($0.key) }   // 상태 파일이 사라진 세션은 잊는다
        sessionsOnDisk = onDisk

        // Codex 를 켰을 때만 Codex 세션을 기록 파일에서 찾는다. 같은 번호의 상태 파일이 있으면(다른 도구의 훅) 그쪽을 둔다
        guard codexEnabled else { return sessions }
        scanCodex(idleHideAfter: idleHideAfter, excluding: onDisk)
        for live in codexFound.sessions where !onDisk.contains(live.sessionId) {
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
        sessionsOnDisk.formUnion(codexFound.known)
        return sessions
    }

    /// Codex 기록을 뒤에서 다시 읽는다. 큰 기록은 처음 읽는 데 0.4초쯤 걸려서, 여기서 기다리면 그동안 펫이 멈춘다.
    /// 앞서 시작한 것이 아직이면 이번에는 넘어간다.
    private func scanCodex(idleHideAfter: Int, excluding shown: Set<String>) {
        guard !codexScanning else { return }
        codexScanning = true
        let desktopRunning = isCodexDesktopRunning()
        codexQueue.async { [weak self, codexScanner] in
            let found = autoreleasepool {
                codexScanner.scan(now: Date(), idleHideAfter: idleHideAfter, excluding: shown,
                                  terminalCwds: CodexProcesses.terminalCwds(), desktopRunning: desktopRunning)
            }
            let known = codexScanner.knownIds
            DispatchQueue.main.async {
                guard let self else { return }
                self.codexScanning = false
                guard self.codexEnabled else { return }
                let before = self.codexFound.sessions
                self.codexFound = (found, known)
                // 기록 시각은 일하는 내내 바뀌므로 견주지 않는다 (견주면 쉬지 않고 다시 읽게 된다)
                if found.map(\.sessionId) != before.map(\.sessionId) || found.map(\.activity) != before.map(\.activity) {
                    self.onCodexChange?()
                }
            }
        }
    }
}

import Cocoa
import ClaudePetCore

class HookSetup {
    private static let hookFileName = "claudepet-hook.sh"
    private static let hookDir = NSHomeDirectory() + "/.claude/hooks"
    private static let hookPath = NSHomeDirectory() + "/.claude/hooks/claudepet-hook.sh"
    private static let settingsPath = NSHomeDirectory() + "/.claude/settings.json"
    private static let claudeDir = NSHomeDirectory() + "/.claude"

    /// 첫 실행 시 Hook 설정 여부를 확인하고 팝업 표시
    static func checkAndPrompt() {
        // Claude Code가 설치되어 있지 않으면 스킵
        if !FileManager.default.fileExists(atPath: claudeDir) { return }

        // Hook 파일이 없으면 → 팝업으로 설치 안내
        if !FileManager.default.fileExists(atPath: hookPath) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                showSetupAlert()
            }
            return
        }

        // 옛 버전 훅이면 새로 쓴다. 돌고 있는 세션도 다음 이벤트부터 새 훅을 쓴다.
        upgradeHookIfNeeded()

        // Hook 파일은 있지만 settings.json에 등록 안 됐으면 → 자동 복구
        if !isHookRegistered() {
            let success = updateSettings()
            if success {
                needsClaudeRestart = true
            }
        }
    }

    /// Claude Code 재시작이 필요한지 여부
    static var needsClaudeRestart = false

    /// settings.json에 claudepet hook이 등록되어 있는지 확인
    private static func isHookRegistered() -> Bool {
        guard FileManager.default.fileExists(atPath: settingsPath),
              let data = FileManager.default.contents(atPath: settingsPath),
              let content = String(data: data, encoding: .utf8) else {
            return false
        }
        return content.contains("claudepet-hook.sh")
    }

    private static func showSetupAlert() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L10n.isKorean ? "Claude Code 연동" : "Claude Code Integration"
        alert.informativeText = L10n.isKorean
            ? "Claude Code와 연동하면 작업 상태를 실시간으로 알려줘요!\n\n- 작업 시작/완료 알림\n- 권한 요청 알림\n- 세션별 상태 표시\n\n연동하시겠습니까?"
            : "Connect with Claude Code to get real-time status!\n\n- Work start/done alerts\n- Permission request alerts\n- Session status display\n\nWould you like to connect?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: L10n.isKorean ? "연동하기" : "Connect")
        alert.addButton(withTitle: L10n.isKorean ? "나중에" : "Later")

        let response = alert.runModal()
        NSApp.setActivationPolicy(.accessory)
        if response == .alertFirstButtonReturn {
            let success = installHooks()
            if success {
                showResultAlert(success: true)
            } else {
                showResultAlert(success: false)
            }
        }
    }

    private static func showResultAlert(success: Bool) {
        let alert = NSAlert()
        if success {
            alert.messageText = L10n.isKorean ? "연동 완료!" : "Connected!"
            alert.informativeText = L10n.isKorean
                ? "Claude Code와 연동되었습니다.\nClaude Code를 새로 시작하면 적용됩니다."
                : "Connected with Claude Code.\nRestart Claude Code to apply."
            alert.alertStyle = .informational
        } else {
            alert.messageText = L10n.isKorean ? "연동 실패" : "Connection Failed"
            alert.informativeText = L10n.isKorean
                ? "Hook 설정 중 문제가 발생했습니다.\n수동으로 install.sh를 실행해주세요."
                : "Something went wrong.\nPlease run install.sh manually."
            alert.alertStyle = .warning
        }
        alert.addButton(withTitle: L10n.isKorean ? "확인" : "OK")
        alert.runModal()
    }

    // MARK: - Hook Installation

    static func installHooks() -> Bool {
        let fm = FileManager.default

        // 1. Hook 디렉토리 생성
        do {
            try fm.createDirectory(atPath: hookDir, withIntermediateDirectories: true)
        } catch {
            return false
        }

        // 2. Hook 스크립트 작성
        guard writeHookScript() else { return false }

        // 3. settings.json 업데이트
        return updateSettings()
    }

    /// 훅 스크립트 버전. 내용을 바꾸면 숫자를 올린다 → 앱이 켜질 때 옛 훅을 새로 쓴다. (install.sh의 훅도 같이 고친다)
    private static let hookVersionMarker = "# claudepet-hook v2"

    /// 세션 상태를 /tmp/claudepet-<세션>.json 에 남긴다.
    /// pid·app·term·orca_terminal은 펫 더블클릭으로 세션 창을 찾는 데 쓴다 (SessionJump). 훅의 부모 프로세스가 claude다.
    private static let hookScript = """
    #!/bin/bash
    \(hookVersionMarker)
    EVENT="$1"
    cat | python3 -c "
    import json, time, os, sys

    event = '$EVENT'
    ts = int(time.time())

    try:
        data = json.load(sys.stdin)
    except:
        data = {}

    session_id = data.get('session_id', 'unknown')
    cwd = data.get('cwd', '')
    tool = data.get('tool_name', 'none')

    status_file = f'/tmp/claudepet-{session_id}.json'

    if event == 'SessionEnd':
        try:
            os.remove(status_file)
        except:
            pass
    else:
        env = os.environ
        status = {
            'status': event,
            'tool': tool,
            'cwd': cwd,
            'session_id': session_id,
            'ts': ts,
            'pid': int('$PPID' or 0),
            'app': env.get('__CFBundleIdentifier', ''),
            'term': env.get('TERM_PROGRAM', ''),
            'orca_terminal': env.get('ORCA_TERMINAL_HANDLE', '')
        }
        with open(status_file, 'w') as f:
            json.dump(status, f)
    " 2>/dev/null
    """

    private static func upgradeHookIfNeeded() {
        guard let current = try? String(contentsOfFile: hookPath, encoding: .utf8),
              !current.contains(hookVersionMarker) else { return }
        _ = writeHookScript()
    }

    /// 실행 권한까지 준 임시 파일을 rename으로 바꿔 끼운다 → 도는 세션이 반쯤 쓴 훅이나 실행 권한 없는 훅을 만나지 않는다
    private static func writeHookScript() -> Bool {
        let tmpPath = hookPath + ".tmp"
        do {
            try hookScript.write(toFile: tmpPath, atomically: false, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmpPath)
        } catch {
            try? FileManager.default.removeItem(atPath: tmpPath)
            return false
        }
        guard rename(tmpPath, hookPath) == 0 else {
            try? FileManager.default.removeItem(atPath: tmpPath)
            return false
        }
        return true
    }

    private static func updateSettings() -> Bool {
        let fm = FileManager.default

        var settings: [String: Any]
        if fm.fileExists(atPath: settingsPath),
           let data = fm.contents(atPath: settingsPath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            settings = json
        } else {
            settings = [:]
        }

        var hooks = settings["hooks"] as? [String: Any] ?? [:]

        let eventsWithMatcher = ["PreToolUse", "PostToolUse", "PermissionRequest"]
        let eventsWithoutMatcher = ["SessionStart", "SessionEnd", "Stop", "SubagentStop", "UserPromptSubmit"]

        for event in eventsWithMatcher {
            let hookCommand = "~/.claude/hooks/\(hookFileName) \(event)"
            let hookEntry: [String: String] = ["type": "command", "command": hookCommand]

            if var groups = hooks[event] as? [[String: Any]] {
                var added = false
                for i in 0..<groups.count {
                    if var groupHooks = groups[i]["hooks"] as? [[String: Any]] {
                        let existing = groupHooks.compactMap { $0["command"] as? String }
                        if !existing.contains(hookCommand) {
                            groupHooks.append(hookEntry)
                            groups[i]["hooks"] = groupHooks
                        }
                        added = true
                        break
                    }
                }
                if !added {
                    groups.append(["matcher": "*", "hooks": [hookEntry]])
                }
                hooks[event] = groups
            } else {
                hooks[event] = [["matcher": "*", "hooks": [hookEntry]]]
            }
        }

        for event in eventsWithoutMatcher {
            let hookCommand = "~/.claude/hooks/\(hookFileName) \(event)"
            let hookEntry: [String: String] = ["type": "command", "command": hookCommand]

            if var groups = hooks[event] as? [[String: Any]] {
                var added = false
                for i in 0..<groups.count {
                    if var groupHooks = groups[i]["hooks"] as? [[String: Any]] {
                        let existing = groupHooks.compactMap { $0["command"] as? String }
                        if !existing.contains(hookCommand) {
                            groupHooks.append(hookEntry)
                            groups[i]["hooks"] = groupHooks
                        }
                        added = true
                        break
                    }
                }
                if !added {
                    groups.append(["hooks": [hookEntry]])
                }
                hooks[event] = groups
            } else {
                hooks[event] = [["hooks": [hookEntry]]]
            }
        }

        settings["hooks"] = hooks

        do {
            let jsonData = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])
            try jsonData.write(to: URL(fileURLWithPath: settingsPath))
            return true
        } catch {
            return false
        }
    }

    // MARK: - Antigravity 연동
    // Antigravity(앱·IDE) 세션을 알감자 펫으로 보이게 한다. "에이전트" 메뉴에서 Antigravity 를 켤 때만 묻고 설치한다.
    // ~/.gemini/config/hooks.json 에는 맨 끝에 우리 이름의 항목 하나만 글자로 끼워 넣는다(AntigravityHookConfig). 기존 항목의 내용·순서는 그대로다.
    // Claude 쪽 코드·설정은 건드리지 않는다.

    private static let antigravityHookDir = NSHomeDirectory() + "/.gemini/config/hooks"
    private static let antigravityHookPath = NSHomeDirectory() + "/.gemini/config/hooks/claudepet-antigravity-hook.sh"
    private static let antigravityHooksJSON = NSHomeDirectory() + "/.gemini/config/hooks.json"

    /// 연동 훅이 이미 설치되어 있는가(스크립트가 있고 hooks.json 에 우리 항목이 있다)
    static var antigravityHookInstalled: Bool {
        FileManager.default.fileExists(atPath: antigravityHookPath)
            && AntigravityHookConfig.hasEntry(FileManager.default.contents(atPath: antigravityHooksJSON))
    }

    /// 앱이 켜질 때 부른다. 이미 연동했으면 스크립트 판만 올린다(스크립트는 우리 파일이다). 새로 설치하거나 묻지는 않는다.
    static func upgradeAntigravityHookIfNeeded() {
        guard antigravityHookInstalled,
              let current = try? String(contentsOfFile: antigravityHookPath, encoding: .utf8),
              !current.contains(AntigravityHookScript.versionMarker) else { return }
        _ = writeAntigravityHookScript()
    }

    /// "에이전트" 메뉴에서 Antigravity 를 켤 때 부른다. 무엇이 바뀌는지 보여 주고 동의하면 설치한다.
    /// 연동됐으면(이미 설치돼 있었던 경우 포함) true.
    static func connectAntigravity() -> Bool {
        if antigravityHookInstalled { return true }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        defer { NSApp.setActivationPolicy(.accessory) }
        let ko = L10n.isKorean
        let events = AntigravityHookConfig.events
        let alert = NSAlert()
        alert.messageText = ko ? "Antigravity 연동" : "Antigravity Integration"
        alert.informativeText = ko
            ? "Antigravity 세션을 알감자 펫으로 보여 드릴게요!\n\n바뀌는 것:\n- 스크립트를 새로 씁니다: ~/.gemini/config/hooks/claudepet-antigravity-hook.sh\n- ~/.gemini/config/hooks.json 맨 끝에 \"\(AntigravityHookConfig.entryName)\" 항목 하나를 더합니다(사건: \(events.joined(separator: "·"))).\n- 원본은 hooks.json.claudepet.bak 으로 백업하고(처음 한 번), 다른 훅은 그대로 둡니다.\n- 기록하는 것은 시각·상태·대화 번호·작업 폴더·도구 이름뿐이며, 대화 내용과 도구 인자·결과는 읽지 않습니다.\n\n연동하시겠습니까?"
            : "Show your Antigravity sessions as baby potato pets!\n\nWhat changes:\n- Writes a script: ~/.gemini/config/hooks/claudepet-antigravity-hook.sh\n- Adds one entry \"\(AntigravityHookConfig.entryName)\" at the end of ~/.gemini/config/hooks.json (events: \(events.joined(separator: ", "))).\n- Keeps a backup as hooks.json.claudepet.bak (first time only); other hooks are left as they are.\n- Only time, status, conversation id, workspace folder and tool names are recorded; conversation text and tool arguments/results are never read.\n\nWould you like to connect?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: ko ? "연동하기" : "Connect")
        alert.addButton(withTitle: ko ? "취소" : "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        let success = installAntigravityHooks()
        let result = NSAlert()
        if success {
            result.messageText = ko ? "Antigravity 연동 완료!" : "Antigravity connected!"
            result.informativeText = ko ? "Antigravity 를 새로 시작하면 적용됩니다." : "Restart Antigravity to apply."
            result.alertStyle = .informational
        } else {
            result.messageText = ko ? "Antigravity 연동 실패" : "Antigravity connection failed"
            result.informativeText = ko
                ? "~/.gemini/config/hooks.json 을 고치지 못했습니다. 파일은 바뀌지 않았습니다."
                : "Could not update ~/.gemini/config/hooks.json. The file was left unchanged."
            result.alertStyle = .warning
        }
        result.addButton(withTitle: ko ? "확인" : "OK")
        result.runModal()
        return success
    }

    /// 스크립트를 쓰고 hooks.json 에 병합한다. 스크립트를 먼저 써서 hooks.json 이 없는 파일을 가리키는 일이 없게 한다.
    private static func installAntigravityHooks() -> Bool {
        let fm = FileManager.default
        do {
            try fm.createDirectory(atPath: antigravityHookDir, withIntermediateDirectories: true)
        } catch {
            return false
        }
        guard writeAntigravityHookScript() else { return false }

        let existing = fm.contents(atPath: antigravityHooksJSON)
        switch AntigravityHookConfig.merge(existing: existing, scriptPath: antigravityHookPath) {
        case .unchanged:
            return true
        case .unparseable:
            return false
        case .updated(let data):
            return replaceConfigFile(at: antigravityHooksJSON, existing: existing, with: data)
        }
    }

    private static func writeAntigravityHookScript() -> Bool {
        let tmpPath = antigravityHookPath + ".tmp"
        do {
            try AntigravityHookScript.source.write(toFile: tmpPath, atomically: false, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmpPath)
        } catch {
            try? FileManager.default.removeItem(atPath: tmpPath)
            return false
        }
        guard rename(tmpPath, antigravityHookPath) == 0 else {
            try? FileManager.default.removeItem(atPath: tmpPath)
            return false
        }
        return true
    }

    /// 설정 파일을 바꿔 쓴다: 심볼릭 링크면 실제 파일에, 끊긴 링크면 손대지 않는다. 백업은 처음 한 번만(`.claudepet.bak`), 권한은 원본 그대로.
    private static func replaceConfigFile(at path: String, existing: Data?, with data: Data) -> Bool {
        let fm = FileManager.default
        let real = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        if (try? fm.attributesOfItem(atPath: real))?[.type] as? FileAttributeType == .typeSymbolicLink {
            return false
        }
        let backup = real + ".claudepet.bak"
        if existing != nil, !fm.fileExists(atPath: backup) {
            do { try fm.copyItem(atPath: real, toPath: backup) } catch { return false }
        }
        let attrs = try? fm.attributesOfItem(atPath: real)
        let tmp = real + ".claudepet.tmp"
        do {
            try data.write(to: URL(fileURLWithPath: tmp))
            if let perm = attrs?[.posixPermissions] { try? fm.setAttributes([.posixPermissions: perm], ofItemAtPath: tmp) }
        } catch {
            try? fm.removeItem(atPath: tmp)
            return false
        }
        guard rename(tmp, real) == 0 else {
            try? fm.removeItem(atPath: tmp)
            return false
        }
        return true
    }
}

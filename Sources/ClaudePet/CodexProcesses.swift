import Darwin
import Foundation

/// 터미널에서 도는 Codex CLI 를 찾는다. 끝난 터미널 세션의 Codex 펫을 빼는 데 쓴다(`CodexSessionScanner.liveTerminalSessions`).
enum CodexProcesses {
    /// 터미널에 붙어 도는 내 `codex` 프로세스마다의 작업 폴더(못 읽은 폴더는 빈 글자). 프로세스 목록을 못 읽으면 nil
    /// (그때는 아무 세션도 빼지 않는다). 데스크톱 앱의 app-server·데몬·sandbox 는 터미널이 없어 넣지 않는다.
    static func terminalCwds() -> [String]? {
        // 재는 사이 프로세스가 많이 늘면 실패한다. 한 번 더 해 본다(실패가 이어지면 그 주기에만 뺀 Codex 펫이 되살아난다)
        guard let pids = terminalPids() ?? terminalPids() else { return nil }
        return pids.map(cwd(of:))
    }

    private static func terminalPids() -> [pid_t]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size > 0 else { return nil }
        let stride = MemoryLayout<kinfo_proc>.stride
        // 재는 사이 프로세스가 늘 수 있어 여유를 둔다
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 32)
        size = procs.count * stride
        guard sysctl(&mib, UInt32(mib.count), &procs, &size, nil, 0) == 0 else { return nil }

        let me = getuid()
        var pids: [pid_t] = []
        // 내 프로세스 가운데 터미널이 붙은 것만 (-1 = 터미널 없음, NODEV)
        for proc in procs.prefix(size / stride) where proc.kp_eproc.e_tdev != -1 && proc.kp_eproc.e_ucred.cr_uid == me {
            let name = withUnsafeBytes(of: proc.kp_proc.p_comm) { raw in
                String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            if name == "codex" { pids.append(proc.kp_proc.p_pid) }
        }
        return pids
    }

    private static func cwd(of pid: pid_t) -> String {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return "" }
        return withUnsafeBytes(of: info.pvi_cdir.vip_path) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }
}

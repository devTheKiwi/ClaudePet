import Foundation

/// 기록에서 찾은, 지금 살아 있는 Codex 사용자 세션 하나
public struct CodexLiveSession: Equatable {
    public let sessionId: String
    public let cwd: String
    public let activity: CodexRollout.Activity
    public let modified: Date
    /// Codex 데스크톱 앱에서 연 세션인가 (VS Code 확장·터미널 세션은 아니다)
    public let isDesktop: Bool
    /// 터미널에서 `codex` 로 연 세션인가. 끝났는지를 터미널에 붙은 `codex` 프로세스와 짝 맞춰 가늠한다
    public let isTerminal: Bool

    public init(sessionId: String, cwd: String, activity: CodexRollout.Activity, modified: Date,
                isDesktop: Bool, isTerminal: Bool) {
        self.sessionId = sessionId
        self.cwd = cwd
        self.activity = activity
        self.modified = modified
        self.isDesktop = isDesktop
        self.isTerminal = isTerminal
    }
}

/// Codex 세션 기록 폴더를 훑어 지금 살아 있는 사용자 세션을 찾는다 (판정 규칙은 `CodexRollout`).
/// Codex 설정을 바꾸지 않고 읽기만 한다.
///
/// 2초마다 불리므로 싸게 돈다: 폴더 목록과 수정 시각만 보고, 파일은 늘어난 부분만 읽는다.
/// 처음 보는 파일만 끝 8MB 를 한 번 읽는다(관찰한 기록에서는 한 턴이 대부분 5MB 이하였다).
public final class CodexSessionScanner {
    /// 처음 보는 파일에서 마지막 작업 줄을 찾으려고 읽는 양
    public static let defaultBootstrapBytes: UInt64 = 8 * 1_048_576
    /// 첫 줄(session_meta) 앞부분. 세션 번호·작업 폴더·출처는 이 안에 있다(관찰한 바로는 앞 1KB 안이고, 뒤쪽은 긴 지침 글)
    static let headBytes = 16_384

    private struct Track {
        var meta: CodexRollout.Meta?
        var metaReadAtSize: UInt64 = 0   // 세션 정보를 못 읽었으면 파일이 늘 때 다시 읽는다 (첫 줄이 아직 안 쓰인 새 파일)
        var offset: UInt64 = 0           // 여기까지 읽었다
        var started = false              // 끝부분을 한 번 읽었는가
        var event: CodexRollout.Activity?  // 지금까지 본 마지막 작업 줄. 늘어난 부분에 작업 줄이 없으면 그대로 둔다
        var carry = Data()               // 줄 중간에서 끊긴 꼬리. 다음에 이어 붙인다
    }

    private let root: URL
    private let keepSeconds: Int
    private let bootstrapBytes: UInt64
    private var tracks: [String: Track] = [:]

    /// 기록이 남아 있는 사용자 세션 (숨긴 세션 포함). 숨었다 다시 나오는 Codex 펫의 색·작업시간을 기억할지 정할 때 쓴다
    public private(set) var knownIds = Set<String>()

    public init(root: URL = URL(fileURLWithPath: NSHomeDirectory() + "/.codex/sessions"), keepSeconds: Int = 7200,
                bootstrapBytes: UInt64 = CodexSessionScanner.defaultBootstrapBytes) {
        self.root = root
        self.keepSeconds = keepSeconds
        self.bootstrapBytes = bootstrapBytes
    }

    /// - Parameters:
    ///   - idleHideAfter: 쉬는 세션을 이만큼(초) 지나면 뺀다
    ///   - excluding: 다른 경로로 이미 뜬 세션. 기록에서는 뺀다 → 펫이 두 마리 뜨지 않는다
    ///   - desktopRunning: Codex 데스크톱 앱이 떠 있는가. false 면 데스크톱 세션을 모두 뺀다(`liveDesktopSessions`). 모르면 nil
    ///   - terminalCwds: 지금 터미널에 붙어 도는 `codex` 프로세스마다의 작업 폴더. 주면 끝난 터미널 세션을 뺀다(`liveTerminalSessions`). 모르면 nil
    public func scan(now: Date, idleHideAfter: Int, excluding: Set<String> = [],
                     terminalCwds: [String]? = nil, desktopRunning: Bool? = nil) -> [CodexLiveSession] {
        var result: [CodexLiveSession] = []
        var known = Set<String>()
        var seen = Set<String>()
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                          options: [.skipsHiddenFiles]) else {
            knownIds = []
            tracks = [:]
            return []
        }

        for case let file as URL in walker {
            let name = file.lastPathComponent
            guard name.hasPrefix("rollout-"), name.hasSuffix(".jsonl"),
                  let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true,
                  let modified = values.contentModificationDate else { continue }
            let age = Int(now.timeIntervalSince(modified))
            guard age <= keepSeconds else { continue }   // 오래 멈춘 세션은 열어 보지도 않는다

            let path = file.path
            seen.insert(path)
            let size = UInt64(max(0, values.fileSize ?? 0))
            var track = tracks[path] ?? Track()
            defer { tracks[path] = track }

            if track.meta == nil && (track.metaReadAtSize != size || size == 0) {
                track.metaReadAtSize = size
                // 첫 줄이 다 쓰이기 전이면(줄바꿈도 없고 앞부분도 다 안 찼으면) 출처 표시가 아직 없을 수 있으니 다음에 다시 읽는다
                track.meta = Self.read(file, from: 0, count: Self.headBytes)
                    .flatMap { $0.count >= Self.headBytes || $0.contains(0x0A) ? $0 : nil }
                    .flatMap { CodexRollout.meta(fileName: name, head: String(decoding: $0, as: UTF8.self)) }
            }
            guard let meta = track.meta, meta.isUserThread else { continue }
            known.insert(meta.sessionId)
            if excluding.contains(meta.sessionId) { continue }

            advance(&track, file: file, size: size)
            let activity = CodexRollout.activity(lastEvent: track.event, secondsSinceWrite: max(0, age))
            result.append(CodexLiveSession(sessionId: meta.sessionId, cwd: meta.cwd, activity: activity,
                                           modified: modified, isDesktop: meta.isDesktop,
                                           isTerminal: meta.origin == .terminal))
        }

        // 지워졌거나 오래돼 빠진 파일은 기억에서도 뺀다
        tracks = tracks.filter { seen.contains($0.key) }
        knownIds = known
        // 끝난 터미널 세션을 먼저 빼고, 그다음 오래 쉰 세션을 숨긴다. 순서가 반대면 오래 쉬어 숨은(그러나 살아 있는)
        // 터미널 세션의 프로세스 자리가 방금 끝난 세션에게 넘어가 그 Codex 펫이 남는다
        var alive = terminalCwds.map { Self.liveTerminalSessions(result, terminalCwds: $0) } ?? result
        if let desktopRunning { alive = Self.liveDesktopSessions(alive, desktopRunning: desktopRunning) }
        return alive.filter { session in
            session.activity == .working || Int(now.timeIntervalSince(session.modified)) <= idleHideAfter
        }
    }

    /// Codex 데스크톱 앱이 꺼졌으면 그 앱에서 연 세션을 모두 뺀다.
    ///
    /// 데스크톱 세션은 앱이 꺼져도 기록에 끝 줄이 남지 않아, Codex 메인 펫만 사라지고 세션 펫들은 쉬는 펫 숨기기
    /// 시간까지 돌아다녔다. 앱이 없으면 그 세션은 일할 수도 없으므로 마지막 줄이
    /// `task_started` 인(일하다 앱이 꺼진) 세션도 함께 뺀다. 터미널·VS Code 세션은 그대로 둔다.
    public static func liveDesktopSessions(_ sessions: [CodexLiveSession], desktopRunning: Bool) -> [CodexLiveSession] {
        desktopRunning ? sessions : sessions.filter { !$0.isDesktop }
    }

    /// 끝난 터미널 세션을 뺀다.
    ///
    /// Codex 는 `/exit` 로 끝내도 기록에 종료 줄을 남기지 않아(마지막 줄이 `task_complete` 로 남는다) 기록만으로는
    /// 끝난 세션을 알 수 없다. 그래서 터미널에 붙어 도는 `codex` 프로세스와 짝을 맞춘다.
    /// - 작업 중인 세션은 늘 남긴다.
    /// - 쉬는 세션은 같은 작업 폴더에서 도는 프로세스 수만큼(일하는 세션 몫을 뺀 만큼) 최근 순으로 남긴다.
    ///   폴더가 서로 다르면 어느 창이 끝났는지 정확히 가려진다.
    /// - 짝이 안 맞는 프로세스(어느 터미널 세션의 폴더와도 다르거나, 한 폴더에서 세션보다 많이 도는 것 — `--cd` 로
    ///   다른 폴더의 세션을 연 경우 등)는 남는 자리로 쳐서, 짝이 없는 쉬는 세션에게 최근 순으로 준다
    ///   → 살아 있는 세션을 되도록 빼지 않는다. 다만 같은 폴더에 방금 끝낸 세션 기록이 남아 있으면 그 세션이
    ///   자리를 먼저 받으므로, 그 폴더에서 `--cd` 로 연 세션은 가려내지 못한다(한계).
    /// 같은 폴더에서 터미널을 여러 개 띄웠을 때는 어느 창이 끝났는지 알 수 없어, 가장 오래 쉰 세션부터 빠진다.
    /// 데스크톱·VS Code 세션은 그대로 둔다(쉬는 펫 숨기기 시간으로 숨는다).
    public static func liveTerminalSessions(_ sessions: [CodexLiveSession], terminalCwds: [String]) -> [CodexLiveSession] {
        let terminal = sessions.filter(\.isTerminal)
        var processes: [String: Int] = [:]
        for cwd in terminalCwds { processes[normalized(cwd), default: 0] += 1 }
        let sessionFolders = Set(terminal.map { normalized($0.cwd) })

        var kept = Set<String>()
        var unmatched: [CodexLiveSession] = []
        // 남는 자리: 어느 터미널 세션의 폴더와도 안 맞는 프로세스 + 한 폴더에서 세션보다 많이 도는 프로세스
        var spare = processes.filter { !sessionFolders.contains($0.key) }.values.reduce(0, +)
        for (folder, group) in Dictionary(grouping: terminal, by: { normalized($0.cwd) }) {
            let working = group.filter { $0.activity == .working }.count
            let idle = group.filter { $0.activity == .idle }.sorted { $0.modified > $1.modified }
            let running = processes[folder] ?? 0
            kept.formUnion(idle.prefix(max(0, running - working)).map(\.sessionId))
            spare += max(0, running - working - idle.count)
            if running == 0 { unmatched.append(contentsOf: idle) }
        }
        kept.formUnion(unmatched.sorted { $0.modified > $1.modified }.prefix(spare).map(\.sessionId))

        return sessions.filter { !$0.isTerminal || $0.activity == .working || kept.contains($0.sessionId) }
    }

    /// 폴더 경로를 견줄 수 있게 맞춘다 (끝 빗금, `/tmp` 같은 링크)
    static func normalized(_ path: String) -> String {
        path.isEmpty ? "" : URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// 늘어난 부분만 읽어 마지막 작업 줄을 갱신한다
    private func advance(_ track: inout Track, file: URL, size: UInt64) {
        if size < track.offset {   // 파일이 줄었다(다시 쓰임) → 처음부터 다시 본다
            track = Track(meta: track.meta, metaReadAtSize: track.metaReadAtSize)
        }
        guard !track.started || size > track.offset else { return }

        if track.started && size - track.offset <= bootstrapBytes {
            guard let data = Self.read(file, from: track.offset, count: Int(size - track.offset)) else { return }
            Self.consume(&track, track.carry + data)
        } else {
            // 처음 보거나 한꺼번에 많이 늘었으면 끝부분만 읽는다. 건너뛴 구간에 무엇이 있었는지 모르므로
            // 전에 본 작업 줄은 잊는다(끝부분에 작업 줄이 없으면 기록이 늘고 있는지로 판정).
            // 바로 앞 한 글자부터 읽어, 줄바꿈 뒤부터가 온전한 줄이 되게 한다(딱 줄 시작에서 잘려도 그 줄을 버리지 않는다)
            let start = size > bootstrapBytes ? size - bootstrapBytes - 1 : 0
            guard var data = Self.read(file, from: start, count: Int(size - start)) else { return }
            track.event = nil
            track.carry = Data()
            if start > 0 {
                guard let firstBreak = data.firstIndex(of: 0x0A) else {
                    track.offset = size
                    track.started = true
                    return
                }
                data = data.subdata(in: data.index(after: firstBreak)..<data.endIndex)
            }
            Self.consume(&track, data)
        }
        track.offset = size
        track.started = true
    }

    /// 온전한 줄까지만 판정하고, 줄 중간에서 끊긴 꼬리는 다음에 이어 붙인다
    private static func consume(_ track: inout Track, _ data: Data) {
        guard let lastBreak = data.lastIndex(of: 0x0A) else {
            track.carry = data.count > 1_048_576 ? Data() : data   // 줄바꿈 없는 아주 긴 줄은 붙들지 않는다
            return
        }
        let complete = data.subdata(in: data.startIndex..<lastBreak)
        if let event = CodexRollout.lastTaskEvent(tail: String(decoding: complete, as: UTF8.self)) {
            track.event = event
        }
        track.carry = data.subdata(in: data.index(after: lastBreak)..<data.endIndex)
    }

    /// 일반 파일만 읽는다. 검사와 열기 사이에 FIFO·링크로 바뀌어도 멈추지 않게, 막지 않는 방식으로 열고 다시 확인한다.
    private static func read(_ file: URL, from offset: UInt64, count: Int) -> Data? {
        let fd = open(file.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, count > 0 else { return nil }
        do {
            try handle.seek(toOffset: offset)
            return try handle.read(upToCount: count)
        } catch {
            return nil
        }
    }
}

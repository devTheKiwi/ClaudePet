import Foundation

struct TokenUsage {
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var cacheCreationTokens: Int = 0
    var cacheReadTokens: Int = 0

    var totalTokens: Int { inputTokens + outputTokens + cacheCreationTokens + cacheReadTokens }

    static func += (sum: inout TokenUsage, more: TokenUsage) {
        sum.inputTokens += more.inputTokens
        sum.outputTokens += more.outputTokens
        sum.cacheCreationTokens += more.cacheCreationTokens
        sum.cacheReadTokens += more.cacheReadTokens
    }

    static func formatTokens(_ count: Int) -> String {
        if count < 1000 {
            return "\(count)"
        } else if count < 1_000_000 {
            let k = Double(count) / 1000.0
            return String(format: "%.1fK", k)
        } else {
            let m = Double(count) / 1_000_000.0
            return String(format: "%.1fM", m)
        }
    }
}

/// 답 하나가 쓴 토큰.
///
/// 클로드는 답 하나를 생각·글·도구로 나눠 여러 줄에 적으면서, 줄마다 그 답 전체의 토큰 수를 똑같이 적는다.
/// 줄마다 더하면 몇 배로 부풀어서, 답(message.id)마다 한 번만 센다.
private struct Answer {
    var tokens: TokenUsage
    var at: String   // 마지막으로 적힌 시각 — UTC 글자("2026-12-30T04:17:26.123Z")라 그대로 견줘도 순서가 맞다

    /// 같은 답이 또 나오면 더하지 않고 큰 쪽을 남긴다
    /// (답이 끝나기 전에 적힌 줄은 숫자가 작고, 갈라서 이어 쓴 세션에는 0으로 복사된 줄도 있다)
    static func same(_ a: Answer, _ b: Answer) -> Answer {
        Answer(
            tokens: TokenUsage(
                inputTokens: max(a.tokens.inputTokens, b.tokens.inputTokens),
                outputTokens: max(a.tokens.outputTokens, b.tokens.outputTokens),
                cacheCreationTokens: max(a.tokens.cacheCreationTokens, b.tokens.cacheCreationTokens),
                cacheReadTokens: max(a.tokens.cacheReadTokens, b.tokens.cacheReadTokens)
            ),
            at: max(a.at, b.at)
        )
    }
}

/// 기록 파일(.jsonl) 하나
private struct Transcript {
    let path: String
    let session: String   // <세션>.jsonl, 또는 그 세션이 부른 서브에이전트의 <세션>/subagents/….jsonl
    let isMain: Bool      // 세션 본인의 기록인지 (아니면 서브에이전트의 것)
    let size: Int
    let modified: Date
}

/// 기록 파일 하나를 어디까지 셌는지
private struct Progress {
    var size = -1                         // 지난번에 본 크기·수정 시각 — 그대로면 파일을 열지 않는다
    var modified = Date.distantPast
    var read = 0                          // 여기까지 셌다 (늘 줄이 끝난 자리)
    var before = Data()                   // read 바로 앞 조각 — 달라졌으면 파일이 새로 쓰인 것
    var answers: [String: Answer] = [:]
    var model: String?                    // 마지막 답의 모델
}

/// ~/.claude/projects 의 기록에서 오늘 쓴 토큰과 세션마다 쓴 토큰을 센다.
///
/// 하루치 기록이 수백 MB 라서, 30초마다 백그라운드에서 지난번 뒤로 새로 쌓인 줄만 읽는다.
/// 메뉴와 말풍선은 센 값을 가져다 쓰기만 하므로 펫이 멈칫하지 않는다.
class TokenTracker {
    private let claudeProjectsDir: String

    // 지난번에 센 값 — 메인 스레드에서만 읽고 쓴다
    private var day = Date.distantPast   // 어느 날 것을 셌는지
    private var today = TokenUsage()
    private var sessions: [String: (tokens: TokenUsage, model: String?)] = [:]
    private var countedAt = Date.distantPast
    private var counting = false

    // 파일마다 어디까지 셌는지 — queue 에서만 읽고 쓴다
    private let queue = DispatchQueue(label: "com.claudepet.tokens", qos: .utility)
    private var progress: [String: Progress] = [:]

    init() {
        claudeProjectsDir = NSHomeDirectory() + "/.claude/projects"
    }

    /// 오늘 전체 토큰 사용량. 자정을 넘기면 다시 셀 때까지 0 — 어제 숫자를 오늘 것처럼 보여 주지 않는다
    func todayUsage() -> TokenUsage {
        return day == Calendar.current.startOfDay(for: Date()) ? today : TokenUsage()
    }

    /// 특정 세션의 토큰 사용량 (그 세션이 부른 서브에이전트가 쓴 것까지)
    func usageForSession(_ sessionId: String) -> TokenUsage {
        return sessions[sessionId]?.tokens ?? TokenUsage()
    }

    /// 세션의 모델명 (마지막 답에 적힌 것)
    func modelForSession(_ sessionId: String) -> String? {
        return sessions[sessionId]?.model
    }

    /// 메인 스레드에서 2초마다 불린다. 30초가 지났거나, 날짜가 바뀌었거나, 처음 보는 세션이 있으면 백그라운드에서 다시 센다.
    func refresh(sessions ids: [String]) {
        let startOfDay = Calendar.current.startOfDay(for: Date())
        let due = abs(Date().timeIntervalSince(countedAt)) >= 30   // abs: 시계가 뒤로 맞춰져도 멈춰 있지 않게
            || day != startOfDay || ids.contains { sessions[$0] == nil }
        guard due, !counting else { return }

        counting = true
        queue.async { [weak self] in
            guard let self = self else { return }
            let counted = autoreleasepool { self.count(since: startOfDay, sessions: ids) }
            DispatchQueue.main.async {
                self.day = startOfDay
                self.today = counted.today
                self.sessions = counted.sessions
                self.countedAt = Date()
                self.counting = false
            }
        }
    }

    // MARK: - 세기

    private func count(since startOfDay: Date, sessions ids: [String]) -> (today: TokenUsage, sessions: [String: (tokens: TokenUsage, model: String?)]) {
        // 오늘 수정된 파일(그 외 파일엔 오늘 기록이 있을 수 없음)과, 펫이 떠 있는 세션의 파일
        let files = transcripts().filter { $0.modified >= startOfDay || ids.contains($0.session) }
        for file in files {
            readOn(file, &progress[file.path, default: Progress()])
        }
        let paths = Set(files.map { $0.path })
        progress = progress.filter { paths.contains($0.key) }   // 지워졌거나 더 볼 일 없는 파일은 잊는다

        var counted: [String: (tokens: TokenUsage, model: String?)] = [:]
        for id in ids {
            let own = files.filter { $0.session == id }
            counted[id] = (total(own), own.first { $0.isMain }.flatMap { progress[$0.path]?.model })
        }
        return (total(files, since: TokenTracker.iso8601WithFractional.string(from: startOfDay)), counted)
    }

    /// 파일들에 적힌 답의 합계. 세션 파일 하나가 여러 날에 걸쳐 쌓이므로, "오늘"은 파일이 아니라 답이 적힌 시각으로 가린다.
    private func total(_ files: [Transcript], since: String = "") -> TokenUsage {
        var answers: [String: Answer] = [:]
        for file in files {
            // 세션을 갈라서 이어 쓰면 같은 답이 두 파일에 있다 — 파일이 달라도 한 번만
            answers.merge(progress[file.path]?.answers ?? [:], uniquingKeysWith: Answer.same)
        }
        var sum = TokenUsage()
        for answer in answers.values where answer.at >= since {
            sum += answer.tokens
        }
        return sum
    }

    // MARK: - 읽기

    /// 프로젝트 폴더들 아래의 기록 파일 전부. 서브에이전트의 기록은 세션 폴더 안쪽에 따로 있다
    private func transcripts() -> [Transcript] {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        var found: [Transcript] = []
        for project in (try? fm.contentsOfDirectory(atPath: claudeProjectsDir)) ?? [] {
            let folder = URL(fileURLWithPath: "\(claudeProjectsDir)/\(project)").resolvingSymlinksInPath()
            guard let entries = fm.enumerator(at: folder, includingPropertiesForKeys: Array(keys)) else { continue }
            for case let url as URL in entries where url.pathExtension == "jsonl" {
                guard let values = try? url.resourceValues(forKeys: keys),
                      let size = values.fileSize, let modified = values.contentModificationDate,
                      let top = url.pathComponents.suffix(entries.level).first else { continue }   // <세션>.jsonl 또는 <세션>
                found.append(Transcript(
                    path: url.path,
                    session: String(top.prefix { $0 != "." }),
                    isMain: entries.level == 1,
                    size: size,
                    modified: modified
                ))
            }
        }
        return found
    }

    /// 지난번에 센 자리부터 이어서 센다
    private func readOn(_ transcript: Transcript, _ p: inout Progress) {
        guard p.size != transcript.size || p.modified != transcript.modified,
              let file = FileHandle(forReadingAtPath: transcript.path) else { return }   // 지금 못 열면 지난번 값 그대로
        defer { try? file.close() }

        // 이어 적힌 파일은 더 길어지고, 센 부분의 끝 조각이 그대로 있다. 아니면 새로 쓰인 것이니 처음부터 센다
        if p.read > 0 {
            try? file.seek(toOffset: UInt64(p.read - p.before.count))
            if transcript.size <= p.size || (try? file.read(upToCount: p.before.count)) != p.before {
                p = Progress()
                try? file.seek(toOffset: 0)
            }
        }

        var rest = Data()   // 아직 줄이 끝나지 않은 조각 — 다 적히면 다음번에 센다
        var atEnd = false
        while !atEnd {
            autoreleasepool {   // 1MB 씩 읽는다 — 처음에 수백 MB 를 읽을 때도 메모리를 조금만 쓴다
                let piece = (try? file.read(upToCount: 1 << 20)) ?? Data()
                atEnd = piece.isEmpty
                rest += piece
                let done = addLines(rest, to: &p)
                p.read += done
                p.before = Data((p.before + rest.prefix(done)).suffix(1024))
                rest = Data(rest.dropFirst(done))
            }
        }
        p.size = p.read + rest.count
        p.modified = transcript.modified
    }

    /// `data`의 줄들을 세고, 줄이 끝난 데까지의 바이트 수를 돌려준다
    private func addLines(_ data: Data, to p: inout Progress) -> Int {
        return data.withUnsafeBytes { bytes -> Int in
            guard let base = bytes.baseAddress else { return 0 }
            var start = 0
            while start < bytes.count, let newline = memchr(base + start, 0x0A, bytes.count - start) {
                let length = UnsafeRawPointer(newline) - (base + start)
                // 기록은 거의 대화와 파일 내용이다 — 글자로 먼저 걸러서 토큰이 적힌 줄만 JSON 으로 푼다
                if memmem(base + start, length, "\"usage\"", 7) != nil {
                    addLine(Data(bytes: base + start, count: length), to: &p)
                }
                start += length + 1
            }
            return start
        }
    }

    private func addLine(_ line: Data, to p: inout Progress) {
        guard let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let message = json["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any] else {
            return
        }

        let answer = Answer(
            tokens: TokenUsage(
                inputTokens: usage["input_tokens"] as? Int ?? 0,
                outputTokens: usage["output_tokens"] as? Int ?? 0,
                cacheCreationTokens: usage["cache_creation_input_tokens"] as? Int ?? 0,
                cacheReadTokens: usage["cache_read_input_tokens"] as? Int ?? 0
            ),
            at: TokenTracker.utc(json["timestamp"] as? String ?? "")
        )
        p.model = message["model"] as? String ?? p.model

        // 답에 번호가 없으면(클로드 대신 다른 서버를 쓸 때) 줄 번호(uuid)로 — 그때는 줄마다 센다
        guard let id = [message["id"], json["uuid"]].compactMap({ $0 as? String }).first(where: { !$0.isEmpty }) else { return }
        p.answers[id] = p.answers[id].map { Answer.same($0, answer) } ?? answer
    }

    // MARK: - Timestamp

    private static let iso8601WithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let iso8601Plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// 적힌 시각을 UTC 글자로. 클로드는 늘 그 꼴로 적어서 그대로 쓴다 — 줄마다 날짜로 풀면 세는 일 가운데 그게 제일 느리다.
    /// 다른 시간대로 적힌 것만 풀어서 바꾼다.
    private static func utc(_ timestamp: String) -> String {
        if timestamp.hasSuffix("Z") { return timestamp }
        let date = iso8601WithFractional.date(from: timestamp) ?? iso8601Plain.date(from: timestamp)
        return date.map { iso8601WithFractional.string(from: $0) } ?? ""
    }
}

/**
 * TokenTracker.swift 포팅
 *
 * %USERPROFILE%\.claude\projects 의 기록에서 오늘 쓴 토큰과 세션마다 쓴 토큰을 센다.
 *
 * 하루치 기록이 수백 MB 라서, 30초마다 지난번 뒤로 새로 쌓인 줄만 비동기로 읽는다.
 * 메뉴와 말풍선은 센 값을 가져다 쓰기만 하므로 메인 프로세스가 멈추지 않는다 (멈추면 펫 이동이 끊긴다).
 */

import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

export interface TokenUsage {
  inputTokens: number;
  outputTokens: number;
  cacheCreationTokens: number;
  cacheReadTokens: number;
}

export const EMPTY_USAGE: TokenUsage = {
  inputTokens: 0,
  outputTokens: 0,
  cacheCreationTokens: 0,
  cacheReadTokens: 0,
};

export function totalTokens(u: TokenUsage): number {
  return u.inputTokens + u.outputTokens + u.cacheCreationTokens + u.cacheReadTokens;
}

export function formatTokens(count: number): string {
  if (count < 1000) return String(count);
  if (count < 1_000_000) return (count / 1000).toFixed(1) + 'K';
  return (count / 1_000_000).toFixed(1) + 'M';
}

/**
 * 답 하나가 쓴 토큰.
 *
 * 클로드는 답 하나를 생각·글·도구로 나눠 여러 줄에 적으면서, 줄마다 그 답 전체의 토큰 수를 똑같이 적는다.
 * 줄마다 더하면 몇 배로 부풀어서, 답(message.id)마다 한 번만 센다.
 */
interface Answer extends TokenUsage {
  at: number;   // 마지막으로 적힌 시각 (ms)
}

/**
 * 같은 답이 또 나오면 더하지 않고 큰 쪽을 남긴다.
 * (답이 끝나기 전에 적힌 줄은 숫자가 작고, 갈라서 이어 쓴 세션에는 0으로 복사된 줄도 있다)
 */
function addAnswer(answers: Map<string, Answer>, id: string, a: Answer): void {
  const b = answers.get(id);
  answers.set(id, !b ? a : {
    inputTokens: Math.max(a.inputTokens, b.inputTokens),
    outputTokens: Math.max(a.outputTokens, b.outputTokens),
    cacheCreationTokens: Math.max(a.cacheCreationTokens, b.cacheCreationTokens),
    cacheReadTokens: Math.max(a.cacheReadTokens, b.cacheReadTokens),
    at: Math.max(a.at, b.at),
  });
}

/** 기록 파일(.jsonl) 하나 */
interface Transcript {
  path: string;
  session: string;   // <세션>.jsonl, 또는 그 세션이 부른 서브에이전트의 <세션>\subagents\….jsonl
  isMain: boolean;   // 세션 본인의 기록인지 (아니면 서브에이전트의 것)
  size: number;
  modified: number;
}

/** 기록 파일 하나를 어디까지 셌는지 */
class Progress {
  size = -1;                             // 지난번에 본 크기·수정 시각 — 그대로면 파일을 열지 않는다
  modified = 0;
  read = 0;                              // 여기까지 셌다 (늘 줄이 끝난 자리)
  before: Buffer = Buffer.alloc(0);      // read 바로 앞 조각 — 달라졌으면 파일이 새로 쓰인 것
  answers = new Map<string, Answer>();
  model: string | null = null;           // 마지막 답의 모델
}

export class TokenTracker {
  private projectsDir: string;

  // 지난번에 센 값
  private day = 0;   // 어느 날 것을 셌는지
  private today: TokenUsage = EMPTY_USAGE;
  private sessions = new Map<string, { tokens: TokenUsage; model: string | null }>();
  private countedAt = 0;
  private counting = false;

  private progress = new Map<string, Progress>();   // 파일마다 어디까지 셌는지

  constructor() {
    this.projectsDir = path.join(os.homedir(), '.claude', 'projects');
  }

  /** 오늘 전체 토큰 사용량. 자정을 넘기면 다시 셀 때까지 0 — 어제 숫자를 오늘 것처럼 보여 주지 않는다 */
  todayUsage(): TokenUsage {
    return this.day === startOfToday() ? this.today : EMPTY_USAGE;
  }

  /** 특정 세션의 토큰 사용량 (그 세션이 부른 서브에이전트가 쓴 것까지) */
  usageForSession(sessionId: string): TokenUsage {
    return this.sessions.get(sessionId)?.tokens ?? EMPTY_USAGE;
  }

  /** 세션의 모델명 (마지막 답에 적힌 것) */
  modelForSession(sessionId: string): string | null {
    return this.sessions.get(sessionId)?.model ?? null;
  }

  /** 2초마다 불린다. 30초가 지났거나, 날짜가 바뀌었거나, 처음 보는 세션이 있으면 다시 센다. */
  refresh(sessionIds: string[]): void {
    const startOfDay = startOfToday();
    const due = Math.abs(Date.now() - this.countedAt) >= 30000   // abs: 시계가 뒤로 맞춰져도 멈춰 있지 않게
      || this.day !== startOfDay || sessionIds.some((id) => !this.sessions.has(id));
    if (!due || this.counting) return;

    this.counting = true;
    this.count(startOfDay, sessionIds)
      .catch(() => {})
      .finally(() => {
        this.countedAt = Date.now();
        this.counting = false;
      });
  }

  // MARK: - 세기

  private async count(startOfDay: number, sessionIds: string[]): Promise<void> {
    // 오늘 수정된 파일(그 외 파일엔 오늘 기록이 있을 수 없음)과, 펫이 떠 있는 세션의 파일
    const files = (await this.transcripts()).filter((f) => f.modified >= startOfDay || sessionIds.includes(f.session));
    for (const file of files) await this.readOn(file);
    const paths = new Set(files.map((f) => f.path));
    for (const p of this.progress.keys()) {
      if (!paths.has(p)) this.progress.delete(p);   // 지워졌거나 더 볼 일 없는 파일은 잊는다
    }

    this.sessions = new Map(sessionIds.map((id) => {
      const own = files.filter((f) => f.session === id);
      const main = own.find((f) => f.isMain);
      return [id, { tokens: this.total(own), model: (main && this.progress.get(main.path)?.model) ?? null }];
    }));
    this.today = this.total(files, startOfDay);
    this.day = startOfDay;
  }

  /** 파일들에 적힌 답의 합계. 세션 파일 하나가 여러 날에 걸쳐 쌓이므로, "오늘"은 파일이 아니라 답이 적힌 시각으로 가린다. */
  private total(files: Transcript[], since = 0): TokenUsage {
    const answers = new Map<string, Answer>();
    for (const file of files) {
      // 세션을 갈라서 이어 쓰면 같은 답이 두 파일에 있다 — 파일이 달라도 한 번만
      for (const [id, a] of this.progress.get(file.path)?.answers ?? []) addAnswer(answers, id, a);
    }
    const sum = { ...EMPTY_USAGE };
    for (const a of answers.values()) {
      if (a.at < since) continue;
      sum.inputTokens += a.inputTokens;
      sum.outputTokens += a.outputTokens;
      sum.cacheCreationTokens += a.cacheCreationTokens;
      sum.cacheReadTokens += a.cacheReadTokens;
    }
    return sum;
  }

  // MARK: - 읽기

  /** 프로젝트 폴더들 아래의 기록 파일 전부. 서브에이전트의 기록은 세션 폴더 안쪽에 따로 있다 */
  private async transcripts(): Promise<Transcript[]> {
    const found: Transcript[] = [];
    const walk = async (folder: string, session?: string): Promise<void> => {
      for (const entry of await fs.promises.readdir(folder, { withFileTypes: true }).catch(() => [])) {
        const full = path.join(folder, entry.name);
        const owner = session ?? entry.name.split('.')[0];   // <세션>.jsonl 또는 <세션>
        if (entry.isDirectory()) {
          await walk(full, owner);
        } else if (entry.name.endsWith('.jsonl')) {
          const stat = await fs.promises.stat(full).catch(() => null);
          if (stat) found.push({ path: full, session: owner, isMain: session === undefined, size: stat.size, modified: stat.mtimeMs });
        }
      }
    };
    for (const project of await fs.promises.readdir(this.projectsDir).catch(() => [])) {
      await walk(path.join(this.projectsDir, project));
    }
    return found;
  }

  /** 지난번에 센 자리부터 이어서 센다 */
  private async readOn(file: Transcript): Promise<void> {
    let p = this.progress.get(file.path) ?? new Progress();
    if (p.size === file.size && p.modified === file.modified) return;
    const fh = await fs.promises.open(file.path, 'r').catch(() => null);
    if (!fh) return;   // 지금 못 열면 지난번 값 그대로

    try {
      // 이어 적힌 파일은 더 길어지고, 센 부분의 끝 조각이 그대로 있다. 아니면 새로 쓰인 것이니 처음부터 센다
      const check = Buffer.alloc(p.before.length);
      await fh.read(check, 0, check.length, p.read - check.length);
      if (file.size <= p.size || !check.equals(p.before)) p = new Progress();
      this.progress.set(file.path, p);

      // 1MB 씩 읽고 그 사이 이벤트 루프에 양보한다 — 처음에 수백 MB 를 읽을 때도 메인 프로세스를 오래 붙잡지 않는다
      let rest = Buffer.alloc(0);   // 아직 줄이 끝나지 않은 조각 — 다 적히면 다음번에 센다
      for (;;) {
        const buf = Buffer.alloc(rest.length + 1024 * 1024);
        rest.copy(buf);
        const { bytesRead } = await fh.read(buf, rest.length, 1024 * 1024, p.read + rest.length);
        if (bytesRead === 0) break;
        const data = buf.subarray(0, rest.length + bytesRead);
        const done = addLines(data, p);
        p.read += done;
        p.before = Buffer.from(Buffer.concat([p.before, data.subarray(0, done)]).subarray(-1024));
        rest = data.subarray(done);
      }

      p.size = p.read + rest.length;
      p.modified = file.modified;
    } catch {
      // 읽다가 막히면 여기까지만 세고, 다음번에 이어서 읽는다
    } finally {
      await fh.close().catch(() => {});
    }
  }
}

function startOfToday(): number {
  return new Date().setHours(0, 0, 0, 0);
}

/** `data`의 줄들을 세고, 줄이 끝난 데까지의 바이트 수를 돌려준다 */
function addLines(data: Buffer, p: Progress): number {
  let start = 0;
  for (let end = data.indexOf(10); end >= 0; end = data.indexOf(10, start)) {
    const line = data.subarray(start, end);
    // 기록은 거의 대화와 파일 내용이다 — 글자로 먼저 걸러서 토큰이 적힌 줄만 JSON 으로 푼다
    if (line.includes('"usage"')) addLine(line, p);
    start = end + 1;
  }
  return start;
}

function addLine(line: Buffer, p: Progress): void {
  let json: any;
  try {
    json = JSON.parse(line.toString('utf8'));
  } catch {
    return;   // 깨진 줄은 건너뜀
  }
  const message = json?.message;
  const usage = message?.usage;
  if (!usage) return;
  if (typeof message.model === 'string') p.model = message.model;

  // 답에 번호가 없으면(클로드 대신 다른 서버를 쓸 때) 줄 번호(uuid)로 — 그때는 줄마다 센다
  const id = message.id || json.uuid;
  if (typeof id !== 'string') return;
  addAnswer(p.answers, id, {
    inputTokens: usage.input_tokens || 0,
    outputTokens: usage.output_tokens || 0,
    cacheCreationTokens: usage.cache_creation_input_tokens || 0,
    cacheReadTokens: usage.cache_read_input_tokens || 0,
    at: Date.parse(json.timestamp) || 0,   // UTC↔로컬은 절대시각 비교라 안전
  });
}

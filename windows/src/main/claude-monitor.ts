/**
 * ClaudeMonitor.swift 포팅
 *
 * %TEMP%\claudepet-*.json 파일을 스캔해 세션 상태를 추적한다.
 * Hook 스크립트가 이 파일들을 작성한다.
 */

import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

export type ClaudeStatus = 'notRunning' | 'idle' | 'working' | 'waitingForPermission';

export interface SessionInfo {
  sessionId: string;
  status: ClaudeStatus;
  cwd: string;
  tool: string;
  timestamp: number;
}

// Stale timeout — 비정상 종료된 세션 정리용.
// 정상 exit 시엔 SessionEnd hook 이 즉시 temp 파일을 지우므로 이 값과 무관.
// 강제 종료 / 크래시 / PC 종료 등 비정상 케이스만 이 timeout 으로 정리.
// 맥 버전(ClaudeMonitor.swift)과 동일하게 2시간으로 맞춤.
const STALE_TIMEOUT_SEC = 7200; // 2시간

// Desktop 감지(PowerShell) 최소 간격. PowerShell 은 한 번 띄우는 데 0.5~2초씩 걸려서,
// 2초마다 새로 띄우면 느린 PC 에선 앞의 것이 끝나기 전에 다음 것이 떠 계속 쌓이고 CPU 를 잡아먹는다.
const DESKTOP_CHECK_INTERVAL_MS = 10_000;

export class ClaudeMonitor {
  private tmpDir: string;
  private desktopRunning = false;
  private desktopCheckedAt = 0;
  private desktopChecking = false;

  /** 세션별 직전 상태. SubagentStop 은 상태를 바꾸지 않고 이 값을 잇는다. */
  private lastStatus = new Map<string, ClaudeStatus>();

  constructor() {
    this.tmpDir = os.tmpdir();
  }

  /** 현재 살아있는 세션 목록 반환 */
  checkSessions(): SessionInfo[] {
    const sessions: SessionInfo[] = [];

    let files: fs.Dirent[];
    try {
      files = fs.readdirSync(this.tmpDir, { withFileTypes: true })
        .filter(f => f.isFile() && f.name.startsWith('claudepet-') && f.name.endsWith('.json'));
    } catch {
      return sessions;
    }

    const now = Math.floor(Date.now() / 1000);
    const onDisk = new Set<string>(); // 상태 파일이 남아 있는 세션 (훅이 쓰는 중이라 못 읽은 파일도 포함)

    for (const dirent of files) {
      const file = dirent.name;
      const fileId = file.slice('claudepet-'.length, -'.json'.length);
      onDisk.add(fileId);

      const filePath = path.join(this.tmpDir, file);
      let data: any;
      try {
        let content = fs.readFileSync(filePath, 'utf8');
        // PowerShell 5.x 의 Out-File -Encoding utf8 은 BOM 을 붙임 → 제거
        if (content.charCodeAt(0) === 0xFEFF) {
          content = content.slice(1);
        }
        data = JSON.parse(content);
      } catch {
        continue;
      }

      const event: string = data.status || '';
      const sessionId: string = data.session_id || '';
      const ts: number = data.ts || 0;
      if (!sessionId || !ts) continue;

      // session_id 추출 실패한 케이스는 무시 + 정리
      if (sessionId === 'unknown') {
        try {
          fs.unlinkSync(filePath);
        } catch {}
        continue;
      }

      // 오래된 파일 정리 (Claude Code 가 SessionEnd 안 보내고 죽은 경우)
      if (now - ts > STALE_TIMEOUT_SEC) {
        try {
          fs.unlinkSync(filePath);
        } catch {}
        onDisk.delete(fileId);
        continue;
      }

      const cwd: string = data.cwd || '';
      const tool: string = data.tool || 'none';

      let status: ClaudeStatus;
      switch (event) {
        case 'UserPromptSubmit':
        case 'PreToolUse':
        case 'PostToolUse':
          status = 'working';
          break;
        case 'SubagentStop':
          // 하위 작업 하나가 끝났을 뿐이라 상태를 바꾸지 않는다. 답을 마친 Stop 뒤에 늦게 오면 끝난 세션이
          // '작업 중'으로 되돌아가 작업시간까지 계속 쌓였다. (맥 버전 ClaudeMonitor.swift 와 같은 규칙)
          // 직전 상태를 모르면(앱을 막 켠 때) 쉬는 중으로 본다.
          status = this.lastStatus.get(sessionId) ?? 'idle';
          break;
        case 'Stop':
          status = 'idle';
          break;
        case 'PermissionRequest':
          status = 'waitingForPermission';
          break;
        case 'SessionStart':
          status = 'idle';
          break;
        default:
          status = 'idle';
          break;
      }

      this.lastStatus.set(sessionId, status);
      sessions.push({ sessionId, status, cwd, tool, timestamp: ts });
    }

    // 상태 파일이 사라진 세션은 잊는다
    for (const id of this.lastStatus.keys()) {
      if (!onDisk.has(id)) this.lastStatus.delete(id);
    }

    return sessions;
  }

  /** Claude Desktop 실행 여부 — 10초에 한 번만, 겹치지 않게 확인하고 그 사이엔 마지막 결과를 돌려준다 */
  async isDesktopRunning(): Promise<boolean> {
    if (this.desktopChecking || Date.now() - this.desktopCheckedAt < DESKTOP_CHECK_INTERVAL_MS) {
      return this.desktopRunning;
    }
    this.desktopChecking = true;
    try {
      this.desktopRunning = await this.queryDesktopProcess();
    } finally {
      this.desktopCheckedAt = Date.now();
      this.desktopChecking = false;
    }
    return this.desktopRunning;
  }

  /**
   * Claude Desktop 프로세스가 실행 중인지 PowerShell 로 확인.
   *
   * 주의: Windows 에선 Claude Code CLI 도 `claude.exe` 라는 이름으로 떠있다.
   * 따라서 단순 프로세스 이름 매칭만으론 구분이 안 된다.
   *
   * 해결: PowerShell 로 ExecutablePath 까지 가져와서, 경로에
   * "AnthropicClaude" (Desktop 설치 경로) 가 포함된 프로세스만 카운트.
   *
   *   - Claude Code CLI:  C:\Users\...\npm\node_modules\@anthropic-ai\claude-code\...
   *   - Claude Desktop:   C:\Users\...\AppData\Local\AnthropicClaude\Claude.exe (또는 Program Files)
   */
  private queryDesktopProcess(): Promise<boolean> {
    return new Promise((resolve) => {
      const { execFile } = require('child_process');
      const ps = `Get-CimInstance Win32_Process -Filter "name='claude.exe'" | ` +
                 `Where-Object { $_.ExecutablePath -like '*AnthropicClaude*' -or $_.ExecutablePath -like '*Anthropic Claude*' } | ` +
                 `Select-Object -First 1 -ExpandProperty ProcessId`;
      execFile(
        'powershell',
        ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', ps],
        { windowsHide: true, timeout: 15_000 }, // 멈춘 PowerShell 이 감지를 영영 막지 않게
        (err: any, stdout: string) => {
          if (err) {
            resolve(false);
            return;
          }
          const trimmed = (stdout || '').trim();
          resolve(/^\d+/.test(trimmed));
        }
      );
    });
  }
}

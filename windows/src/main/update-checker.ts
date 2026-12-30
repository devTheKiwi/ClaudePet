/**
 * UpdateChecker.swift 포팅
 *
 * GitHub Releases API 로 새 버전 체크.
 * Windows 에선 자동 업데이트 대신 GitHub Releases 페이지로 이동.
 */

import { app, shell } from 'electron';
import * as S from './strings';

const REPO_API = 'https://api.github.com/repos/devTheKiwi/ClaudePet/releases/latest';
const RELEASES_PAGE = 'https://github.com/devTheKiwi/ClaudePet/releases/latest';

export class UpdateChecker {
  /** package.json version 을 그대로 사용 — 하드코딩하면 릴리스 때 빼먹기 쉬움 (v2.8.0 이 2.7.0 으로 남아 업데이트 알림이 안 꺼졌음) */
  public readonly currentVersion = app.getVersion();
  public latestVersion: string | null = null;
  public updateAvailable = false;
  public onResult: ((message: string) => void) | null = null;

  checkOnLaunch(): void {
    setTimeout(() => this.check(true), 5000);
  }

  private lastCheckAt = 0;
  /** 말풍선으로 마지막에 알린 새 버전과 그때 */
  private told: { version: string; at: number } | null = null;

  /**
   * 주기적/이벤트 재확인 — 새 버전일 때만 알림. 30분 쿨다운(깨어남·포커스 연타로 API 도배 방지)
   * remindAfterMs: 이미 알린 버전은 이만큼 지나야 또 말한다 (자주 확인해도 같은 말을 자주 하지 않게)
   */
  checkPeriodic(remindAfterMs = 0): void {
    const now = Date.now();
    if (now - this.lastCheckAt < 30 * 60 * 1000) return;
    this.lastCheckAt = now;
    this.check(false, remindAfterMs);
  }

  private async check(announceWhenCurrent: boolean, remindAfterMs = 0): Promise<void> {
    try {
      const res = await fetch(REPO_API, {
        headers: { 'User-Agent': 'ClaudePet-Windows' },
      });
      if (!res.ok) {
        if (announceWhenCurrent) this.onResult?.(S.updateFailed);
        return;
      }
      const json = (await res.json()) as { tag_name?: string };
      const tag = json.tag_name;
      if (!tag) {
        if (announceWhenCurrent) this.onResult?.(S.updateFailed);
        return;
      }
      const latest = tag.replace(/^v/, '');
      this.latestVersion = latest;

      if (this.isNewer(latest, this.currentVersion)) {
        this.updateAvailable = true;
        if (this.told?.version === latest && Date.now() - this.told.at < remindAfterMs) return;
        this.told = { version: latest, at: Date.now() };
        this.onResult?.(S.updateAvailable(latest));
      } else {
        this.updateAvailable = false;
        if (announceWhenCurrent) this.onResult?.(S.updateLatest(this.currentVersion));
      }
    } catch {
      if (announceWhenCurrent) this.onResult?.(S.updateFailed);
    }
  }

  private isNewer(latest: string, current: string): boolean {
    const l = latest.split('.').map((s) => parseInt(s, 10) || 0);
    const c = current.split('.').map((s) => parseInt(s, 10) || 0);
    const len = Math.max(l.length, c.length);
    for (let i = 0; i < len; i++) {
      const lv = l[i] ?? 0;
      const cv = c[i] ?? 0;
      if (lv > cv) return true;
      if (lv < cv) return false;
    }
    return false;
  }

  /** Releases 페이지 열기 */
  runUpdate(): void {
    shell.openExternal(RELEASES_PAGE);
  }
}

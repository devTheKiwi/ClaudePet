/**
 * 연말 선물과 새해 복주머니 (2026 → 2027) — NewYear.swift 의 Surprise · NewYearParty · GiftWindow, Show.swift 의 NewYearShow 포팅.
 *
 * 펫 머리 위에 연말에는 선물 상자가, 새해에는 복주머니가 뜬다. 누를 때까지 따라다니고, 한 번 누르면 다시는 안 뜬다.
 * 누르면 펫들이 땅속으로 쏙 들어가고 화면 전체에 장면이 펼쳐진다. 열어 본 다음에는 메뉴의 "다시 보기"로 또 볼 수 있다.
 *
 * - 연말 선물: 상자를 이고 있던 펫이 커다랗게 튀어나와 불꽃놀이 속에서 뛰고 윙크한다 (renderer/newyear.ts)
 * - 새해 복주머니: 펫들 뒤로 새해 첫 해가 떠오른다 (renderer/sunrise.ts)
 */

import { BrowserWindow, ipcMain, screen, BrowserWindowConstructorOptions } from 'electron';
import * as path from 'path';
import type { PetWindow } from './pet-window';
import type { BubbleWindow, PetSkin } from './bubble-window';
import type { UserSettings } from './time-tracker';
import type { WinterHat } from './winter-hat';
import { log } from './logger';
import * as S from './strings';

/** App 의 세션 가운데 여기서 쓰는 것만 */
export interface PartyPet {
  petWindow: PetWindow;
  bubble: BubbleWindow;
  colorIndex: number;
  petMode: 'code' | 'desktop';
  winterHat: WinterHat;
  sessionStart: number;
}

/** 철에 맞춰 펫 머리 위에 뜨는 것 */
type Surprise = 'gift' | 'sunrise';

/** 연말 선물 상자는 여기까지. "올 한 해 수고 많았어"는 올해 안에만 맞는 인사라, 새해가 되는 순간 복주머니로 바뀐다 */
const NEW_YEAR = new Date(2027, 0, 1).getTime();
/** 새해 복주머니는 여기까지. 1월 1일부터 일주일(7일까지)만 두고, 지나면 다시 보기까지 치운다 */
const SUNRISE_END = new Date(2027, 0, 8).getTime();

function surpriseNow(): Surprise | null {
  const now = Date.now();
  return now < NEW_YEAR ? 'gift' : now < SUNRISE_END ? 'sunrise' : null;
}

const OPENED = { gift: 'giftOpened', sunrise: 'sunriseOpened' } as const;   // 설정에 적어 두는 이름
const WORDS = {
  gift: { greeting: S.yearEndGreeting, wish: S.yearEndWish, replay: S.menuGiftReplay },
  sunrise: { greeting: S.newYearGreeting, wish: S.newYearWish, replay: S.menuSunriseReplay },
};
const FRIENDS = 4;

const GIFT_WIDTH = 84;
const GIFT_HEIGHT = 80;
const BOX_FLOOR = 5;   // 상자 창 바닥에서 상자 바닥까지 (renderer/gift.ts 와 같은 값)
const SINK = 6;        // 상자가 펫 창 위쪽 빈자리로 내려앉는 만큼

export class NewYearParty {
  private readonly launchedAt = Date.now();
  private gift: GiftWindow | null = null;
  private holder: PetWindow | null = null;   // 상자를 이고 있는 펫
  private show: ShowWindow | null = null;
  private pets: PartyPet[] = [];

  constructor(private readonly settings: UserSettings) {
    ipcMain.on('newyear:open', (event) => {
      if (this.gift?.owns(event.sender.id)) this.open();
    });
  }

  /** 열어 본 다음부터 철이 지날 때까지 메뉴에 둘 "다시 보기". 둘 때가 아니면 null */
  replayLabel(): string | null {
    const surprise = surpriseNow();
    return surprise && this.settings[OPENED[surprise]] ? WORDS[surprise].replay : null;
  }

  /** 말풍선 위치와 같은 15fps 타이머에서 부른다 */
  tick(sessions: Iterable<PartyPet>): void {
    if (this.show) return;   // 상자는 장면이 이어받는다
    const surprise = surpriseNow();
    if (!surprise || this.settings[OPENED[surprise]]) {
      this.dropGift();
      return;
    }
    if (Date.now() - this.launchedAt < 5000) return;   // 첫인사가 끝난 다음에

    // 이고 있던 펫이 떠나면 가장 오래된 펫이 이어받는다
    this.pets = Array.from(sessions);
    const visible = onScreen(this.pets);
    const pet = visible.find((p) => p.petWindow === this.holder) ?? visible[0];
    if (!pet) {
      this.dropGift();
      return;
    }
    this.holder = pet.petWindow;
    if (this.gift?.surprise !== surprise) this.dropGift();   // 새해가 되는 순간 상자가 복주머니로 바뀐다
    this.gift ??= new GiftWindow(surprise);
    this.gift.follow(pet.petWindow.getCenter(), pet.bubble.isVisible() ? pet.bubble.window.getBounds().y : null, this.settings.skin);
  }

  private open(): void {
    if (this.show || !this.gift) return;
    const { surprise } = this.gift;
    this.start(surprise, this.pets, this.gift.boxPoint(), () => {
      this.settings[OPENED[surprise]] = true;
      this.dropGift();   // 장면 속 상자가 보인 다음에 치워야 깜빡이지 않는다
    });
  }

  /** 메뉴의 "다시 보기". 우클릭한 펫이 주인공이고, 트레이에서 누르면 가장 오래된 펫이 주인공이다 */
  replay(sessions: Iterable<PartyPet>, hero?: PetWindow): void {
    const surprise = surpriseNow();
    if (this.show || !surprise || !this.settings[OPENED[surprise]]) return;
    const pets = Array.from(sessions);
    this.holder = hero ?? onScreen(pets)[0]?.petWindow ?? null;
    const { workArea } = screen.getPrimaryDisplay();
    const over = this.holder?.getCenter() ?? { x: workArea.x + workArea.width / 2, y: workArea.y + workArea.height - 60 };
    this.start(surprise, pets, { x: over.x, y: over.y + SINK - BOX_FLOOR });
  }

  private start(surprise: Surprise, pets: PartyPet[], giftAt: { x: number; y: number }, onShown?: () => void): void {
    const hidden = onScreen(pets).map((p) => p.petWindow);
    const { greeting, wish } = WORDS[surprise];
    const request = { surprise, greeting, wish, cast: this.cast(pets).map((guest) => ({ ...guest, skin: this.settings.skin })) };
    this.show = new ShowWindow(giftAt, request, {
      shown: () => {
        onShown?.();
        hidden.forEach((pet) => pet.playStage('exit'));
      },
      ended: (wasShown) => {
        this.show = null;
        if (wasShown) hidden.forEach((pet) => pet.playStage('enter'));
      },
    });
  }

  /** 주인공(상자를 이고 있던 펫) 다음에 지금 떠 있는 펫들, 모자라면 다른 색 친구들로 채운다 */
  private cast(pets: PartyPet[]): { color: number; mode: 'code' | 'desktop'; hat: WinterHat }[] {
    const hero = pets.filter((p) => p.petWindow === this.holder);
    const others = pets.filter((p) => p.petWindow !== this.holder).sort((a, b) => a.sessionStart - b.sessionStart);
    const cast = [...hero, ...others.slice(0, FRIENDS)].map((p) => ({ color: p.colorIndex, mode: p.petMode, hat: p.winterHat }));
    if (cast.length === 0) cast.push({ color: 0, mode: 'code', hat: 'santa' });
    for (const color of [1, 2, 3, 4, 5, 0]) {
      if (cast.length > FRIENDS) break;
      if (cast.some((guest) => guest.color === color)) continue;
      cast.push({ color, mode: 'code', hat: cast[cast.length - 1].hat === 'santa' ? 'earmuffs' : 'santa' });
    }
    return cast;
  }

  private dropGift(): void {
    this.gift?.destroy();
    this.gift = null;
  }

  destroy(): void {
    this.dropGift();
    this.show?.destroy();
  }
}

/** 화면에 떠 있는 펫, 오래된 순서로 */
function onScreen(pets: PartyPet[]): PartyPet[] {
  return pets
    .filter(({ petWindow: { window } }) => !window.isDestroyed() && window.isVisible())
    .sort((a, b) => a.sessionStart - b.sessionStart);
}

function overlay(options: BrowserWindowConstructorOptions): BrowserWindow {
  const window = new BrowserWindow({
    transparent: true,
    frame: false,
    resizable: false,
    movable: false,
    minimizable: false,
    maximizable: false,
    skipTaskbar: true,
    alwaysOnTop: true,
    hasShadow: false,
    focusable: false,   // 눌러도 지금 쓰던 앱의 포커스를 뺏지 않는다
    show: false,
    webPreferences: {
      preload: path.join(__dirname, '..', 'preload', 'newyear-preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      backgroundThrottling: false,
    },
    ...options,
  });
  window.setAlwaysOnTop(true, 'screen-saver');
  window.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
  return window;
}

/** 펫 머리 위에 떠 있는 상자(복주머니) + "눌러 봐!" 말풍선 */
class GiftWindow {
  private readonly window = overlay({ width: GIFT_WIDTH, height: GIFT_HEIGHT });
  private ready = false;
  private skin: PetSkin | null = null;
  private lift: number | null = null;   // 펫 창 위쪽에서 상자 창 바닥까지 높이
  private spot = { x: 0, y: 0 };

  constructor(readonly surprise: Surprise) {
    this.window.loadFile(path.join(__dirname, '..', 'renderer', 'gift.html'));
    this.window.webContents.on('did-finish-load', () => { this.ready = true; });
  }

  owns(webContentsId: number): boolean {
    return !this.window.isDestroyed() && this.window.webContents.id === webContentsId;
  }

  /** 상자 바닥 가운데 (화면 좌표) */
  boxPoint(): { x: number; y: number } {
    return { x: this.spot.x + GIFT_WIDTH / 2, y: this.spot.y + GIFT_HEIGHT - BOX_FLOOR };
  }

  /** 펫 머리 위로. 말풍선이 떠 있으면 그 위로 비켜 올라간다 */
  follow(pet: { x: number; y: number }, bubbleTop: number | null, skin: PetSkin): void {
    if (!this.ready || this.window.isDestroyed()) return;
    if (this.skin !== skin) {
      this.skin = skin;
      this.window.webContents.send('newyear:look', { surprise: this.surprise, label: S.giftLabel, skin });
    }
    const target = Math.max(-SINK, bubbleTop === null ? -SINK : pet.y - bubbleTop);
    this.lift = this.lift === null ? target : this.lift + (target - this.lift) * 0.35;

    const { workArea } = screen.getPrimaryDisplay();
    const x = Math.round(Math.min(Math.max(pet.x - GIFT_WIDTH / 2, workArea.x), workArea.x + workArea.width - GIFT_WIDTH));
    const y = Math.round(Math.max(workArea.y, pet.y - this.lift - GIFT_HEIGHT));
    if (x !== this.spot.x || y !== this.spot.y) {
      this.spot = { x, y };
      this.window.setBounds({ x, y, width: GIFT_WIDTH, height: GIFT_HEIGHT });
    }
    if (!this.window.isVisible()) this.window.showInactive();
  }

  destroy(): void {
    if (!this.window.isDestroyed()) this.window.destroy();
  }
}

/**
 * 화면을 덮는 투명한 창 하나. 클릭은 아래로 통과하고 포커스도 안 뺏는다. 장면이 끝나면 스스로 닫힌다.
 * 바탕화면 펫처럼 작업표시줄 바로 위까지만 덮는다 — 큰 펫이 작업표시줄 뒤에서 쏙 나오고, 발이 가려지지 않는다.
 */
class ShowWindow {
  private readonly window: BrowserWindow;
  private shown = false;
  private ended = false;
  private watchdog: NodeJS.Timeout;

  constructor(
    giftAt: { x: number; y: number },
    request: object,
    private readonly on: { shown: () => void; ended: (wasShown: boolean) => void },
  ) {
    const { workArea, bounds } = screen.getDisplayNearestPoint({ x: Math.round(giftAt.x), y: Math.round(giftAt.y) });
    // 모니터와 크기가 똑같은 창은 Windows 가 전체 화면 앱으로 다룬다. 작업표시줄을 숨겨 둔 PC 에서도 1px 은 남긴다
    const height = Math.min(workArea.height, bounds.height - 1);
    const y = workArea.y + workArea.height - height;
    this.window = overlay({ x: workArea.x, y, width: workArea.width, height });
    this.window.setIgnoreMouseEvents(true);
    // 장면이 멈추거나 아예 안 떠도 창이 화면을 덮은 채 남지 않게
    this.watchdog = setTimeout(() => this.finish('no picture in 8 s'), 8000);

    const { webContents } = this.window;
    webContents.on('render-process-gone', (_e, details) => this.finish(`renderer gone: ${details.reason}`));
    webContents.on('did-finish-load', () => {
      webContents.send('newyear:request', { ...request, gift: { x: giftAt.x - workArea.x, y: giftAt.y - y } });
    });
    webContents.ipc.once('newyear:ready', () => {
      this.window.showInactive();
      this.window.moveTop();
      webContents.send('newyear:go');
    });
    webContents.ipc.once('newyear:shown', () => {
      if (this.ended) return;
      this.shown = true;
      clearTimeout(this.watchdog);
      this.watchdog = setTimeout(() => this.finish('did not end by itself'), 10_000);
      this.on.shown();
    });
    webContents.ipc.once('newyear:done', () => this.finish());
    this.window.loadFile(path.join(__dirname, '..', 'renderer', 'newyear.html'));
  }

  private finish(problem?: string): void {
    if (this.ended) return;
    this.ended = true;
    if (problem) log.error('newyear show:', problem);
    clearTimeout(this.watchdog);
    this.destroy();
    this.on.ended(this.shown);
  }

  destroy(): void {
    clearTimeout(this.watchdog);
    if (!this.window.isDestroyed()) this.window.destroy();
  }
}

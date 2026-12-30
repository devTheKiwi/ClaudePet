/**
 * 연말 선물·새해 복주머니에 나오는 그림과 메인 프로세스로 가는 다리 — GiftArt(NewYear.swift · Sunrise.swift) 포팅.
 * 펫 머리 위 상자(gift.ts)와 화면 전체 장면(newyear.ts · sunrise.ts)이 같이 쓴다. 단위는 펫 그림 한 칸, 아래로 갈수록 +.
 */

import type { PetLook } from './pet.js';
import type { PetSkin } from './bubble-art.js';

/** 철에 맞춰 뜨는 것: 연말 선물 상자, 새해 복주머니 */
export type Surprise = 'gift' | 'sunrise';

export interface GiftLook {
  surprise: Surprise;
  label: string;
  skin: PetSkin;
}

export interface ShowRequest {
  surprise: Surprise;
  cast: PetLook[];                  // 첫 번째가 주인공
  gift: { x: number; y: number };   // 상자 바닥 가운데 (장면 창 기준)
  greeting: string;
  wish: string;
}

declare global {
  interface Window {
    newYearBridge: {
      // 펫 머리 위 상자
      onLook: (cb: (look: GiftLook) => void) => void;
      open: () => void;
      // 화면 전체 장면
      onRequest: (cb: (request: ShowRequest) => void) => void;
      ready: () => void;
      onGo: (cb: () => void) => void;
      shown: () => void;
      done: () => void;
    };
  }
}

export const BOX_SCALE = 1.15;
export const LID_Y = 17;   // 상자 바닥에서 뚜껑이 얹히는 자리까지

type Ctx = CanvasRenderingContext2D;

function fill(ctx: Ctx, color: string, x: number, y: number, w: number, h: number, r = 0): void {
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, r);
  ctx.fill();
}

/** 몸통. (0, 0) 이 바닥 가운데 */
export function drawBox(ctx: Ctx): void {
  fill(ctx, '#d0283a', -12.5, -17, 25, 17, 3);
  fill(ctx, '#ae1a2c', 4.5, -17, 8, 17, 3);
  fill(ctx, '#ffd25a', -3, -17, 6, 17);
  fill(ctx, '#f0b532', 1, -17, 2, 17);
}

/** 뚜껑과 리본. (0, 0) 이 뚜껑이 얹히는 자리(몸통 위 가운데) */
export function drawLid(ctx: Ctx): void {
  fill(ctx, '#e63a4b', -14.5, -6, 29, 8, 2.6);
  fill(ctx, '#ffd25a', -3.2, -6, 6.4, 8);
  for (const side of [-1, 1]) {
    ctx.fillStyle = side < 0 ? '#ffd25a' : '#f6bf3e';
    ctx.beginPath();
    ctx.moveTo(0, -6);
    ctx.bezierCurveTo(side * 3, -15, side * 13, -15, side * 10.5, -8.6);
    ctx.bezierCurveTo(side * 9, -5.4, side * 4, -5.6, 0, -6);
    ctx.fill();
  }
  ctx.fillStyle = '#e8a91f';
  ctx.beginPath();
  ctx.arc(0, -7, 2.6, 0, Math.PI * 2);
  ctx.fill();
}

/** 윙크할 때 뿅 나오는 하트. (0, 0) 이 가운데 */
export function drawHeart(ctx: Ctx): void {
  ctx.fillStyle = '#ff5c78';
  ctx.beginPath();
  ctx.moveTo(0, 5.6);
  ctx.bezierCurveTo(2.6, 3.2, 6.6, 1.2, 6.6, -1.9);
  ctx.bezierCurveTo(6.6, -6.2, 1.5, -6.8, 0, -2.9);
  ctx.bezierCurveTo(-1.5, -6.8, -6.6, -6.2, -6.6, -1.9);
  ctx.bezierCurveTo(-6.6, 1.2, -2.6, 3.2, 0, 5.6);
  ctx.fill();
  ctx.fillStyle = 'rgba(255, 255, 255, 0.7)';
  ctx.beginPath();
  ctx.ellipse(-3.6, -2.5, 1.1, 1.7, 0.7, 0, Math.PI * 2);
  ctx.fill();
}

// ===== 새해 복주머니 =====

/** 복주머니. (0, 0) 이 바닥 가운데 */
export function drawPouch(ctx: Ctx): void {
  // 주둥이 주름
  ctx.fillStyle = '#b3202f';
  ctx.beginPath();
  ctx.moveTo(-5, -16);
  ctx.bezierCurveTo(-6, -20, -9.5, -21.5, -9.6, -24);
  ctx.bezierCurveTo(-7.6, -26.6, -4.4, -26.4, -3.2, -24.4);
  ctx.bezierCurveTo(-2, -26.8, 2, -26.8, 3.2, -24.4);
  ctx.bezierCurveTo(4.4, -26.4, 7.6, -26.6, 9.6, -24);
  ctx.bezierCurveTo(9.5, -21.5, 6, -20, 5, -16);
  ctx.fill();
  ctx.fillStyle = '#e4485a';
  for (const [x, lean] of [[-6.2, -2.2], [0, 0], [6.2, 2.2]]) {
    ctx.beginPath();
    ctx.moveTo(x * 0.55, -17);
    ctx.bezierCurveTo(x * 0.7 - 1.6, -20, x + lean * 0.4 - 2.5, -22, x + lean * 0.5 - 1.9, -24.3);
    ctx.quadraticCurveTo(x + lean * 0.5, -26, x + lean * 0.5 + 1.9, -24.3);
    ctx.bezierCurveTo(x + lean * 0.4 + 2.5, -22, x * 0.7 + 1.6, -20, x * 0.55, -17);
    ctx.fill();
  }
  // 몸통
  const body = (): void => {
    ctx.beginPath();
    ctx.moveTo(-5.2, -17.5);
    ctx.bezierCurveTo(-9, -14.8, -14.4, -12, -14, -6.6);
    ctx.bezierCurveTo(-13.6, -1.4, -8.5, 0, 0, 0);
    ctx.bezierCurveTo(8.5, 0, 13.6, -1.4, 14, -6.6);
    ctx.bezierCurveTo(14.4, -12, 9, -14.8, 5.2, -17.5);
    ctx.closePath();
  };
  ctx.fillStyle = '#c42537';
  body();
  ctx.fill();
  ctx.save();
  body();
  ctx.clip();
  ctx.fillStyle = '#dd3b4c';
  ctx.beginPath();
  ctx.ellipse(-3, -9.5, 13, 11, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
  // 금빛 무늬: 작은 해
  ctx.fillStyle = '#ffd25a';
  ctx.beginPath();
  ctx.arc(0, -7.6, 2.7, 0, Math.PI * 2);
  ctx.fill();
  for (let i = 0; i < 8; i++) {
    ctx.save();
    ctx.translate(0, -7.6);
    ctx.rotate((i * Math.PI) / 4);
    fill(ctx, '#ffd25a', -0.65, -5.6, 1.3, 2, 0.6);
    ctx.restore();
  }
  // 끈과 술
  for (const side of [-1, 1]) {
    ctx.strokeStyle = '#f0b532';
    ctx.lineWidth = 1.3;
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(side * 1.5, -17.4);
    ctx.bezierCurveTo(side * 8, -20.5, side * 11.5, -17, side * 9.6, -12.6);
    ctx.stroke();
    fill(ctx, '#ffd25a', side * 9.6 - 1.5, -13, 3, 4.6, 1.1);
  }
  fill(ctx, '#ffd25a', -6.4, -18.9, 12.8, 3.3, 1.6);
  fill(ctx, '#e8a91f', -1.9, -19.4, 3.8, 4.3, 1.7);
}

/** 쏟아지는 복: 엽전. (0, 0) 이 가운데 */
export function drawCoin(ctx: Ctx): void {
  ctx.beginPath();
  ctx.arc(0, 0, 7, 0, Math.PI * 2);
  ctx.rect(2.3, -2.3, -4.6, 4.6);   // 가운데 네모 구멍
  ctx.fillStyle = '#f2b632';
  ctx.fill('evenodd');
  ctx.strokeStyle = '#c98a16';
  ctx.lineWidth = 1.1;
  ctx.beginPath();
  ctx.arc(0, 0, 5.7, 0, Math.PI * 2);
  ctx.stroke();
  ctx.strokeRect(-2.3, -2.3, 4.6, 4.6);
}

/** 쏟아지는 복: 네잎클로버. (0, 0) 이 가운데 */
export function drawClover(ctx: Ctx): void {
  ctx.strokeStyle = '#3f9a55';
  ctx.lineWidth = 1.5;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(0, 1);
  ctx.quadraticCurveTo(1.2, 6, 4, 9);
  ctx.stroke();
  for (let i = 0; i < 4; i++) {
    ctx.save();
    ctx.rotate((i * Math.PI) / 2 + Math.PI / 4);
    ctx.fillStyle = i % 2 ? '#58bd6c' : '#6bcf7d';
    ctx.beginPath();
    ctx.moveTo(0, 0);
    ctx.bezierCurveTo(-5.6, -2.6, -4.8, -8.6, -1.9, -8.3);
    ctx.quadraticCurveTo(-0.5, -8.1, 0, -6.8);
    ctx.quadraticCurveTo(0.5, -8.1, 1.9, -8.3);
    ctx.bezierCurveTo(4.8, -8.6, 5.6, -2.6, 0, 0);
    ctx.fill();
    ctx.restore();
  }
}

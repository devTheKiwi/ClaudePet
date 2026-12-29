/**
 * 연말 선물의 상자·하트 그림과 메인 프로세스로 가는 다리 — NewYear.swift 의 GiftArt 포팅.
 * 펫 머리 위 상자(gift.ts)와 화면 전체 장면(newyear.ts)이 같이 쓴다. 단위는 펫 그림 한 칸, 아래로 갈수록 +.
 */

import type { PetLook } from './pet.js';
import type { PetSkin } from './bubble-art.js';

export interface GiftLook {
  label: string;
  skin: PetSkin;
}

export interface ShowRequest {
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

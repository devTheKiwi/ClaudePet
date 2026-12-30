/**
 * 화면 전체 장면들(연말 선물 newyear.ts, 새해 해돋이 sunrise.ts)이 같이 쓰는 것 — Show.swift 포팅.
 *
 * 화면을 덮는 투명한 창에 캔버스 두 장을 겹친다: 아래 #light 에 하늘과 빛, 위 #scene 에 나머지.
 * 큰 펫은 새로 그리지 않고 바탕화면 펫 그림(pet.ts)을 그대로 크게 그린다.
 * 장면은 시각 t 로만 정해지고 난수도 씨앗이 고정이라, 맥과 같은 자리에 같은 것이 나온다.
 */

import type { ShowRequest } from './newyear-art.js';

export type Ctx = CanvasRenderingContext2D;

export const TURN = Math.PI * 2;
export const clamp = (x: number, low = 0, high = 1): number => Math.min(high, Math.max(low, x));
export const lerp = (a: number, b: number, k: number): number => a + (b - a) * k;
/** 0 → 1 로 가면서 살짝 넘쳤다 제자리 */
export const pop = (k: number): number => 1 + 2.7 * (k - 1) ** 3 + 1.7 * (k - 1) ** 2;
/** 뛰던 주인공의 발이 n 번째로 땅에 닿는 때. 짝수 번째가 크게 뛰었다 내려오는 순간이다 */
export const landing = (n: number): number => (n * Math.PI) / 0.4 / 15;

/** 씨앗이 고정된 난수. 맥과 같은 순서로 뽑아야 같은 자리에 놓인다 */
export function dice(seed: number): (low?: number, high?: number) => number {
  return (low = 0, high = 1) => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return low + (high - low) * (seed / 4294967296);
  };
}

export function circle(ctx: Ctx, color: string, x: number, y: number, rx: number, ry = rx): void {
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.ellipse(x, y, rx, ry, 0, 0, TURN);
  ctx.fill();
}

export const FONT = '-apple-system, "Segoe UI", "Malgun Gothic", system-ui, sans-serif';

interface Letter { edge: HTMLCanvasElement; face: HTMLCanvasElement; x: number; left: number; top: number; w: number; h: number }
export interface Line { letters: Letter[]; size: number; step: number }

export abstract class Show {
  /** 장면 길이 (초) */
  abstract readonly length: number;
  /** "애니메이션 효과"를 끈 사람에게 움직이는 장면 대신 stillEach 초씩 보여 줄 순간들 */
  abstract readonly stills: number[];
  abstract readonly stillEach: number;

  protected readonly ctx: Ctx;
  protected readonly pixels: number;
  /** 주인공 그림 한 칸의 크기. 화면 높이의 43% 가 되게 */
  protected readonly petUnit: number;

  constructor(protected readonly request: ShowRequest, protected readonly w: number, protected readonly h: number, lightCanvas: HTMLCanvasElement, sceneCanvas: HTMLCanvasElement) {
    // 4K 화면에서도 버벅이지 않게 그리는 픽셀 수를 묶는다
    this.pixels = Math.min(window.devicePixelRatio || 1, Math.sqrt(4_200_000 / (w * h)));
    for (const canvas of [lightCanvas, sceneCanvas]) {
      canvas.width = Math.round(w * this.pixels);
      canvas.height = Math.round(h * this.pixels);
    }
    this.ctx = sceneCanvas.getContext('2d')!;
    this.petUnit = Math.min((h * 0.43) / 60, (w * 0.37) / 44);
  }

  abstract draw(t: number): void;

  protected clear(ctx: Ctx): void {
    ctx.setTransform(ctx.canvas.width / this.w, 0, 0, ctx.canvas.height / this.h, 0, 0);
    ctx.globalAlpha = 1;
    ctx.clearRect(0, 0, this.w, this.h);
  }

  // ----- 글자 -----

  /** 한 줄을 한 글자씩 튀어나올 수 있게 따로 찍어 둔다 */
  protected cut(text: string, color: string, edge: string, step: number, base: number): Line {
    const { w } = this;
    this.ctx.font = `900 ${base}px ${FONT}`;
    const size = base * Math.min(1, (w * 0.88) / this.ctx.measureText(text).width);   // 세로 화면에서 긴 영어가 안 잘리게
    const font = `900 ${size}px ${FONT}`;
    this.ctx.font = font;
    const start = w / 2 - this.ctx.measureText(text).width / 2;
    const spots: [string, number][] = [];
    for (let i = 0; i < text.length; i++) {
      if (text[i] === ' ') continue;
      const right = this.ctx.measureText(text.slice(0, i + 1)).width;   // 글자 사이 간격(커닝)까지 맞는 자리
      spots.push([text[i], start + right - this.ctx.measureText(text[i]).width / 2]);
    }
    const letters = spots.map(([letter, x]) => this.write(letter, x, font, color, edge, size));
    return { letters, size, step: step * Math.min(1, 8.2 / letters.length) };   // 글자가 많은 영어도 비슷한 시간에 다 나오게
  }

  /** (left, top) 은 글자 가운데(기준선 위 0.35 글자)에서 그림 왼쪽 위까지 */
  private write(text: string, x: number, font: string, color: string, edgeColor: string, size: number): Letter {
    const edge = size * 0.17;
    this.ctx.font = font;
    const w = this.ctx.measureText(text).width + edge * 2 + size * 0.2;
    const h = size * 1.5 + edge * 2;
    const paint = (draw: (ctx: Ctx) => void): HTMLCanvasElement => {
      const picture = document.createElement('canvas');
      picture.width = Math.ceil(w * this.pixels);
      picture.height = Math.ceil(h * this.pixels);
      const ctx = picture.getContext('2d')!;
      ctx.scale(this.pixels, this.pixels);
      ctx.font = font;
      ctx.textAlign = 'center';
      ctx.lineJoin = 'round';
      ctx.lineWidth = edge;
      ctx.strokeStyle = edgeColor;
      ctx.fillStyle = color;
      draw(ctx);
      return picture;
    };
    const baseline = h / 2 + size * 0.35;
    return {
      edge: paint((ctx) => ctx.strokeText(text, w / 2, baseline)),
      face: paint((ctx) => ctx.fillText(text, w / 2, baseline)),
      x, left: -w / 2, top: -h / 2, w, h,
    };
  }

  /** 글자 가운데가 y 에 오게. from 부터 한 글자씩 튀어나와 wave 만큼 물결치고, goneFrom 부터 한 글자씩 위로 날아간다 */
  protected drawLine(line: Line, y: number, wave: number, t: number, from: number, goneFrom = Infinity): void {
    const { ctx } = this;
    const leaving = 1 - clamp((t - 7.35) / 0.45);
    for (const layer of ['edge', 'face'] as const) {   // 테두리를 먼저 다 깔아야 옆 글자를 파먹지 않는다
      line.letters.forEach((letter, i) => {
        const k = clamp((t - from - i * line.step) / 0.34);
        const gone = clamp((t - goneFrom - i * line.step * 0.3) / 0.22);
        const alpha = clamp(k * 3) * (1 - gone) * leaving;
        if (alpha <= 0.01) return;
        const zoom = Math.max(0.01, pop(k)) * (1 - gone * 0.3);
        ctx.save();
        ctx.globalAlpha = alpha;
        ctx.translate(letter.x, y + Math.sin(t * 5 + i * 0.7) * wave * clamp(t - from - 0.85) - gone * gone * line.size * 0.9);
        ctx.scale(zoom, zoom);
        ctx.drawImage(letter[layer], letter.left, letter.top, letter.w, letter.h);
        ctx.restore();
      });
    }
  }
}

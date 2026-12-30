/**
 * 새해 첫 해돋이 (2027) — Sunrise.swift 의 SunrisePlan · SunriseScene 과 같은 식·같은 숫자.
 *
 * 복주머니에서 나온 빛이 바다 밑으로 들어갔다가 해가 되어 떠오른다.
 * 졸던 펫들이 햇빛에 번쩍 깨어나 꾸벅 인사하고, 하늘에서 복이 쏟아진다.
 */

import { BODY_COLORS, drawBigPet, Face, PetLook } from './pet.js';
import { BOX_SCALE, drawClover, drawCoin, drawPouch, ShowRequest } from './newyear-art.js';
import { circle, clamp, Ctx, dice, FONT, landing, lerp, Line, pop, Show, TURN } from './show.js';

const SINK_AT = 1.15;           // 복주머니에서 나온 빛이 수평선에 닿는다
const RISE_AT = 1.5;            // 해가 떠오르기 시작한다
const WAKE_AT = 2.95;           // 햇빛에 눈을 번쩍 뜬다
const GREET_AT = 3.4;           // 새해 인사와 함께 복이 쏟아진다
const BOW_AT = landing(9);      // 발이 땅에 닿는 순간 꾸벅
const BOW_FOR = 1.05;
const LEAVE_AT = 7.55;

/** 0 → 1 로 부드럽게 */
const ease = (k: number): number => k * k * (3 - 2 * k);

// ===== 시각에 따라 바뀌는 빛깔 =====

interface Hues { at: number; sky: number[]; sea: number[]; hill: number[]; cloud: number }
const HUES: Hues[] = [
  { at: 0.0, sky: [0x0b1030, 0x1a1d4d, 0x2c2963, 0x46356f], sea: [0x2b2a5c, 0x0b0f2c], hill: [0x171a3c, 0x0b0d24], cloud: 0x2b2b60 },
  { at: 1.7, sky: [0x1b2158, 0x4b3b82, 0xa4527f, 0xf08a6b], sea: [0x9a5a80, 0x1a2150], hill: [0x23234a, 0x101230], cloud: 0x74498a },
  { at: 2.8, sky: [0x3f56a8, 0xa86fa6, 0xff9a72, 0xffd08a], sea: [0xf7a97c, 0x2c4f93], hill: [0x4a5a56, 0x233043], cloud: 0xffb59a },
  { at: 4.2, sky: [0x5aa2e4, 0xa6cdee, 0xffdcae, 0xfff0c4], sea: [0xbfe2e8, 0x3a86bd], hill: [0x86c068, 0x4f9150], cloud: 0xfff5e6 },
];
const SKY_STOPS = [0, 0.45, 0.8, 1];

const mix = (a: number, b: number, k: number): number => {
  const part = (shift: number): number => Math.round(lerp((a >> shift) & 255, (b >> shift) & 255, k)) << shift;
  return part(16) | part(8) | part(0);
};
const css = (hex: number): string => `#${hex.toString(16).padStart(6, '0')}`;

function hues(t: number): Hues {
  const next = Math.max(1, HUES.findIndex((h) => h.at > t));
  const [a, b] = t >= HUES[HUES.length - 1].at ? [HUES[HUES.length - 1], HUES[HUES.length - 1]] : [HUES[next - 1], HUES[next]];
  const k = a === b ? 0 : ease(clamp((t - a.at) / (b.at - a.at)));
  const all = (x: number[], y: number[]): number[] => x.map((from, i) => mix(from, y[i], k));
  return { at: t, sky: all(a.sky, b.sky), sea: all(a.sea, b.sea), hill: all(a.hill, b.hill), cloud: mix(a.cloud, b.cloud, k) };
}

// ===== 장면에 놓을 것들 (Sunrise.swift 와 같은 순서로 뽑아야 같은 자리에 놓인다) =====

interface Star { x: number; y: number; size: number; phase: number }
interface Glint { x: number; y: number; wide: number; phase: number }
interface Luck {
  thrown: boolean; x: number; y: number; vx: number; vy: number; at: number; fall: number;
  sway: number; swaySpeed: number; phase: number; flip: number; spin: number;
  kind: 'paper' | 'potato' | 'coin' | 'pouch' | 'clover'; color: number; size: number; front: boolean;
}

const PAPER = ['#ff5d6c', '#ffce4f', '#ffffff', '#5b9df5', '#59c98a', '#ff9ec0'];
const PAPER_BACK = ['#d3414f', '#dba932', '#d9dbe6', '#4279c9', '#41a16b', '#db7b9e'];
/** 구름: 가로, 세로(하늘 높이의 몇 배), 크기, 흐르는 빠르기 */
const CLOUDS = [[0.1, 0.62, 1.15, 9], [0.27, 0.8, 0.7, 6], [0.76, 0.77, 0.8, -6], [0.92, 0.56, 1.25, -9]];

function makePlan(w: number, h: number) {
  const roll = dice(20270101);
  const unit = Math.max(0.7, Math.min(w / 1440, h / 900));   // 1440×900 화면을 1로 본 크기
  const horizon = h * 0.72;
  const sun = { x: w / 2, y: h * 0.5, r: Math.min(h * 0.2, w * 0.24) };

  const stars: Star[] = [];
  for (let i = 0; i < 70; i++) stars.push({ x: roll() * w, y: roll() ** 1.4 * horizon * 0.8, size: roll(0.8, 2.1) * unit, phase: roll() * TURN });

  // 해에서 터져 나오는 복 130개 + 하늘에서 내리는 복 150개
  const lucks: Luck[] = [];
  for (let i = 0; i < 280; i++) {
    const thrown = i < 130;
    const angle = roll(0.03, 0.97) * Math.PI;
    const speed = roll(0.5, 1.5);
    const x = thrown ? sun.x : roll() * w;
    const y = thrown ? sun.y : -30;
    const at = thrown ? GREET_AT + roll() * 0.18 : GREET_AT + 0.35 + roll() * 3.9;
    const fall = (roll(105, 200) * h) / 900;
    const sway = roll(8, 30) * unit;
    const swaySpeed = roll(1.6, 3.4);
    const phase = roll() * TURN;
    const flip = roll(3.5, 8);
    const spin = roll(-2.2, 2.2);
    const pick = roll();
    const kind = pick < 0.13 ? 'potato' : pick < 0.3 ? 'coin' : pick < 0.44 ? 'pouch' : pick < 0.56 ? 'clover' : 'paper';
    const size = roll(0.85, 1.3) * unit * (kind === 'paper' ? 1.25 : 1.75);
    const vx = Math.cos(angle) * speed * w * 1.05;
    const aside = Math.abs(thrown ? vx / 2.1 : x - w / 2) > Math.min(w * 0.17, h * 0.26);   // 주인공 얼굴 앞으로는 안 지나간다
    lucks.push({
      thrown, x, y, vx, vy: Math.sin(angle) * speed * h * 1.3, at, fall, sway, swaySpeed, phase, flip, spin,
      kind, color: kind === 'potato' ? i % 6 : i % PAPER.length, size, front: roll() < 0.35 && aside,
    });
  }
  // 물결에 반짝이는 빛
  const glints: Glint[] = [];
  for (let i = 0; i < 46; i++) {
    const down = roll();
    glints.push({ x: roll() * w, y: horizon + h * (0.012 + 0.15 * down), wide: (7 + down * 20) * roll(0.7, 1.3) * unit, phase: roll() * TURN });
  }
  return { unit, horizon, sun, stars, lucks, glints };
}

/** 펫이 설 자리. late 는 옆 친구보다 늦는 만큼, beat 는 발걸음이 어긋난 만큼 */
interface Spot { look: PetLook; start: number; late: number; beat: number; hop: number; x: number; floor: number; unit: number }

/** 뒤쪽 친구부터 앞으로, 주인공이 맨 끝(맨 앞) */
function makeSpots(cast: PetLook[], w: number, h: number, unit: number): Spot[] {
  const spots: Spot[] = [{ look: cast[0], start: 1.18, late: 0, beat: 0, hop: 8, x: w / 2, floor: h * 0.978, unit }];
  for (let i = 1; i < cast.length; i++) {
    const near = i < 3;
    const size = unit * (near ? 0.56 : 0.48);
    const away = 44 * unit * 0.86 * (near ? 1.02 : 1.66);
    if (away > w / 2 + 30 * size) continue;   // 좁은 화면에서는 가운데 셋만
    spots.unshift({ look: cast[i], start: 1.28 + (i - 1) * 0.09, late: 0.05 * i, beat: (i - 1) * 5.3, hop: 13, x: w / 2 + (i % 2 === 0 ? 1 : -1) * away, floor: h * (near ? 0.958 : 0.945), unit: size });
  }
  return spots;
}

// ===== 장면 =====

export class Sunrise extends Show {
  readonly length = 8.8;
  readonly stills = [6.35];
  readonly stillEach = 4;
  private readonly sky: Ctx;
  private readonly haze: Ctx;   // 하늘빛·햇살·햇무리
  private readonly plan: ReturnType<typeof makePlan>;
  private readonly spots: Spot[];
  private readonly greeting: Line;
  private readonly wish: Line;
  private readonly rays: HTMLCanvasElement;
  private readonly glow: HTMLCanvasElement;
  private readonly suns: HTMLCanvasElement[];
  private readonly charms: Record<string, HTMLCanvasElement>;   // 쏟아지는 복 그림. 매번 새로 그리면 느려서 찍어 둔다

  constructor(request: ShowRequest, w: number, h: number, lightCanvas: HTMLCanvasElement, sceneCanvas: HTMLCanvasElement) {
    super(request, w, h, lightCanvas, sceneCanvas);
    this.sky = lightCanvas.getContext('2d')!;
    this.plan = makePlan(w, h);
    // 번진 빛뿐이라 절반 크기로 그려서 늘려도 똑같다. 그래픽 카드가 없는 컴퓨터에서는 여기가 가장 무겁다
    const haze = document.createElement('canvas');
    haze.width = Math.ceil(lightCanvas.width / 2);
    haze.height = Math.ceil((lightCanvas.height / 2) * ((this.plan.horizon + 1) / h));
    this.haze = haze.getContext('2d', { alpha: false })!;
    this.spots = makeSpots(request.cast, w, h, this.petUnit);
    const edge = 'rgba(122, 30, 38, 0.92)';
    this.greeting = this.cut(request.greeting, '#fff', edge, 0.055, Math.min(h * 0.112, w * 0.1));
    this.wish = this.cut(request.wish, '#ffe9a0', edge, 0.045, Math.min(h * 0.066, w * 0.066));

    const paint = (size: number, draw: (ctx: Ctx, half: number) => void): HTMLCanvasElement => {
      const picture = document.createElement('canvas');
      picture.width = picture.height = size;
      const ctx = picture.getContext('2d')!;
      ctx.translate(size / 2, size / 2);
      draw(ctx, size / 2);
      return picture;
    };
    const round = (ctx: Ctx, half: number, stops: [number, string][]): void => {
      const light = ctx.createRadialGradient(0, 0, 0, 0, 0, half);
      for (const [at, color] of stops) light.addColorStop(at, color);
      ctx.fillStyle = light;
      ctx.fillRect(-half, -half, half * 2, half * 2);
    };
    // 햇살 열여섯 갈래. 바깥으로 갈수록 옅어진다
    this.rays = paint(1024, (ctx, half) => {
      ctx.fillStyle = '#fff';
      for (let i = 0; i < 16; i++) {
        const angle = (i / 16) * TURN;
        const wide = i % 2 ? 0.075 : 0.115;
        ctx.beginPath();
        ctx.moveTo(0, 0);
        ctx.arc(0, 0, half, angle - wide, angle + wide);
        ctx.fill();
      }
      ctx.globalCompositeOperation = 'destination-in';
      round(ctx, half, [[0, 'rgba(0,0,0,0)'], [0.14, 'rgba(0,0,0,0)'], [0.2, 'rgba(0,0,0,0.9)'], [0.55, 'rgba(0,0,0,0.34)'], [1, 'rgba(0,0,0,0)']]);
    });
    this.glow = paint(256, (ctx, half) => round(ctx, half, [[0, 'rgba(255,236,178,1)'], [0.3, 'rgba(255,205,122,0.62)'], [0.62, 'rgba(255,158,96,0.2)'], [1, 'rgba(255,140,90,0)']]));
    const size = Math.ceil(this.plan.sun.r * 2 * this.pixels);
    this.suns = [[[0, '#ff9a5c'], [0.7, '#ff6f4a'], [1, '#f4513f']], [[0, '#fff6cf'], [0.55, '#ffd766'], [1, '#ffab3d']]].map((stops) => paint(size, (ctx, half) => {
      ctx.beginPath();
      ctx.arc(0, 0, half - 1, 0, TURN);
      ctx.clip();
      round(ctx, half, stops as [number, string][]);
    }));
    const charm = (draw: (ctx: Ctx) => void): HTMLCanvasElement => paint(128, (ctx, half) => {   // 가운데에서 16칸까지
      ctx.scale(half / 16, half / 16);
      draw(ctx);
    });
    this.charms = {
      coin: charm(drawCoin),
      clover: charm(drawClover),
      pouch: charm((ctx) => {
        ctx.scale(0.9, 0.9);
        ctx.translate(0, 13);
        drawPouch(ctx);
      }),
      z: charm((ctx) => {   // 한 칸짜리 글자. 글자 크기를 매번 바꿔 쓰면 아주 느리다
        ctx.font = `800 32px ${FONT}`;
        ctx.textAlign = 'center';
        ctx.fillStyle = '#dfe4ff';
        ctx.fillText('z', 0, 9.6);
      }),
    };
    BODY_COLORS.forEach((body, i) => {
      this.charms[`potato${i}`] = charm((ctx) => {
        circle(ctx, body, 0, 0, 8, 6.8);
        for (const side of [-2.4, 2.4]) {
          circle(ctx, '#fff', side, -1, 1.9);
          circle(ctx, '#262626', side + 0.2, -0.9, 0.95);
        }
      });
    });
  }

  draw(t: number): void {
    const { ctx, plan } = this;
    const ending = 1 - clamp((t - 7.9) / 0.8);
    this.drawSky(t);
    this.sky.canvas.style.opacity = String(clamp(t / 0.55) * ending);

    this.clear(ctx);
    const rain = (which: (luck: Luck) => boolean): void => plan.lucks.forEach((luck) => { if (which(luck)) this.drawLuck(luck, t, ending); });
    rain((luck) => !luck.front);
    this.drawPets(t);
    this.drawSeed(t);
    this.drawPouch(t);
    rain((luck) => luck.front && luck.kind !== 'paper');   // 인사말을 가리지 않게, 글자 앞으로는 종이만
    this.drawLine(this.greeting, this.h * 0.142, this.h * 0.0028, t, GREET_AT);
    this.drawLine(this.wish, this.h * 0.252, this.h * 0.002, t, BOW_AT + 0.12);
    rain((luck) => luck.front && luck.kind === 'paper');
  }

  /** 해가 떠오른 정도. 살짝 넘쳤다 제자리로 */
  private risen(t: number): number {
    const k = clamp((t - RISE_AT) / 1.75);
    return k < 0.5 ? 2 * k * k * 0.94 : lerp(0.47, 1, pop(k * 2 - 1));
  }

  // ----- 하늘, 해, 바다, 언덕 -----

  private drawSky(t: number): void {
    const { sky: ctx, haze, plan, w, h } = this;
    const { horizon, unit } = plan;
    const color = hues(t);
    const slope = (y0: number, y1: number, colors: number[], stops: number[]): CanvasGradient => {
      const gradient = ctx.createLinearGradient(0, y0, 0, y1);
      colors.forEach((c, i) => gradient.addColorStop(stops[i], css(c)));
      return gradient;
    };
    // 해. 떠오르는 동안 붉은 해가 금빛이 된다
    const { x, r } = plan.sun;
    const up = this.risen(t);
    const y = lerp(horizon + r * 1.3, plan.sun.y, up);
    const bright = clamp((t - 1.25) / 1.6);
    const burst = Math.max(0, 1 - Math.abs(t - GREET_AT - 0.12) / 0.45);   // 인사할 때 한 번 번쩍
    const stamp = (on: Ctx, picture: HTMLCanvasElement, half: number, alpha: number, turn = 0): void => {
      if (alpha <= 0.01) return;
      on.save();
      on.globalAlpha = Math.min(1, alpha);
      on.translate(x, y);
      on.rotate(turn);
      on.drawImage(picture, -half, -half, half * 2, half * 2);
      on.restore();
    };
    haze.setTransform(haze.canvas.width / w, 0, 0, haze.canvas.height / (horizon + 1), 0, 0);
    haze.fillStyle = slope(0, horizon, color.sky, SKY_STOPS);
    haze.fillRect(0, 0, w, horizon + 1);
    stamp(haze, this.rays, Math.hypot(w, h) * 0.62, clamp((t - 2) / 1.2) * 0.3 + burst * 0.25, t * 0.07);
    haze.globalCompositeOperation = 'screen';
    stamp(haze, this.glow, r * 3.4 * (1 + burst * 0.15), bright * 0.95);
    haze.globalCompositeOperation = 'source-over';

    ctx.setTransform(ctx.canvas.width / w, 0, 0, ctx.canvas.height / h, 0, 0);
    ctx.globalAlpha = 1;
    ctx.drawImage(haze.canvas, 0, 0, w, horizon + 1);
    const dark = 1 - clamp((t - 1.3) / 1.2);
    for (const star of plan.stars) {
      const alpha = dark * (0.55 + 0.45 * Math.sin(t * 4 + star.phase));
      if (alpha <= 0.02) continue;
      ctx.globalAlpha = alpha;
      circle(ctx, '#fff', star.x, star.y, star.size);
    }
    stamp(ctx, this.suns[0], r, 1);
    stamp(ctx, this.suns[1], r, clamp((t - 2) / 1.3));
    ctx.globalAlpha = clamp((t - 2.1) / 0.9) * 0.9;
    ctx.fillStyle = '#e0701c';
    ctx.font = `900 ${r * 0.6}px ${FONT}`;
    ctx.textAlign = 'center';
    ctx.fillText('2027', x, y - r * 0.1);

    for (const [cx, cy, size, drift] of CLOUDS) this.drawCloud(cx * w + (t - 4) * drift * unit, cy * horizon, size * unit * 62, css(color.cloud), 0.5 + 0.42 * clamp(t / 3));

    // 바다와 물에 비친 빛
    ctx.globalAlpha = 1;
    ctx.fillStyle = slope(horizon, h, color.sea, [0, 1]);
    ctx.fillRect(0, horizon, w, h - horizon);
    const flash = clamp((t - SINK_AT) / 0.3) * (1 - clamp((t - SINK_AT - 0.35) / 0.8));   // 빛이 잠기며 수평선이 번쩍
    if (flash > 0) {
      const wide = w * 0.5 * clamp((t - SINK_AT) / 0.7);
      ctx.globalAlpha = flash;
      circle(ctx, '#ffe9b8', x, horizon, wide, 2.2 * unit);
    }
    const gleam = clamp((t - 1.7) / 1.3);
    ctx.fillStyle = '#fff3c8';
    const ripple = (cx: number, cy: number, wide: number, thick: number, alpha: number): void => {
      if (alpha <= 0.02) return;
      ctx.globalAlpha = alpha;
      ctx.beginPath();
      ctx.roundRect(cx - wide, cy, wide * 2, thick, thick / 2);
      ctx.fill();
    };
    for (let i = 0; i < 12; i++) {   // 해 아래로 난 빛길
      const down = (i + 0.5) / 12;
      const wide = r * (0.62 + down * 1.1) * (0.66 + 0.34 * Math.sin(t * 2.6 + i * 2.1));
      ripple(x + Math.sin(t * 1.7 + i * 1.3) * 9 * unit, horizon + h * 0.17 * down ** 1.2, wide, (2.2 + down * 5) * unit, gleam * (0.85 - down * 0.35));
    }
    for (const glint of plan.glints) ripple(glint.x, glint.y, glint.wide, 2.4 * unit, gleam * 0.8 * Math.max(0, Math.sin(t * 2.4 + glint.phase)) ** 2);

    // 펫들이 선 언덕
    ctx.globalAlpha = 1;
    ctx.fillStyle = slope(h * 0.86, h, color.hill, [0, 1]);
    ctx.beginPath();
    ctx.moveTo(0, h);
    ctx.lineTo(0, h * 0.915);
    ctx.quadraticCurveTo(w / 2, h * 0.835, w, h * 0.915);
    ctx.lineTo(w, h);
    ctx.fill();
    ctx.globalAlpha = gleam * 0.55;   // 언덕 마루에 걸린 햇빛
    ctx.strokeStyle = '#fff0b8';
    ctx.lineWidth = 2.4 * unit;
    ctx.beginPath();
    ctx.moveTo(0, h * 0.915);
    ctx.quadraticCurveTo(w / 2, h * 0.835, w, h * 0.915);
    ctx.stroke();
  }

  private drawCloud(x: number, y: number, size: number, color: string, alpha: number): void {
    const { sky: ctx } = this;
    ctx.globalAlpha = alpha;
    ctx.fillStyle = color;
    ctx.beginPath();
    for (const [dx, dy, r] of [[-0.95, 0, 0.36], [-0.42, -0.26, 0.5], [0.28, -0.42, 0.62], [0.95, -0.06, 0.42]]) {
      ctx.moveTo(x + (dx + r) * size, y + dy * size);
      ctx.arc(x + dx * size, y + dy * size, r * size, 0, TURN);
    }
    ctx.roundRect(x - 1.31 * size, y - 0.1 * size, 2.68 * size, 0.46 * size, 0.23 * size);
    ctx.fill();
  }

  // ----- 복주머니에서 나온 빛 -----

  private drawPouch(t: number): void {
    const shrink = 1 - clamp((t - 0.42) / 0.22);
    if (shrink <= 0) return;
    const { ctx } = this;
    const { gift } = this.request;
    const swell = Math.sin(clamp(t / 0.3) * Math.PI);   // 볼록해졌다가 빛을 퐁 뱉는다
    ctx.save();
    ctx.translate(gift.x, gift.y);
    ctx.rotate(Math.sin(t * 42) * 0.07 * shrink);
    ctx.scale(BOX_SCALE * shrink * (1 + swell * 0.22), BOX_SCALE * shrink * (1 - swell * 0.14 + clamp((t - 0.25) / 0.12) * 0.12));
    drawPouch(ctx);
    ctx.restore();
  }

  private drawSeed(t: number): void {
    const from = 0.24;
    if (t < from || t > SINK_AT + 0.25) return;
    const { ctx, plan, w, h } = this;
    const { gift } = this.request;
    const start = [gift.x, gift.y - 22 * BOX_SCALE];
    const end = [w / 2, plan.horizon + 14 * plan.unit];
    const top = [lerp(start[0], end[0], 0.5), Math.min(start[1], end[1]) - h * 0.62];
    ctx.globalCompositeOperation = 'destination-over';   // 펫 뒤로 지나간다. 그래서 앞에 보일 것부터 그린다
    for (let i = 0; i < 14; i++) {
      const k = clamp((t - from - i * 0.017) / (SINK_AT - from));
      if (k <= 0 || k >= 1) continue;
      const e = k < 0.5 ? k * (1.25 - k * 0.5) : 1 - (1 - k) * (0.75 + k * 0.5);
      const x = (1 - e) ** 2 * start[0] + 2 * e * (1 - e) * top[0] + e * e * end[0];
      const y = (1 - e) ** 2 * start[1] + 2 * e * (1 - e) * top[1] + e * e * end[1];
      const size = (i === 0 ? 46 : 26 * (1 - i / 14)) * plan.unit;
      if (i === 0) circle(ctx, '#fffbe8', x, y, 9 * plan.unit);
      ctx.globalAlpha = i === 0 ? 1 : 0.55 * (1 - i / 14);
      ctx.drawImage(this.glow, x - size, y - size, size * 2, size * 2);
    }
    ctx.globalCompositeOperation = 'source-over';
    ctx.globalAlpha = 1;
  }

  // ----- 쏟아지는 복 -----

  private drawLuck(luck: Luck, t: number, alpha: number): void {
    const u = t - luck.at;
    if (u < 0 || alpha <= 0.01) return;
    const e = (1 - Math.exp(-2.1 * u)) / 2.1;   // 터져 나온 힘은 금방 빠진다
    const x = luck.x + (luck.thrown ? luck.vx * e : 0) + Math.sin(u * luck.swaySpeed + luck.phase) * luck.sway * Math.min(1, u);
    const y = luck.y - (luck.thrown ? luck.vy * e : 0) + luck.fall * u * (luck.thrown ? Math.min(1, u * 0.8) : 1);
    if (y < -60 || y > this.h + 40) return;
    const { ctx } = this;
    const zoom = luck.size * (luck.front ? 1.3 : 1) * (luck.thrown ? clamp(u / 0.18, 0.15) : 1);
    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.translate(x, y);
    ctx.scale(zoom, zoom);
    if (luck.kind === 'pouch') {   // 복주머니는 거꾸로 뒤집히지 않고 흔들린다
      ctx.rotate(Math.sin(u * luck.swaySpeed + luck.phase) * 0.35);
    } else {
      ctx.rotate(luck.phase + u * luck.spin);
    }
    const facing = Math.cos(u * luck.flip + luck.phase);   // 팔랑팔랑 뒤집힌다
    if (luck.kind === 'paper') {
      ctx.scale(1, Math.max(0.16, Math.abs(facing)));
      ctx.fillStyle = (facing < 0 ? PAPER_BACK : PAPER)[luck.color];
      ctx.fillRect(-3.8, -6, 7.6, 12);
    } else {
      if (luck.kind === 'coin') ctx.scale(1, Math.max(0.16, Math.abs(facing)));
      if (luck.kind === 'clover') ctx.scale(0.75 + 0.25 * Math.abs(facing), 1);
      ctx.drawImage(this.charms[luck.kind === 'potato' ? `potato${luck.color}` : luck.kind], -16, -16, 32, 32);
    }
    ctx.restore();
  }

  // ----- 펫 -----

  private drawPets(t: number): void {
    const { ctx, w, h } = this;
    for (const spot of this.spots) this.drawOne(spot, t);
    const dark = 1 - ease(clamp((t - 2.3) / 1.05));
    if (dark > 0) {   // 해가 아직 안 비친 만큼 남색을 덧입힌다 (그려진 펫 위에만)
      ctx.globalCompositeOperation = 'source-atop';
      ctx.globalAlpha = dark * 0.72;
      ctx.fillStyle = '#0d0e33';
      ctx.fillRect(0, h * 0.3, w, h * 0.7);
      ctx.globalCompositeOperation = 'source-over';
      ctx.globalAlpha = 1;
    }
    for (const spot of this.spots) this.drawSnore(spot, t);
  }

  /** 졸다가 → 번쩍 깨서 깡충 → 기뻐하며 뛰다가 → 꾸벅 → 다시 뛰다가 도로 들어간다 */
  private drawOne({ look, start, late, beat, hop, x, floor, unit }: Spot, t: number): void {
    const u = t - start;
    const leaving = clamp((t - LEAVE_AT) / 0.5);
    if (u < 0 || leaving >= 1) return;
    const depth = 66 + (this.h - floor) / unit;
    const out = 1 - Math.exp(-5.4 * u) * Math.cos(11.5 * u) - leaving * leaving * 1.3;

    const awake = t - WAKE_AT - late;
    const v = t - BOW_AT - late;
    const bow = ease(clamp(v / 0.2)) * (1 - ease(clamp((v - 0.72) / 0.28)));
    const frame = (t - clamp(t - BOW_AT, 0, BOW_FOR)) * 15 + beat;   // 인사하는 동안은 발을 멈춘다
    const joy = clamp((t - GREET_AT + 0.1) / 0.25);
    const big = Math.floor((frame * 0.4) / Math.PI) % 2 === 1 ? 1 : 0.25;
    const lift = Math.abs(Math.sin(frame * 0.4)) * hop * big * joy * (1 - clamp(v / 0.1) * (1 - clamp((v - BOW_FOR) / 0.15)))
      + Math.sin(clamp(awake / 0.34) * Math.PI) * 9;   // 번쩍 깰 때 한 번 깡충
    const face: Partial<Face> = awake < 0.08
      ? { left: 1 - clamp(awake / 0.08), right: 1 - clamp(awake / 0.08), asleep: true }
      : { left: clamp(bow * 2.4 - 0.4), right: clamp(bow * 2.4 - 0.4), bow };

    const { ctx } = this;
    if (leaving === 0) {
      ctx.globalAlpha = 0.2 * clamp(out) * (1 - lift / 26);
      circle(ctx, '#0c1026', x, floor + unit * 0.6, 20 * unit, 3.4 * unit);
      ctx.globalAlpha = 1;
    }
    ctx.save();
    ctx.translate(x, floor + ((1 - out) * depth - lift) * unit);
    ctx.scale(unit * (1 + bow * 0.1), unit * (1 - bow * 0.2));
    ctx.translate(-48, -60);   // 펫 창 좌표에서 발끝 가운데
    if (awake < 0) drawBigPet(ctx, look, u * 11 + beat, face, 'idle');
    else drawBigPet(ctx, look, frame, face, joy > 0 ? 'happy' : 'idle');
    ctx.restore();
  }

  /** 쿨쿨 */
  private drawSnore({ start, late, beat, x, floor, unit }: Spot, t: number): void {
    if (t < start + 0.45 || t >= WAKE_AT + late) return;
    const { ctx } = this;
    for (let i = 0; i < 2; i++) {
      const k = (t * 0.8 + i * 0.5 + beat * 0.13) % 1;
      ctx.globalAlpha = Math.sin(k * Math.PI) * 0.9;
      const size = (6 + k * 5) * unit;
      ctx.drawImage(this.charms.z, x + (19 + k * 9 + Math.sin(k * 7) * 1.5) * unit - size / 2, floor - (43 + k * 17) * unit - size * 0.8, size, size);
    }
    ctx.globalAlpha = 1;
  }
}

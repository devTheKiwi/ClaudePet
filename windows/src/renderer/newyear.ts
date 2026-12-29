/**
 * 연말 선물 장면 (2026 → 2027) — NewYear.swift 의 NewYearPlan · NewYearScene 포팅.
 *
 * 화면을 덮는 투명한 창에 그린다. 큰 펫은 새로 그리지 않고 바탕화면 펫 그림(pet.ts)을 그대로 크게 그린다.
 * 장면은 시각 t 로만 정해지고 난수도 씨앗이 고정이라, 맥과 같은 자리에 같은 것이 나온다.
 * 캔버스 두 장을 겹친다: 아래 #light 에 밤하늘과 불꽃(newyear-light.ts), 위 #scene 에 나머지.
 */

import { BODY_COLORS, drawBigPet, drawBigSprout, PetLook } from './pet.js';
import { BOX_SCALE, drawBox, drawHeart, drawLid, LID_Y, ShowRequest } from './newyear-art.js';
import { Light, makeLight } from './newyear-light.js';

export const LENGTH = 8.8;
const STILLS = [3.5, 5.85];   // "애니메이션 효과"를 끈 사람에겐 올해 한 장면, 내년 한 장면만
const STILL_EACH = 2.8;
/** 뛰던 주인공의 발이 n 번째로 땅에 닿는 때. 짝수 번째가 크게 뛰었다 내려오는 순간이다 */
const landing = (n: number): number => (n * Math.PI) / 0.4 / 15;
const CHANGE_AT = landing(8);   // 쿵 내려오면 2026 이 2027 로, 올해 인사가 내년 인사로 바뀐다
const WINK_AT = landing(10);    // 멈춰 서서 윙크하고, 끝나면 이어서 뛴다
const WINK_FOR = 1.1;

const TURN = Math.PI * 2;
const clamp = (x: number, low = 0, high = 1): number => Math.min(high, Math.max(low, x));
const lerp = (a: number, b: number, k: number): number => a + (b - a) * k;
/** 0 → 1 로 가면서 살짝 넘쳤다 제자리 */
const pop = (k: number): number => 1 + 2.7 * (k - 1) ** 3 + 1.7 * (k - 1) ** 2;

// ===== 장면에 놓을 것들 (NewYear.swift 와 같은 순서로 뽑아야 같은 자리에 놓인다) =====

interface Dot { x: number; y: number; delay: number; phase: number; fallAt: number; drift: number; next: [number, number] | null }
interface Digit { at: number; x: number; y: number; from: number; color: number; changes: boolean; dots: Dot[] }
interface Spark { angle: number; speed: number; life: number }
interface Burst { x: number; y: number; at: number; radius: number; kind: 'peony' | 'ring' | 'willow'; color: number; inner: number; sparks: Spark[] }
interface Scrap {
  thrown: boolean; x: number; y: number; vx: number; vy: number; at: number; fall: number;
  sway: number; swaySpeed: number; phase: number; flip: number; spin: number;
  kind: 'paper' | 'dot' | 'potato'; color: number; size: number; front: boolean;
}

const PAPER = [[255, 205, 96], [255, 122, 132], [110, 226, 214], [190, 152, 255], [140, 214, 110], [120, 176, 255], [255, 255, 255], [255, 157, 92]];
const PAPER_FRONT = PAPER.map((rgb) => `rgb(${rgb})`);
const PAPER_BACK = PAPER.map(([r, g, b]) => `rgb(${r * 0.8 + 4}, ${g * 0.8 + 4}, ${b * 0.8 + 12})`);   // 뒷면은 조금 어둡다

/** 2·0·6·7 을 따라 찍은 점들 (가로 0.62 × 세로 1 칸, 두 줄) */
function outline(digit: number): [number, number][] {
  const line: [number, number][] = [];
  const add = (steps: number, point: (k: number) => [number, number]): void => {
    for (let i = 0; i <= steps; i++) line.push(point(i / steps));
  };
  const bend = (a: number[], b: number[], c: number[]) => (k: number): [number, number] => [
    (1 - k) * (1 - k) * a[0] + 2 * k * (1 - k) * b[0] + k * k * c[0],
    (1 - k) * (1 - k) * a[1] + 2 * k * (1 - k) * b[1] + k * k * c[1],
  ];
  if (digit === 0) {
    add(60, (k) => [0.31 + 0.28 * Math.cos(k * TURN), 0.5 + 0.48 * Math.sin(k * TURN)]);
  } else if (digit === 2) {
    add(26, (k) => {
      const a = Math.PI * (1.08 + k * 1.08);
      return [0.31 + 0.27 * Math.cos(a), 0.29 + 0.27 * Math.sin(a)];
    });
    add(26, bend([0.55, 0.42], [0.42, 0.66], [0.05, 0.96]));
    add(18, (k) => [0.05 + 0.56 * k, 0.96]);
  } else if (digit === 6) {
    add(34, bend([0.5, 0.03], [0.1, 0.24], [0.04, 0.68]));
    add(50, (k) => [0.31 - 0.27 * Math.cos(k * TURN), 0.68 + 0.29 * Math.sin(k * TURN)]);
  } else {
    add(19, (k) => [0.02 + 0.6 * k, 0.04]);
    add(34, bend([0.62, 0.04], [0.36, 0.42], [0.24, 0.98]));
  }
  // 선을 따라 0.034 칸마다, 양쪽으로 0.021 씩 벌려 한 쌍
  const dots: [number, number][] = [];
  let left = 0;
  for (let i = 1; i < line.length; i++) {
    const a = line[i - 1];
    const b = line[i];
    const length = Math.hypot(b[0] - a[0], b[1] - a[1]);
    let at = left;
    while (at < length) {
      const k = at / length;
      const nx = -(b[1] - a[1]) / length;
      const ny = (b[0] - a[0]) / length;
      for (const side of [-0.021, 0.021]) dots.push([lerp(a[0], b[0], k) + nx * side, lerp(a[1], b[1], k) + ny * side]);
      at += 0.034;
    }
    left = at - length;
  }
  return dots;
}

function makePlan(w: number, h: number) {
  let seed = 20270101;
  const roll = (low = 0, high = 1): number => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return low + (high - low) * (seed / 4294967296);
  };
  // 1440×900 화면을 1로 본 크기. 큰 모니터에서는 불꽃과 색종이도 같이 커진다
  const unit = Math.max(0.7, Math.min(w / 1440, h / 900));
  const tall = Math.min(h * 0.23, w * 0.215);
  const wide = tall * 0.62;
  const gap = tall * 0.21;
  const left = w / 2 - (wide * 4 + gap * 3) / 2;
  const top = h * 0.1;

  const seven = outline(7);
  const digits: Digit[] = [2, 0, 2, 6].map((number, i) => {
    const x = left + i * (wide + gap);
    const line = outline(number);
    const place = ([px, py]: [number, number]): [number, number] => [x + px * tall, top + py * tall];
    /** 6 의 점이 옮겨 갈 7 의 자리. 6 이 점이 더 많아서, 남는 점은 갈 곳이 없다 */
    const seat = (n: number): number => Math.floor((n * seven.length) / line.length);
    return {
      at: 1.3 + i * 0.2, x: x + wide / 2, y: top + tall / 2, from: w / 2 + (i - 1.5) * w * 0.035, color: i, changes: number === 6,
      dots: line.map((point, n) => ({
        x: place(point)[0], y: place(point)[1], delay: roll() * 0.1, phase: roll() * TURN, fallAt: 6.55 + roll() * 0.55, drift: roll(-26, 26),
        next: number === 6 && seat(n) !== seat(n - 1) ? place(seven[seat(n)]) : null,
      })),
    };
  });

  // 터지는 자리: 가로, 세로, 시각, 크기
  const spots = [
    [0.14, 0.3, 1.05, 1], [0.87, 0.26, 1.6, 1], [0.3, 0.6, 1.95, 0.6], [0.72, 0.56, 2.2, 0.6], [0.22, 0.5, 2.5, 1], [0.8, 0.48, 2.8, 1],
    [0.06, 0.62, 3.05, 0.65], [0.09, 0.2, 3.3, 1], [0.94, 0.62, 3.45, 0.65], [0.92, 0.4, 3.7, 1], [0.15, 0.26, 4.25, 1.15], [0.86, 0.24, 4.3, 1.15],
    [0.31, 0.6, 4.5, 0.6], [0.69, 0.6, 4.6, 0.6], [0.07, 0.5, 4.9, 1], [0.93, 0.52, 5.1, 1], [0.2, 0.2, 5.4, 1], [0.8, 0.44, 5.65, 1],
    [0.34, 0.64, 5.85, 0.6], [0.9, 0.2, 6.05, 1], [0.1, 0.36, 6.3, 1], [0.7, 0.62, 6.45, 0.6], [0.25, 0.42, 6.65, 0.8], [0.78, 0.3, 6.75, 0.8],
  ];
  const bursts: Burst[] = spots.map(([sx, sy, at, big], i) => {
    const kind = (['peony', 'ring', 'willow'] as const)[i % 3];
    const count = kind === 'peony' ? 76 : kind === 'ring' ? 46 : 64;
    const radius = Math.min(w * 0.17, h * 0.25) * big * roll(0.85, 1.1);
    const sparks: Spark[] = [];
    for (let k = 0; k < count; k++) {
      sparks.push({
        angle: (k / count) * TURN * (kind === 'peony' ? 3 : 1) + roll(-0.05, 0.05),
        speed: kind === 'ring' ? roll(0.96, 1.02) : kind === 'peony' && k % 3 === 0 ? roll(0.42, 0.56) : roll(0.82, 1.04),
        life: kind === 'willow' ? roll(1.5, 2) : roll(1, 1.45),
      });
    }
    return { x: sx * w + roll(-12, 12), y: sy * h, at, radius, kind, color: (i * 5 + 1) % 6, inner: (i * 5 + 3) % 6, sparks };
  });

  // 양옆에서 쏘아 올린 색종이 110장, 2027 이 될 때 또 70장 + 위에서 내리는 90장. 다섯에 하나쯤은 꼬마 감자다
  const scraps: Scrap[] = [];
  for (let i = 0; i < 270; i++) {
    const thrown = i < 180;
    const fromLeft = i % 2 === 1;
    const size = roll(0.8, 1.25) * unit;
    const x = thrown ? (fromLeft ? -10 : w + 10) : roll() * w;
    const y = thrown ? h * roll(0.78, 0.92) : -24;
    const vx = (fromLeft ? 1 : -1) * roll(0.25, 1.5) * w * 0.9;
    const vy = roll(0.9, 2.35) * h;
    const at = thrown ? (i < 110 ? 0.75 : CHANGE_AT) + roll() * 0.35 : 1.1 + roll() * 4.8;
    const fall = (roll(95, 190) * h) / 900;
    const sway = roll(8, 30);
    const swaySpeed = roll(1.6, 3.4);
    const phase = roll() * TURN;
    const flip = roll(4, 9);
    const spin = roll(-3, 3);
    const pick = roll();
    const kind = pick < 0.17 ? 'potato' : pick < 0.33 ? 'dot' : 'paper';
    scraps.push({ thrown, x, y, vx, vy, at, fall, sway, swaySpeed, phase, flip, spin, kind, color: kind === 'potato' ? i % 6 : i % PAPER.length, size, front: roll() < 0.42 });
  }
  return { unit, digitHeight: tall, greetingY: top + tall + Math.min(h * 0.092, w * 0.1), digits, bursts, scraps };
}

// ===== 장면 =====

type Ctx = CanvasRenderingContext2D;
interface Letter { edge: HTMLCanvasElement; face: HTMLCanvasElement; x: number; left: number; top: number; w: number; h: number }
interface Line { letters: Letter[]; size: number; step: number }

const FONT = '-apple-system, "Segoe UI", "Malgun Gothic", system-ui, sans-serif';

export class Scene {
  private readonly ctx: Ctx;
  private readonly light: Light;
  private readonly plan: ReturnType<typeof makePlan>;
  private readonly greeting: Line;
  private readonly wish: Line;
  private readonly petUnit: number;

  constructor(private readonly request: ShowRequest, private readonly w: number, private readonly h: number, lightCanvas: HTMLCanvasElement, sceneCanvas: HTMLCanvasElement) {
    // 4K 화면에서도 버벅이지 않게 그리는 픽셀 수를 묶는다
    const pixels = Math.min(window.devicePixelRatio || 1, Math.sqrt(4_200_000 / (w * h)));
    for (const canvas of [lightCanvas, sceneCanvas]) {
      canvas.width = Math.round(w * pixels);
      canvas.height = Math.round(h * pixels);
    }
    this.ctx = sceneCanvas.getContext('2d')!;
    this.light = makeLight(lightCanvas, w, h);
    this.plan = makePlan(w, h);
    // 주인공은 화면 높이의 43%, 친구들은 그 절반쯤
    this.petUnit = Math.min((h * 0.43) / 60, (w * 0.37) / 44);

    this.greeting = this.cut(request.greeting, '#fff', 0.055, pixels);
    this.wish = this.cut(request.wish, '#ffe08a', 0.0385, pixels);
  }

  /** 한 줄을 한 글자씩 튀어나올 수 있게 따로 찍어 둔다 */
  private cut(text: string, color: string, step: number, pixels: number): Line {
    const { w, h } = this;
    const base = Math.min(h * 0.082, w * 0.082);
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
    const letters = spots.map(([letter, x]) => this.write(letter, x, font, color, size * 0.17, pixels));
    return { letters, size, step: step * Math.min(1, 8.2 / letters.length) };   // 글자가 많은 영어도 비슷한 시간에 다 나오게
  }

  /** (left, top) 은 글자 가운데(기준선 위 0.35 글자)에서 그림 왼쪽 위까지 */
  private write(text: string, x: number, font: string, color: string, edge: number, pixels: number): Letter {
    const size = parseFloat(font.split(' ')[1]);
    this.ctx.font = font;
    const w = this.ctx.measureText(text).width + edge * 2 + size * 0.2;
    const h = size * 1.5 + edge * 2;
    const paint = (draw: (ctx: Ctx) => void): HTMLCanvasElement => {
      const picture = document.createElement('canvas');
      picture.width = Math.ceil(w * pixels);
      picture.height = Math.ceil(h * pixels);
      const ctx = picture.getContext('2d')!;
      ctx.scale(pixels, pixels);
      ctx.font = font;
      ctx.textAlign = 'center';
      ctx.lineJoin = 'round';
      ctx.lineWidth = edge;
      ctx.strokeStyle = 'rgba(16, 14, 52, 0.85)';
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

  draw(t: number): void {
    const { ctx, light, plan, w, h } = this;
    const ending = 1 - clamp((t - 7.9) / 0.8);
    const fade = clamp(t / 0.45) * ending;

    light.begin(fade);
    for (const burst of plan.bursts) this.drawBurst(burst, t, fade);
    for (const digit of plan.digits) this.drawDigit(digit, t, fade);
    this.drawGiftSparks(t);
    light.end();

    ctx.setTransform(ctx.canvas.width / w, 0, 0, ctx.canvas.height / h, 0, 0);
    ctx.globalAlpha = 1;
    ctx.clearRect(0, 0, w, h);
    for (const scrap of plan.scraps) if (!scrap.front) this.drawScrap(scrap, t, fade);
    this.drawPets(t);
    this.drawGift(t);
    this.drawWords(t);
    for (const scrap of plan.scraps) if (scrap.front) this.drawScrap(scrap, t, ending);
    this.drawHearts(t - WINK_AT);
  }

  // ----- 불꽃 -----

  /** 쏘아 올린 불꽃과 꼬리 (k 는 0 → 1) */
  private rocket(x0: number, y0: number, x1: number, y1: number, k: number, color: number): void {
    if (k <= 0 || k >= 1) return;
    for (let i = 0; i < 14; i++) {
      const q = k - i * 0.022;
      if (q <= 0) break;
      const e = 1 - (1 - q) ** 3;
      this.light.glow(lerp(x0, x1, e) + Math.sin(q * 26) * 1.6, lerp(y0, y1, e), 2.6 * (1 - i / 15) * this.plan.unit, color, 0.95 * (1 - i / 14));
    }
  }

  private drawBurst(burst: Burst, t: number, fade: number): void {
    const u = t - burst.at;
    const { unit } = this.plan;
    this.rocket(burst.x + (this.w / 2 - burst.x) * 0.25, this.h, burst.x, burst.y, (u + 0.6) / 0.6, burst.color);
    if (u < 0 || u > 2.1) return;
    if (u < 0.22) this.light.glow(burst.x, burst.y, lerp(7, 24, u / 0.22) * unit, burst.color, (1 - u / 0.22) * 0.9);

    const willow = burst.kind === 'willow';
    const point = (spark: Spark, at: number): [number, number] => {
      const far = (burst.radius * spark.speed * (1 - Math.exp(-3.4 * at))) / (1 - Math.exp(-3.4));
      return [burst.x + Math.cos(spark.angle) * far, burst.y + Math.sin(spark.angle) * far + burst.radius * (willow ? 0.34 : 0.16) * at * at];
    };
    for (const spark of burst.sparks) {
      if (u > spark.life) continue;
      const life = 1 - u / spark.life;
      const k = life * Math.min(1, 0.12 + u * 5);   // 막 터졌을 때 한곳에 겹쳐 하얀 덩어리로 보이지 않게
      const color = willow ? 0 : spark.speed < 0.6 ? burst.inner : burst.color;
      const [x, y] = point(spark, u);
      const [px, py] = point(spark, Math.max(0, u - (willow ? 0.2 : 0.075)));
      this.light.line(px, py, x, y, (1.1 + life * 1.7) * unit, color, k ** 1.1 * fade);
      this.light.glow(x, y, (1.1 + k * 1.5) * unit, color, k * (0.7 + 0.3 * Math.sin(t * 30 + spark.angle * 9)) * fade);
    }
  }

  private drawDigit(digit: Digit, t: number, fade: number): void {
    const u = t - digit.at;
    const { digitHeight } = this.plan;
    const zoom = Math.max(0.5, digitHeight / 200);
    this.rocket(digit.from, this.h, digit.x, digit.y, (u + 0.7) / 0.7, digit.color);
    if (u < 0) return;
    if (u < 0.3) this.light.glow(digit.x, digit.y, lerp(10, 40, u / 0.3) * zoom, digit.color, 1 - u / 0.3);

    // 2026 → 2027: 숫자들이 왼쪽부터 깡충 뛰고, 불꽃을 맞은 6 이 흩어져 한 바퀴 휙 돌며 7 로 모인다
    const v = t - CHANGE_AT;
    const lift = Math.sin(clamp((v + 0.34 - digit.color * 0.09) / 0.3) * Math.PI) * digitHeight * 0.09;
    const flash = Math.sin(clamp(v / 0.7) * Math.PI);
    const k7 = clamp(v / 0.52);
    const turned = k7 * k7 * (3 - 2 * k7);
    if (digit.changes) {
      this.rocket(this.w / 2, this.h, digit.x, digit.y, (v + 0.55) / 0.55, 0);
      if (v > 0 && v < 0.4) this.light.glow(digit.x, digit.y, lerp(16, 74, v / 0.4) * zoom, digit.color, 1 - v / 0.4);
    }
    for (const dot of digit.dots) {
      const raw = clamp((u - dot.delay) / 0.75);
      const k = raw >= 1 ? 1 : 1 - 2 ** (-10 * raw);
      let x = lerp(digit.x, dot.x, k);
      let y = lerp(digit.y, dot.y, k) - lift;
      let alpha = (0.82 + 0.18 * Math.sin(t * 8 + dot.phase)) * Math.min(1, 0.1 + k * k);
      if (digit.changes && v > 0) {
        const [nx, ny] = dot.next ?? [dot.x, dot.y];
        const spread = dot.next ? 1 + Math.sin(k7 * Math.PI) * 0.75 : 1 + 2.6 * (1 - Math.exp(-4 * v));
        const dx = (lerp(dot.x, nx, turned) - digit.x) * spread;
        const dy = (lerp(dot.y, ny, turned) - digit.y) * spread;
        const angle = dot.next ? turned * TURN : v * 2.4;
        x = digit.x + dx * Math.cos(angle) - dy * Math.sin(angle);
        y = digit.y + dx * Math.sin(angle) + dy * Math.cos(angle) - lift;
        if (!dot.next) {   // 남는 점은 불똥이 되어 날아간다
          y += 150 * v * v * zoom;
          alpha *= 1 - clamp(v / 0.75);
        }
      }
      const falling = t - dot.fallAt;   // 끝날 때는 반짝이가 되어 흘러내린다
      if (falling > 0) {
        x += dot.drift * falling;
        y += 85 * falling * falling * zoom;
        alpha *= 1 - clamp(falling / 0.95);
      }
      this.light.glow(x, y, lerp(3.6, 2.55, k) * zoom * (1 + flash * 0.35), digit.color, alpha * fade);
    }
  }

  // ----- 선물 상자: 누른 자리에서 뚜껑이 날아가며 반짝인다 -----

  private drawGiftSparks(t: number): void {
    if (t >= 0.7) return;
    const { gift } = this.request;
    const k = 1 - (1 - clamp(t / 0.6)) ** 3;
    for (let i = 0; i < 22; i++) {
      const angle = (i / 22) * TURN;
      const far = k * (50 + (i % 3) * 26);
      this.light.glow(gift.x + Math.cos(angle) * far, gift.y - 15 + Math.sin(angle) * far + k * k * 16, 2.8 * (1 - k) + 0.4, i % 6, 1 - k);
    }
  }

  private drawGift(t: number): void {
    const { ctx } = this;
    const { gift } = this.request;
    const shrink = 1 - clamp((t - 0.22) / 0.2);
    if (shrink <= 0) return;
    const open = 1 - (1 - clamp((t - 0.05) / 0.4)) ** 3;
    ctx.save();
    ctx.translate(gift.x, gift.y);
    ctx.scale(BOX_SCALE * shrink, BOX_SCALE * shrink);
    drawBox(ctx);
    ctx.restore();
    ctx.save();
    ctx.translate(gift.x + open * 9 * BOX_SCALE, gift.y - (LID_Y + open * 30) * BOX_SCALE * shrink);
    ctx.rotate(open * 0.9);
    ctx.scale(BOX_SCALE * shrink, BOX_SCALE * shrink);
    drawLid(ctx);
    ctx.restore();
  }

  // ----- 색종이와 꼬마 감자 -----

  private drawScrap(scrap: Scrap, t: number, alpha: number): void {
    const u = t - scrap.at;
    if (u < 0 || alpha <= 0.01) return;
    const e = (1 - Math.exp(-2.1 * u)) / 2.1;   // 쏘아 올린 힘은 금방 빠진다
    const x = scrap.x + (scrap.thrown ? scrap.vx * e : 0) + Math.sin(u * scrap.swaySpeed + scrap.phase) * scrap.sway * Math.min(1, u);
    const y = scrap.y - (scrap.thrown ? scrap.vy * e : 0) + scrap.fall * u * (scrap.thrown ? Math.min(1, u * 0.8) : 1);
    if (y < -40 || y > this.h + 30) return;
    const { ctx } = this;
    const zoom = scrap.size * (scrap.front ? 1.25 : 1);
    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.translate(x, y);
    ctx.rotate(scrap.phase + u * scrap.spin);
    ctx.scale(zoom, zoom);
    if (scrap.kind === 'potato') {
      circle(ctx, BODY_COLORS[scrap.color], 0, 0, 8, 6.8);
      for (const side of [-2.4, 2.4]) {
        circle(ctx, '#fff', side, -1, 1.9);
        circle(ctx, '#262626', side + 0.2, -0.9, 0.95);
      }
    } else {
      const facing = Math.cos(u * scrap.flip + scrap.phase);   // 팔랑팔랑 뒤집힌다
      ctx.scale(1, Math.max(0.12, Math.abs(facing)));
      const color = (facing < 0 ? PAPER_BACK : PAPER_FRONT)[scrap.color];
      if (scrap.kind === 'dot') {
        circle(ctx, color, 0, 0, 4.4);
      } else {
        ctx.fillStyle = color;
        ctx.fillRect(-3.8, -6, 7.6, 12);
      }
    }
    ctx.restore();
  }

  // ----- 펫 -----

  private drawPets(t: number): void {
    const { ctx, w, h, petUnit: unit } = this;
    const { cast } = this.request;
    const frame = t * 15;   // 앱과 같은 박자 (1초에 15칸)
    for (let i = cast.length - 1; i > 0; i--) {   // 뒤쪽 친구부터 앞으로, 주인공이 맨 앞
      const size = unit * (i < 3 ? 0.56 : 0.48);
      const away = 44 * unit * 0.86 * (i < 3 ? 1.02 : 1.66);
      if (away > w / 2 + 30 * size) continue;   // 좁은 화면에서는 가운데 셋만
      this.jump(cast[i], t, 0.95 + (i - 1) * 0.12, frame + (i - 1) * 5.3, 13, 62, w / 2 + (i % 2 === 0 ? 1 : -1) * away, size);
    }

    const grown = clamp((t - 0.12) / 0.3) * (1 - clamp((t - 0.58) / 0.14));   // 주인공이 나올 자리에 싹이 먼저 돋는다
    if (grown > 0) {
      ctx.save();
      ctx.translate(w / 2, h);
      ctx.rotate(-Math.sin(t * 38) * 0.05);
      ctx.scale(unit * 1.8 * grown, unit * 1.8 * grown);
      ctx.translate(-48, -60);
      drawBigSprout(ctx, 1);
      ctx.restore();
    }

    const wink = t - WINK_AT;
    const over = clamp((wink - 0.92) / 0.12);
    const closed = clamp(wink / 0.1) * (1 - over);
    const tilt = 0.075 * clamp(wink / 0.16) * (1 - clamp((wink - 0.92) / 0.2));   // 윙크하는 쪽으로 갸우뚱
    this.jump(cast[0], t, 0.6, (t - clamp(wink, 0, WINK_FOR)) * 15, 8, 66, w / 2, unit, closed, tilt);
  }

  /** 용수철처럼 튀어나와서, 앱의 '기뻐하기' 박자 그대로 작게·크게 번갈아 뛰다가 도로 들어간다 */
  private jump(look: PetLook, t: number, start: number, frame: number, hop: number, depth: number, x: number, unit: number, wink = 0, tilt = 0): void {
    const u = t - start;
    const leaving = clamp((t - 7.55) / 0.5);
    if (u < 0 || leaving >= 1) return;
    const out = 1 - Math.exp(-5.4 * u) * Math.cos(11.5 * u) - leaving * leaving * 1.3;
    const big = Math.floor((frame * 0.4) / Math.PI) % 2 === 1 ? 1 : 0.25;
    const lift = Math.abs(Math.sin(frame * 0.4)) * hop * big * clamp((u - 0.7) / 0.3);
    const { ctx } = this;
    ctx.save();
    ctx.translate(x, this.h - 2 + ((1 - out) * depth - lift) * unit);
    ctx.rotate(-tilt);
    ctx.scale(unit, unit);
    ctx.translate(-48, -60);   // 펫 창 좌표에서 발끝 가운데
    drawBigPet(ctx, look, frame, wink);
    ctx.restore();
  }

  /** 감은 눈에서 하트가 뿅 튀어나와 둥실 떠오른다 */
  private drawHearts(u: number): void {
    if (u < 0 || u > 1.55) return;
    const { ctx, petUnit: unit } = this;
    const spots = [[0.12, -31, 50, 0.24, 1.25], [0.32, -42, 45, 0.5, 0.66], [0.46, -39, 61, -0.12, 0.52]];
    for (const [at, x, y, tilt, size] of spots) {
      const v = u - at;
      if (v < 0) continue;
      const k = clamp(v / 0.3);
      const out = 1 - (1 - k) ** 3;
      const zoom = Math.max(0.01, pop(k) * (1 + 0.05 * Math.sin(v * 11))) * unit * size;
      ctx.save();
      ctx.globalAlpha = 1 - clamp((u - 1.15) / 0.4);
      ctx.translate(this.w / 2 + lerp(-9, x, out) * unit, this.h - 2 - (lerp(38, y, out) + v * 6) * unit);
      ctx.rotate(-(tilt + Math.sin(v * 5) * 0.08));
      ctx.scale(zoom, zoom);
      drawHeart(ctx);
      ctx.restore();
    }
  }

  // ----- 글자 -----

  /** 올해 인사가 위로 날아가고, 그 자리에 내년 인사가 튀어나온다 */
  private drawWords(t: number): void {
    this.drawLine(this.greeting, t, 2.15, CHANGE_AT);
    this.drawLine(this.wish, t, CHANGE_AT + 0.14);
  }

  /** from 부터 한 글자씩 튀어나오고, goneFrom 부터 한 글자씩 위로 날아간다 */
  private drawLine(line: Line, t: number, from: number, goneFrom = Infinity): void {
    const { ctx, plan } = this;
    const leaving = 1 - clamp((t - 7.35) / 0.45);
    const y = plan.greetingY - this.greeting.size * 0.35;   // 글자 가운데 높이
    for (const layer of ['edge', 'face'] as const) {   // 테두리를 먼저 다 깔아야 옆 글자를 파먹지 않는다
      line.letters.forEach((letter, i) => {
        const k = clamp((t - from - i * line.step) / 0.34);
        const gone = clamp((t - goneFrom - i * line.step * 0.3) / 0.22);
        const alpha = clamp(k * 3) * (1 - gone) * leaving;
        if (alpha <= 0.01) return;
        const wave = Math.sin(t * 5 + i * 0.7) * plan.digitHeight * 0.01 * clamp(t - from - 0.85);
        const zoom = Math.max(0.01, pop(k)) * (1 - gone * 0.3);
        ctx.save();
        ctx.globalAlpha = alpha;
        ctx.translate(letter.x, y + wave - gone * gone * line.size * 0.9);
        ctx.scale(zoom, zoom);
        ctx.drawImage(letter[layer], letter.left, letter.top, letter.w, letter.h);
        ctx.restore();
      });
    }
  }
}

function circle(ctx: Ctx, color: string, x: number, y: number, rx: number, ry = rx): void {
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.ellipse(x, y, rx, ry, 0, 0, TURN);
  ctx.fill();
}

// ===== 메인 프로세스와 주고받기: 요청 → 준비됨 → (창이 뜨면) 시작 → 보임 → 끝 =====

const bridge = window.newYearBridge;
if (bridge) {
  bridge.onRequest((request) => {
    const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const length = still ? STILL_EACH * 2 : LENGTH;
    const scene = new Scene(request, window.innerWidth, window.innerHeight,
      document.getElementById('light') as HTMLCanvasElement, document.getElementById('scene') as HTMLCanvasElement);
    scene.draw(still ? STILLS[0] : 0);
    document.body.style.opacity = still ? '0' : '1';

    bridge.onGo(() => {
      let startedAt = 0;
      let shown = false;
      const step = (now: number): void => {
        startedAt ||= now;
        const t = (now - startedAt) / 1000;
        if (t > 0.05 && !shown) {   // 몇 장면 지나면 확실히 화면에 나와 있다
          shown = true;
          bridge.shown();
        }
        if (t >= length) {
          bridge.done();
          return;
        }
        scene.draw(still ? STILLS[t < STILL_EACH ? 0 : 1] : t);
        if (still) document.body.style.opacity = String(clamp(t / 0.4) * (1 - clamp((t - length + 0.6) / 0.6)));
        requestAnimationFrame(step);
      };
      requestAnimationFrame(step);
    });
    bridge.ready();
  });
}

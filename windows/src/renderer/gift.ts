/**
 * 펫 머리 위 선물 상자(새해에는 복주머니) + "눌러 봐!" 말풍선 — NewYear.swift GiftView 포팅.
 * 창 자리는 메인(main/newyear.ts)이 펫을 따라 옮긴다.
 */

import { drawBubble } from './bubble-art.js';
import { BOX_SCALE, drawBox, drawLid, drawPouch, GiftLook, LID_Y } from './newyear-art.js';

const BUBBLE_HEIGHT = 38;
const BOX_FLOOR = 5;   // 창 바닥에서 상자 바닥까지 (main/newyear.ts 와 같은 값)

const canvas = document.getElementById('gift') as HTMLCanvasElement;
const ctx = canvas.getContext('2d')!;

let look: GiftLook = { surprise: 'gift', label: '', skin: 'basic' };
let time = 0;
let zoom = 0;          // 처음엔 0 에서 뿅 하고 커진다
let hovered = false;
let opening = false;   // 눌렀다 — 장면 창이 뜰 때까지 상자가 덜컹거린다

window.newYearBridge.onLook((next) => { look = next; });
document.addEventListener('mouseenter', () => { hovered = true; });
document.addEventListener('mouseleave', () => { hovered = false; });
document.addEventListener('contextmenu', (e) => e.preventDefault());
document.addEventListener('mousedown', (e) => {
  if (e.button !== 0 || opening) return;
  opening = true;
  window.newYearBridge.open();
  setTimeout(() => { opening = false; }, 8000);   // 장면이 끝내 안 떴으면 다시 누를 수 있게
});

setInterval(draw, 1000 / 15);

/** 2초에 한 번쯤 달그락거리고, 마우스를 올리면 살짝 커진다 */
function draw(): void {
  time += 1 / 15;
  zoom += ((hovered ? 1.14 : 1) - zoom) * 0.35;

  const w = window.innerWidth;
  const h = window.innerHeight;
  const pixels = window.devicePixelRatio || 1;
  canvas.width = Math.round(w * pixels);   // 크기를 다시 넣으면 지워지기도 한다
  canvas.height = Math.round(h * pixels);
  ctx.scale(pixels, pixels);

  drawBubble(ctx, w, BUBBLE_HEIGHT, look.skin);
  ctx.font = '500 12px -apple-system, "Segoe UI", system-ui, sans-serif';
  ctx.fillStyle = 'rgb(51, 51, 51)';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(look.label, w / 2, (BUBBLE_HEIGHT - 8) / 2 + 0.5);

  const beat = time % 1.9;
  const wiggle = opening ? Math.sin(time * 40) * 0.16 : beat < 0.6 ? Math.sin(beat * 21) * 0.14 * (1 - beat / 0.6) : 0;
  ctx.translate(w / 2, h - BOX_FLOOR - Math.sin(time * 3) * 1.6);
  ctx.rotate(-wiggle);
  ctx.scale(BOX_SCALE * zoom, BOX_SCALE * zoom);
  if (look.surprise === 'sunrise') {
    drawPouch(ctx);
    return;
  }
  drawBox(ctx);
  ctx.translate(0, -LID_Y);
  drawLid(ctx);
}

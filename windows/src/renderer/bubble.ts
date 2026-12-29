/**
 * Speech bubble renderer — SpeechBubble.swift 포팅 (그림은 bubble-art.ts)
 */

import { drawBubble, PetSkin } from './bubble-art.js';

declare global {
  interface Window {
    bubbleBridge: {
      onShow: (cb: (data: { text: string; skin: PetSkin }) => void) => void;
    };
  }
}

const canvas = document.getElementById('bg') as HTMLCanvasElement;
const textEl = document.getElementById('text') as HTMLDivElement;
const ctx = canvas.getContext('2d')!;

let currentSkin: PetSkin = 'basic';

function resize(): void {
  canvas.width = window.innerWidth;
  canvas.height = window.innerHeight;
  draw();
}

window.addEventListener('resize', resize);

if (window.bubbleBridge) {
  window.bubbleBridge.onShow(({ text, skin }) => {
    currentSkin = skin;
    textEl.textContent = text;
    resize();
  });
}

function draw(): void {
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  drawBubble(ctx, canvas.width, canvas.height, currentSkin);
}

resize();

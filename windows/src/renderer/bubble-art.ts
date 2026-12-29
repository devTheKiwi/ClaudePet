/**
 * 말풍선 그림 — SpeechBubble.swift SpeechBubbleView.draw() 포팅.
 * 펫 말풍선(bubble.ts)과 선물 상자(gift.ts)가 같이 쓴다. 꼬리는 아래쪽 가운데.
 */

export type PetSkin = 'basic' | 'spring' | 'summer' | 'autumn' | 'winter';

export function drawBubble(ctx: CanvasRenderingContext2D, w: number, h: number, skin: PetSkin): void {
  const tailHeight = 8;
  const bubbleRect = {
    x: 2,
    y: 2,
    w: w - 4,
    h: h - tailHeight - 4,
  };

  // 색상
  let bgColor: string;
  let borderColor: string;
  let tailColor: string;

  if (skin === 'spring') {
    bgColor = 'rgb(255, 242, 245)';
    borderColor = 'rgb(242, 191, 204)';
    tailColor = bgColor;
  } else if (skin === 'summer') {
    bgColor = 'rgb(235, 248, 255)';
    borderColor = 'rgb(178, 224, 247)';
    tailColor = bgColor;
  } else if (skin === 'autumn') {
    bgColor = 'rgb(255, 247, 230)';
    borderColor = 'rgb(232, 194, 130)';
    tailColor = bgColor;
  } else if (skin === 'winter') {
    bgColor = 'rgb(230, 237, 255)';
    borderColor = 'rgb(180, 194, 238)';
    tailColor = bgColor;
  } else {
    bgColor = 'rgb(255, 255, 255)';
    borderColor = 'rgb(217, 217, 217)';
    tailColor = 'rgb(255, 255, 255)';
  }

  // 그림자
  ctx.fillStyle = 'rgba(0, 0, 0, 0.12)';
  roundedRectPath(ctx, bubbleRect.x, bubbleRect.y + 1, bubbleRect.w, bubbleRect.h, 12);
  ctx.fill();

  // 배경
  ctx.fillStyle = bgColor;
  roundedRectPath(ctx, bubbleRect.x, bubbleRect.y, bubbleRect.w, bubbleRect.h, 12);
  ctx.fill();

  // 테두리
  ctx.strokeStyle = borderColor;
  ctx.lineWidth = 1;
  ctx.stroke();

  // 꼬리 (삼각형) — 말풍선 아래쪽 중앙
  const tailCenterX = w / 2;
  const tailY = bubbleRect.y + bubbleRect.h;
  ctx.fillStyle = tailColor;
  ctx.beginPath();
  ctx.moveTo(tailCenterX - 6, tailY - 1);
  ctx.lineTo(tailCenterX, tailY + tailHeight);
  ctx.lineTo(tailCenterX + 6, tailY - 1);
  ctx.closePath();
  ctx.fill();

  // 꼬리 테두리 (양쪽 선만)
  ctx.strokeStyle = borderColor;
  ctx.beginPath();
  ctx.moveTo(tailCenterX - 6, tailY - 1);
  ctx.lineTo(tailCenterX, tailY + tailHeight);
  ctx.lineTo(tailCenterX + 6, tailY - 1);
  ctx.lineWidth = 1;
  ctx.stroke();
}

function roundedRectPath(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number): void {
  ctx.beginPath();
  if (typeof (ctx as any).roundRect === 'function') {
    (ctx as any).roundRect(x, y, w, h, r);
  } else {
    const rr = Math.min(r, w / 2, h / 2);
    ctx.moveTo(x + rr, y);
    ctx.lineTo(x + w - rr, y);
    ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
    ctx.lineTo(x + w, y + h - rr);
    ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
    ctx.lineTo(x + rr, y + h);
    ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
    ctx.lineTo(x, y + rr);
    ctx.quadraticCurveTo(x, y, x + rr, y);
    ctx.closePath();
  }
}

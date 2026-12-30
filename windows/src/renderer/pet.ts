// 모듈화 (declare global 사용 위해 ES 모듈로 만듦)
export {};

/**
 * Pet renderer — PetWindow.swift PetView.draw() 의 1:1 포팅
 *
 * 좌표계 주의:
 *   macOS Cocoa: y축이 위로 증가 (origin = bottom-left)
 *   HTML Canvas: y축이 아래로 증가 (origin = top-left)
 *
 * 해결: ctx.translate(0, height) + ctx.scale(1, -1) 로 좌표계를 뒤집어서
 *      Swift draw() 코드의 좌표/수식을 그대로 사용 가능하게 만든다.
 *      텍스트만 별도 처리 (그렇지 않으면 거꾸로 출력됨).
 */

// ===== Types =====

type PetState = 'idle' | 'walkingLeft' | 'walkingRight' | 'jumping' | 'happy' | 'excited';
type ClaudeStatus = 'notRunning' | 'idle' | 'working' | 'waitingForPermission';
type PetMode = 'code' | 'desktop';
type PetSkin = 'basic' | 'spring' | 'summer' | 'autumn' | 'winter';
type WinterHat = 'santa' | 'earmuffs';   // 겨울 에디션 세션 펫 모자 (main/winter-hat.ts 와 같음)

interface PetColor {
  body: string;
  bodyDark: string;
  foot: string;
}

interface Petal {
  x: number;
  y: number;
  size: number;
  speed: number;
  swayPhase: number;
  rotation: number;
  alpha: number;
}

// ===== Color Palette (PetWindow.swift PetColor.palette 와 동일) =====

const PALETTE: PetColor[] = [
  // Claude orange
  { body: 'rgb(217, 120, 87)',  bodyDark: 'rgb(184, 97, 66)',  foot: 'rgb(166, 84, 56)' },
  // Blue
  { body: 'rgb(97, 148, 217)',  bodyDark: 'rgb(71, 115, 184)', foot: 'rgb(56, 97, 158)' },
  // Green
  { body: 'rgb(102, 191, 115)', bodyDark: 'rgb(77, 153, 89)',  foot: 'rgb(61, 128, 71)' },
  // Purple
  { body: 'rgb(166, 115, 209)', bodyDark: 'rgb(133, 87, 173)', foot: 'rgb(107, 71, 148)' },
  // Pink
  { body: 'rgb(217, 107, 148)', bodyDark: 'rgb(184, 82, 117)', foot: 'rgb(153, 66, 97)' },
  // Teal
  { body: 'rgb(82, 184, 179)',  bodyDark: 'rgb(61, 148, 143)', foot: 'rgb(46, 122, 117)' },
];

const EYE_WHITE = 'rgb(255, 255, 255)';
const PUPIL_COLOR = 'rgb(38, 38, 38)';

// ===== State =====

// 펫 창(pet.html)에서는 #pet 에 그린다. 화면 전체 장면(show.ts)은 #pet 없이 이 그림만 빌려 쓴다 (drawBigPet).
const canvas = document.getElementById('pet') as HTMLCanvasElement | null;
let ctx = canvas?.getContext('2d') as CanvasRenderingContext2D;
const W = 96;
const H = 64;

let colorIndex = 0;
let color: PetColor = PALETTE[0];
let state: PetState = 'idle';
let claudeStatus: ClaudeStatus = 'notRunning';
let petMode: PetMode = 'code';
let skin: PetSkin = 'basic';
let winterHat: WinterHat = 'santa';
let workingSeconds = 0;
let showTimer = true;
let animationFrame = 0;
let showsParticles = true;   // 꽃잎·비눗방울·낙엽·눈을 같이 그릴지 (크게 찍을 때는 색종이가 대신해서 뺀다)
let face = { left: 0, right: 0, asleep: false, bow: 0 };   // 크게 찍을 때의 얼굴 (바탕화면 펫은 늘 이대로)

// 봄 에디션 파티클
const petals: Petal[] = [];
const MAX_PETALS = 8;

// 여름 에디션 파티클 (떠오르는 비눗방울)
const bubbles: Petal[] = [];
const MAX_BUBBLES = 8;

// 가을 에디션 파티클 (떨어지는 낙엽)
const leaves: Petal[] = [];
const MAX_LEAVES = 8;

// 겨울 에디션 파티클 (내리는 눈)
const snowflakes: Petal[] = [];
const MAX_SNOWFLAKES = 8;

// 행동 타이머
let behaviorTimeoutId: number | null = null;
let stateTimeoutId: number | null = null;

// ===== IPC bridge (preload 에서 노출) =====

declare global {
  interface Window {
    petBridge: {
      onState: (cb: (data: PetStateUpdate) => void) => void;
      onSetState: (cb: (newState: PetState) => void) => void;
      onStage: (cb: (kind: 'enter' | 'exit') => void) => void;
      moveBy: (dx: number) => void;
      dragBy: (dx: number, dy: number) => void;
      dragEnd: () => void;
      onClick: () => void;
      onDoubleClick: () => void;
      onRightClick: (x: number, y: number) => void;
    };
  }
}

interface PetStateUpdate {
  colorIndex?: number;
  claudeStatus?: ClaudeStatus;
  petMode?: PetMode;
  skin?: PetSkin;
  winterHat?: WinterHat;
  workingSeconds?: number;
  showTimer?: boolean;
}

if (window.petBridge) {
  window.petBridge.onState((data) => {
    if (data.colorIndex !== undefined) {
      colorIndex = data.colorIndex;
      color = PALETTE[colorIndex] || PALETTE[0];
    }
    if (data.claudeStatus !== undefined) claudeStatus = data.claudeStatus;
    if (data.petMode !== undefined) petMode = data.petMode;
    if (data.skin !== undefined) skin = data.skin;
    if (data.winterHat !== undefined) winterHat = data.winterHat;
    if (data.workingSeconds !== undefined) workingSeconds = data.workingSeconds;
    if (data.showTimer !== undefined) showTimer = data.showTimer;
  });

  window.petBridge.onSetState((newState) => {
    setPetState(newState);
  });

  window.petBridge.onStage((kind) => playStage(kind));
}

// ===== Mouse Events =====
//
// 클릭과 드래그를 임계값으로 구분:
//   - mousedown 시 시작점 기록
//   - mousemove 누적 거리 > DRAG_THRESHOLD 이면 드래그 모드로 전환
//   - mouseup 시 드래그 모드면 클릭 무시, 아니면 single/double 클릭 처리

let lastClickTime = 0;
let mouseDownAt = 0;
let isDragging = false;
let dragAccumDx = 0;
let dragAccumDy = 0;
const DRAG_THRESHOLD = 4;

canvas?.addEventListener('mousedown', (e) => {
  if (e.button === 2) {
    // 우클릭
    window.petBridge?.onRightClick(e.screenX, e.screenY);
    return;
  }
  if (e.button === 0) {
    mouseDownAt = Date.now();
    isDragging = false;
    dragAccumDx = 0;
    dragAccumDy = 0;
  }
});

canvas?.addEventListener('mousemove', (e) => {
  if (mouseDownAt === 0) return;
  // movementX/Y 는 마지막 mousemove 이후 이동량
  dragAccumDx += e.movementX;
  dragAccumDy += e.movementY;
  if (!isDragging && Math.abs(dragAccumDx) + Math.abs(dragAccumDy) > DRAG_THRESHOLD) {
    isDragging = true;
  }
  if (isDragging) {
    window.petBridge?.dragBy(e.movementX, e.movementY);
  }
});

window.addEventListener('mouseup', (e) => {
  if (mouseDownAt === 0) return;
  if (e.button !== 0) {
    mouseDownAt = 0;
    return;
  }

  if (isDragging) {
    // 드래그 종료 — 클릭 처리 안 함
    window.petBridge?.dragEnd();
  } else {
    // 클릭/더블클릭 처리
    const now = Date.now();
    if (now - lastClickTime < 300) {
      window.petBridge?.onDoubleClick();
      lastClickTime = 0;
    } else {
      window.petBridge?.onClick();
      lastClickTime = now;
    }
  }

  mouseDownAt = 0;
  isDragging = false;
});

canvas?.addEventListener('contextmenu', (e) => e.preventDefault());

// ===== Behavior Logic (PetView 행동 로직 포팅) =====

function setPetState(newState: PetState): void {
  state = newState;
  if (stateTimeoutId !== null) {
    clearTimeout(stateTimeoutId);
    stateTimeoutId = null;
  }

  if (newState === 'jumping' || newState === 'happy' || newState === 'excited') {
    stateTimeoutId = window.setTimeout(() => {
      scheduleBehavior();
    }, 3000);
  }
}

function scheduleBehavior(): void {
  if (behaviorTimeoutId !== null) clearTimeout(behaviorTimeoutId);
  const delay = 2000 + Math.random() * 3000; // 2~5초
  behaviorTimeoutId = window.setTimeout(pickRandomBehavior, delay);
}

function pickRandomBehavior(): void {
  // 대기 40% · 오른쪽 30% · 왼쪽 30% (예전엔 *11 이라 왼쪽이 4/11 로 더 자주 나왔다)
  const roll = Math.floor(Math.random() * 10);
  if (roll < 4) {
    state = 'idle';
  } else if (roll < 7) {
    state = 'walkingRight';
  } else {
    state = 'walkingLeft';
  }

  const duration = 3000 + Math.random() * 5000; // 3~8초
  if (behaviorTimeoutId !== null) clearTimeout(behaviorTimeoutId);
  behaviorTimeoutId = window.setTimeout(pickRandomBehavior, duration);
}

// ===== Animation Loop (15 FPS, Swift 와 동일) =====

if (canvas) {
  setInterval(tick, 1000 / 15);
  scheduleBehavior();
}

function tick(): void {
  animationFrame++;

  // 등장·퇴장 중(과 솟아난 뒤 잠깐)에는 걷지 않는다
  if (stage || performance.now() < holdUntil) {
    if (state === 'walkingLeft' || state === 'walkingRight') state = 'idle';
  }

  // 1·2px 번갈아 걷기 (평균 1.5). 1.5 를 보내면 메인의 Math.round 가 오른쪽 2·왼쪽 1 로 바꿔 한쪽으로 쏠렸다.
  const step = animationFrame % 2 === 0 ? 1 : 2;
  if (state === 'walkingLeft') {
    window.petBridge?.moveBy(-step);
  } else if (state === 'walkingRight') {
    window.petBridge?.moveBy(step);
  }

  draw();
}

// ===== 등장·퇴장 (PetView.playEnter / playExit 포팅) =====
//
// 연말 선물 장면이 도는 동안 바탕화면 펫은 땅속에 들어가 있는다. 창 아래로 내려간 부분은 잘려서 땅속으로 들어가는 것처럼 보인다.

let stage: { kind: 'enter' | 'exit' } | null = null;
let stageOffset = 0;   // 위로 +, 아래(땅속)로 -
let sproutScale = 0;   // 0 = 싹 없음, 1 = 다 자람
let holdUntil = 0;

function playStage(kind: 'enter' | 'exit'): void {
  const mine = { kind };
  stage = mine;
  const since = performance.now();
  const step = (): void => {
    if (stage !== mine) return;
    const t = Math.min(1, (performance.now() - since) / 1400);
    if (kind === 'exit') {
      if (t < 0.2) stageOffset = 8 * Math.sin((t / 0.2) * Math.PI);          // 살짝 뛰기
      else if (t < 0.55) stageOffset = -H * ((t - 0.2) / 0.35) ** 2;         // 땅속으로(가속)
      else stageOffset = -H;
      const k = (t - 0.5) / 0.5;                                             // 그 자리에 싹이 돋았다가 시듦
      sproutScale = k < 0 ? 0 : k < 0.4 ? k / 0.4 : Math.max(0, 1 - (k - 0.4) / 0.6);
    } else if (t < 0.45) {                                                   // 싹이 돋아 자람(살짝 넘쳤다 자리잡기)
      const k = t / 0.45;
      sproutScale = Math.min(1.08, k * 1.2) - Math.max(0, k - 0.85) * 0.5;
      stageOffset = -H;
    } else if (t < 0.8) {                                                    // 감자가 솟아오름(감속), 싹은 사라짐
      const k = (t - 0.45) / 0.35;
      sproutScale = Math.max(0, 1 - k * 1.5);
      stageOffset = -H * (1 - k) ** 2 + 6 * k;
    } else {                                                                 // 6px 위에서 제자리로 튕겨 내려앉기
      sproutScale = 0;
      stageOffset = 6 * Math.cos((((t - 0.8) / 0.2) * Math.PI) / 2);
    }
    draw();
    if (t < 1) {
      requestAnimationFrame(step);
    } else if (kind === 'enter') {   // 퇴장은 다시 나올 때까지 땅속에 그대로 있는다
      stage = null;
      stageOffset = 0;
      holdUntil = performance.now() + 800;
    }
  };
  step();
}

/** 땅에서 돋은 싹: 줄기 하나와 잎 두 장 */
function drawSprout(scale: number): void {
  if (scale <= 0.01) return;
  ctx.save();
  ctx.translate(W / 2, H - 4);
  ctx.scale(scale, scale);
  // 흙 둔덕
  ctx.fillStyle = 'rgb(115, 82, 51)';
  ctx.beginPath();
  ctx.ellipse(0, 0, 10, 3, 0, 0, Math.PI * 2);
  ctx.fill();
  // 줄기
  ctx.strokeStyle = 'rgb(61, 140, 61)';
  ctx.lineWidth = 2;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(0, -1);
  ctx.quadraticCurveTo(2, -7, 0, -14);
  ctx.stroke();
  // 잎 두 장
  ctx.fillStyle = 'rgb(92, 184, 84)';
  for (const dir of [-1, 1]) {
    ctx.beginPath();
    ctx.moveTo(0, -13);
    ctx.quadraticCurveTo(dir * 3, -21, dir * 10, -18);
    ctx.quadraticCurveTo(dir * 7, -11, 0, -13);
    ctx.fill();
  }
  ctx.restore();
}

// ===== 크게 찍기 (연말 선물 장면) =====

export interface PetLook {
  color: number;
  mode: PetMode;
  hat: WinterHat;
  skin: PetSkin;
}

export interface Face {
  left: number;      // 왼쪽 눈이 감긴 정도 (0 = 뜸, 1 = 감음)
  right: number;
  asleep: boolean;   // 감은 눈: 자는 눈(◡), 아니면 웃는 눈(◠)
  bow: number;       // 고개 숙인 정도 (0 ~ 1). 얼굴이 아래로 내려간다
}

export const BODY_COLORS = PALETTE.map((c) => c.body);

/**
 * 바탕화면 펫과 같은 그림을 다른 캔버스에 원하는 순간의 모습으로 그린다.
 * 좌표는 펫 창 그대로(가로 가운데 48, 발끝 60)이고, 크기와 자리는 부르는 쪽이 target 에 맞춰 둔다.
 */
export function drawBigPet(target: CanvasRenderingContext2D, look: PetLook, frame: number, looks: Partial<Face> = {}, mood: PetState = 'happy'): void {
  ctx = target;
  color = PALETTE[look.color] || PALETTE[0];
  petMode = look.mode;
  winterHat = look.hat;
  skin = look.skin;
  state = mood;
  animationFrame = frame;
  face = { left: 0, right: 0, asleep: false, bow: 0, ...looks };
  showTimer = false;
  showsParticles = false;
  drawPet();
}

export function drawBigSprout(target: CanvasRenderingContext2D, scale: number): void {
  ctx = target;
  drawSprout(scale);
}

// ===== Drawing (PetView.draw 1:1 포팅) =====

function draw(): void {
  // Clear
  ctx.save();
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.clearRect(0, 0, W, H);
  ctx.restore();

  drawSprout(sproutScale);
  if (stageOffset <= -H) return;   // 땅속
  ctx.save();
  ctx.translate(0, -stageOffset);
  drawPet();
  ctx.restore();
}

function drawPet(): void {
  // Cocoa 좌표계로 뒤집기 (origin = bottom-left, y축 위로)
  ctx.save();
  ctx.translate(0, H);
  ctx.scale(1, -1);

  const centerX = W / 2;
  const baseY = 4;

  let bounceY: number;
  let footOffset: number;

  switch (state) {
    case 'idle':
      bounceY = Math.sin(animationFrame * 0.2) * 2;
      footOffset = 0;
      break;
    case 'walkingLeft':
    case 'walkingRight':
      bounceY = Math.abs(Math.sin(animationFrame * 0.3)) * 3;
      footOffset = Math.sin(animationFrame * 0.6) * 3;
      break;
    case 'jumping': {
      const jumpPhase = (animationFrame % 30) / 30.0;
      bounceY = Math.sin(jumpPhase * Math.PI) * 15;
      footOffset = 0;
      break;
    }
    case 'happy':
      bounceY = Math.abs(Math.sin(animationFrame * 0.4)) * 5;
      footOffset = Math.sin(animationFrame * 0.8) * 2;
      break;
    case 'excited':
      bounceY = Math.sin(animationFrame * 0.5) * 3;
      footOffset = Math.cos(animationFrame * 0.5) * 2;
      break;
  }

  const bodyY = baseY + 10 + bounceY;

  // === 발 ===
  ctx.fillStyle = color.foot;
  const leftFootX = centerX - 14 + footOffset;
  const rightFootX = centerX + 6 - footOffset;
  const footY = baseY + bounceY;

  fillRoundRect(leftFootX, footY, 8, 10, 3);
  fillRoundRect(rightFootX, footY, 8, 10, 3);

  // === 여름: 튜브 뒤쪽 (몸 뒤로) ===
  if (skin === 'summer') {
    drawSummerTubeBack(centerX, bodyY);
  }

  // === 가을·겨울: 목도리 뒤쪽 (목 뒤로). 겨울 데스크톱 펫(루돌프)은 방울 목걸이 뒤쪽 ===
  if (skin === 'autumn') {
    drawScarfBack(centerX, bodyY, AUTUMN_SCARF_STRIPES);
  }
  const isRudolph = skin === 'winter' && petMode === 'desktop';
  if (skin === 'winter') {
    if (isRudolph) drawRudolphCollar(centerX, bodyY, true);
    else drawScarfBack(centerX, bodyY, WINTER_SCARF_STRIPES);
  }

  // === 몸통 ===
  ctx.fillStyle = color.body;
  const bodyWidth = 40;
  const bodyHeight = 30;
  const bodyX = centerX - bodyWidth / 2;
  fillRoundRect(bodyX, bodyY, bodyWidth, bodyHeight, 13); // 14x12 평균

  // === 머리 ===
  const headWidth = 32;
  const headHeight = 18;
  const headX = centerX - headWidth / 2;
  const headY = bodyY + bodyHeight - 14;
  fillRoundRect(headX, headY, headWidth, headHeight, 11);

  const faceY = bodyY - face.bow * 5;

  // === 겨울 루돌프: 코 빛 (눈보다 먼저 깔아야 눈 흰자가 빛에 안 덮인다) ===
  if (isRudolph) drawRudolphNoseGlow(centerX, faceY);

  // === 눈 ===
  const eyeY = faceY + bodyHeight - 6;
  const leftEyeX = centerX - 9;
  const rightEyeX = centerX + 3;

  ctx.fillStyle = EYE_WHITE;
  if (face.left === 0) fillEllipse(leftEyeX, eyeY, 7, 8);
  if (face.right === 0) fillEllipse(rightEyeX, eyeY, 7, 8);

  // 동공
  ctx.fillStyle = PUPIL_COLOR;
  let pupilDx = 0;
  if (state === 'walkingLeft') pupilDx = -1.5;
  else if (state === 'walkingRight') pupilDx = 1.5;
  else pupilDx = Math.sin(animationFrame * 0.1) * 1;

  if (face.left === 0) fillEllipse(leftEyeX + 2 + pupilDx, eyeY + 2.5, 3.5, 3.5);
  if (face.right === 0) fillEllipse(rightEyeX + 2 + pupilDx, eyeY + 2.5, 3.5, 3.5);

  // === 겨울: 루돌프 빨간 코 / 세션 펫 볼터치 ===
  if (isRudolph) drawRudolphNose(centerX, faceY);
  else if (skin === 'winter') drawWinterCheeks(centerX, faceY);

  // === Desktop 모드: 동그란 뿔테 (겨울엔 루돌프라 안경을 벗는다) ===
  if (petMode === 'desktop' && !isRudolph) {
    drawGlasses(centerX, leftEyeX, rightEyeX, eyeY);
  }
  if (face.left > 0) drawShutEye(leftEyeX, eyeY, pupilDx, face.left);   // 안경알에 흐려지지 않게 안경 다음에
  if (face.right > 0) drawShutEye(rightEyeX, eyeY, pupilDx, face.right);

  // === 작업 중 이펙트 ===
  if (claudeStatus === 'working') {
    drawWorkingEffect(centerX, bodyY + bodyHeight + headHeight - 10);
  }

  // === 봄 스킨 악세서리 ===
  if (skin === 'spring') {
    drawSpringAccessory(centerX, headY + headHeight, bounceY);
    if (showsParticles) updateAndDrawPetals();
  }
  // === 여름 스킨 악세서리 ===
  if (skin === 'summer') {
    drawSummerAccessory(centerX, bodyY, headY + headHeight);
    if (showsParticles) updateAndDrawBubbles();
  }
  // === 가을 스킨 악세서리 ===
  if (skin === 'autumn') {
    drawAutumnAccessory(centerX, bodyY, headY + headHeight);
    if (showsParticles) updateAndDrawLeaves();
  }
  // === 겨울 스킨 악세서리 ===
  if (skin === 'winter') {
    drawWinterAccessory(centerX, bodyY, headY + headHeight);
    if (showsParticles) updateAndDrawSnow();
  }

  // === Desktop 모드: 커피잔 (맨 앞 — 스킨 장식 다음에 그려야 목도리·튜브에 안 가려진다) ===
  if (petMode === 'desktop') {
    drawCoffee(centerX, bodyY, bounceY);
  }

  ctx.restore();

  // === 시간 뱃지 (텍스트라 변환 안 한 상태에서 그림) ===
  if (showTimer && workingSeconds > 0) {
    drawTimeBadge(bodyX, headY + headHeight, bounceY);
  }
}

// ===== 감은 눈 =====

/** 감기는 눈: 흰자와 동공이 납작해지다가, 다 감기면 동공 색 둥근 선(웃는 눈 ◠, 자는 눈 ◡) 하나가 된다 */
function drawShutEye(eyeX: number, eyeY: number, pupilDx: number, shut: number): void {
  if (shut >= 0.75) {
    const [ends, middle] = face.asleep ? [4.6, 0.4] : [2.4, 6.6];
    ctx.save();
    ctx.strokeStyle = PUPIL_COLOR;
    ctx.lineWidth = 1.9;
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(eyeX + 0.1, eyeY + ends);
    ctx.bezierCurveTo(eyeX + 1.5, eyeY + middle, eyeX + 5.5, eyeY + middle, eyeX + 6.9, eyeY + ends);
    ctx.stroke();
    ctx.restore();
    return;
  }
  const open = 1 - shut;
  const middle = eyeY + 3.6;
  const flat = (x: number, y: number, w: number, h: number): void => fillEllipse(x, middle + (y - middle) * open, w, h * open);
  ctx.fillStyle = EYE_WHITE;
  flat(eyeX, eyeY, 7, 8);
  ctx.fillStyle = PUPIL_COLOR;
  flat(eyeX + 2 + pupilDx, eyeY + 2.5, 3.5, 3.5);
}

// ===== Helper: rounded rect / ellipse =====

function fillRoundRect(x: number, y: number, w: number, h: number, r: number): void {
  ctx.beginPath();
  // Canvas roundRect 는 좌표 변환 후에도 동작
  if (typeof (ctx as any).roundRect === 'function') {
    (ctx as any).roundRect(x, y, w, h, r);
  } else {
    // Fallback (구형 브라우저)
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
  ctx.fill();
}

function strokeRoundRect(x: number, y: number, w: number, h: number, r: number, lineWidth: number): void {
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
  ctx.lineWidth = lineWidth;
  ctx.stroke();
}

function fillEllipse(x: number, y: number, w: number, h: number): void {
  ctx.beginPath();
  ctx.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2);
  ctx.fill();
}

// ===== Effects =====

function drawWorkingEffect(centerX: number, topY: number): void {
  ctx.fillStyle = 'rgba(255, 217, 77, 0.8)';
  const phase = animationFrame * 0.15;
  for (let i = 0; i < 3; i++) {
    const angle = phase + i * (2 * Math.PI / 3);
    const radius = 6;
    const x = centerX + Math.cos(angle) * radius - 1.5;
    const y = topY + 8 + Math.sin(angle) * radius - 1.5;
    fillEllipse(x, y, 3, 3);
  }
}

// ===== Glasses (Desktop 모드, PetWindow.swift drawGlasses 1:1) =====

const GLASSES_FRAME = 'rgb(42, 36, 32)';

/** 동그란 검정 뿔테 — 렌즈가 눈 흰자(7×8)를 1.9 여유로 감싼다 (지름 약 11.8, 가운데서 두 테가 살짝 맞닿음) */
function drawGlasses(centerX: number, leftEyeX: number, rightEyeX: number, eyeY: number): void {
  const pad = 1.9;
  const lensW = 7 + pad * 2;
  const lensH = 8 + pad * 2;
  const lensY = eyeY - pad;
  const lensXs = [leftEyeX - pad, rightEyeX - pad];
  const lensPath = (x: number): void => {
    ctx.beginPath();
    ctx.ellipse(x + lensW / 2, lensY + lensH / 2, lensW / 2 + 0.4, lensH / 2, 0, 0, Math.PI * 2);
  };

  ctx.save();
  ctx.lineCap = 'round';

  // 렌즈: 아주 옅은 유리색
  ctx.fillStyle = 'rgba(205, 230, 255, 0.25)';
  lensXs.forEach((x) => { lensPath(x); ctx.fill(); });

  ctx.strokeStyle = GLASSES_FRAME;

  // 다리: 머리 양옆까지
  ctx.lineWidth = 1.3;
  ctx.beginPath();
  ctx.moveTo(lensXs[0] - 0.4, eyeY + 6.2);
  ctx.lineTo(centerX - 15.5, eyeY + 7);
  ctx.moveTo(lensXs[1] + lensW + 0.4, eyeY + 6.2);
  ctx.lineTo(centerX + 15.5, eyeY + 7);
  ctx.stroke();

  // 브릿지 (위로 살짝 휜 곡선)
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.moveTo(lensXs[0] + lensW, eyeY + 5.6);
  ctx.quadraticCurveTo(centerX + 0.5, eyeY + 7, lensXs[1], eyeY + 5.6);
  ctx.stroke();

  // 테: 뿔테라 두껍게
  ctx.lineWidth = 1.9;
  lensXs.forEach((x) => { lensPath(x); ctx.stroke(); });

  // 반짝임
  ctx.fillStyle = 'rgba(255, 255, 255, 0.85)';
  lensXs.forEach((x) => {
    ctx.beginPath();
    ctx.ellipse(x + lensW - 2.6, lensY + lensH - 2.8, 0.8, 1.2, -0.5, 0, Math.PI * 2);
    ctx.fill();
  });

  ctx.restore();
}

// ===== Coffee (Desktop 모드) =====

function drawCoffee(centerX: number, bodyY: number, _bounceY: number): void {
  const cupX = centerX + 16;
  const cupY = bodyY + 6;

  // 컵 몸통
  ctx.fillStyle = 'rgb(140, 89, 51)';
  fillRoundRect(cupX, cupY, 9, 10, 2);

  // 컵 안쪽 커피
  ctx.fillStyle = 'rgb(89, 51, 26)';
  fillRoundRect(cupX + 1.5, cupY + 6, 6, 3, 1);

  // 컵 손잡이 (베지어)
  ctx.strokeStyle = 'rgb(140, 89, 51)';
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.moveTo(cupX + 9, cupY + 7);
  ctx.bezierCurveTo(cupX + 13, cupY + 7, cupX + 13, cupY + 3, cupX + 9, cupY + 3);
  ctx.stroke();

  // 김 (애니메이션)
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.6)';
  for (let i = 0; i < 2; i++) {
    const sx = cupX + 3 + i * 4;
    const sy = cupY + 11;
    const phase = animationFrame * 0.12 + i * 1.5;
    ctx.beginPath();
    ctx.moveTo(sx, sy);
    ctx.bezierCurveTo(
      sx + Math.sin(phase) * 3, sy + 2,
      sx - Math.sin(phase) * 3, sy + 5,
      sx + Math.sin(phase) * 2, sy + 7
    );
    ctx.lineWidth = 1.0;
    ctx.stroke();
  }
}

// ===== Spring Skin =====

function drawSpringAccessory(centerX: number, headTopY: number, _bounceY: number): void {
  const flowerX = centerX + 8;
  const flowerY = headTopY + 6;

  // 꽃잎 5장
  ctx.fillStyle = 'rgba(255, 179, 199, 0.95)';
  const petalSize = 4.5;
  for (let i = 0; i < 5; i++) {
    const angle = (i * 72.0 + animationFrame * 0.5) * Math.PI / 180.0;
    const px = flowerX + Math.cos(angle) * 3.5 - petalSize / 2;
    const py = flowerY + Math.sin(angle) * 3.5 - petalSize / 2;
    fillEllipse(px, py, petalSize, petalSize);
  }

  // 꽃 중심 (노랑)
  ctx.fillStyle = 'rgb(255, 230, 102)';
  fillEllipse(flowerX - 2.5, flowerY - 2.5, 5, 5);

  // 줄기 (초록)
  ctx.strokeStyle = 'rgb(102, 179, 89)';
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.moveTo(flowerX, flowerY - 3);
  ctx.lineTo(flowerX + 1, flowerY - 8);
  ctx.stroke();
}

function updateAndDrawPetals(): void {
  // 새 꽃잎 추가
  if (petals.length < MAX_PETALS && animationFrame % 12 === 0) {
    petals.push({
      x: -10 + Math.random() * (W + 20),
      y: H + 5,
      size: 2.5 + Math.random() * 2,
      speed: 0.3 + Math.random() * 0.5,
      swayPhase: Math.random() * 2 * Math.PI,
      rotation: Math.random() * 2 * Math.PI,
      alpha: 0.5 + Math.random() * 0.4,
    });
  }

  // 업데이트 + 그리기
  for (let i = petals.length - 1; i >= 0; i--) {
    const p = petals[i];
    p.y -= p.speed;
    p.x += Math.sin(p.swayPhase + p.y * 0.05) * 0.5;
    p.rotation += 0.03;

    if (p.y > -10) {
      ctx.fillStyle = `rgba(255, 191, 209, ${p.alpha})`;
      const px = p.x + Math.sin(p.rotation) * 1.5;
      fillEllipse(px, p.y, p.size, p.size * 0.7);
    } else {
      petals.splice(i, 1);
    }
  }
}

// ===== Summer Skin =====

const SUMMER_RING_DY = 8;
const TUBE_COLORS = ['rgb(245, 77, 84)', 'rgb(255, 209, 64)', 'rgb(77, 184, 242)', 'rgb(255, 255, 255)'];

/** 알록달록 도넛 튜브 한 장 (호출 측 클립으로 앞/뒤 절반만 보이게) */
function drawSummerTube(centerX: number, bodyY: number): void {
  const ringY = bodyY + SUMMER_RING_DY;
  const outerW = 56, outerH = 26;
  const innerW = 30, innerH = 12;

  // 알록달록 8조각 — 부채꼴 클립으로 도넛을 색칠
  for (let i = 0; i < 8; i++) {
    ctx.save();
    ctx.beginPath();
    ctx.moveTo(centerX, ringY);
    ctx.arc(centerX, ringY, outerW, (i * 45) * Math.PI / 180, ((i + 1) * 45) * Math.PI / 180);
    ctx.closePath();
    ctx.clip();
    // 도넛 (evenodd)
    ctx.beginPath();
    ctx.ellipse(centerX, ringY, outerW / 2, outerH / 2, 0, 0, Math.PI * 2);
    ctx.ellipse(centerX, ringY, innerW / 2, innerH / 2, 0, 0, Math.PI * 2);
    ctx.fillStyle = TUBE_COLORS[i % TUBE_COLORS.length];
    ctx.fill('evenodd');
    ctx.restore();
  }
  // 안쪽 구멍 음영
  ctx.strokeStyle = 'rgba(0, 0, 0, 0.12)';
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.ellipse(centerX, ringY, innerW / 2, innerH / 2, 0, 0, Math.PI * 2);
  ctx.stroke();
}

/** 튜브 뒤쪽(위 절반) — 몸통 그리기 전에 호출 */
function drawSummerTubeBack(centerX: number, bodyY: number): void {
  const ringY = bodyY + SUMMER_RING_DY;
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, ringY, W, H - ringY);
  ctx.clip();
  drawSummerTube(centerX, bodyY);
  ctx.restore();
}

function drawSummerAccessory(centerX: number, bodyY: number, headTopY: number): void {
  const ringY = bodyY + SUMMER_RING_DY;
  // 튜브 앞쪽(아래 절반) — 몸통 앞으로
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 0, W, ringY);
  ctx.clip();
  drawSummerTube(centerX, bodyY);
  ctx.restore();

  // 비치 파라솔 (머리 위)
  const pX = centerX + 5;
  const rimY = headTopY + 6;
  const domeH = 6;
  const halfW = 10;
  // 막대
  ctx.strokeStyle = 'rgb(128, 102, 92)';
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.moveTo(pX, headTopY);
  ctx.lineTo(pX, rimY);
  ctx.stroke();
  // 캐노피 — 위 절반 타원을 세로 패널로 색칠
  const panels = 4;
  const panelW = halfW * 2 / panels;
  for (let i = 0; i < panels; i++) {
    ctx.save();
    const sx = pX - halfW + i * panelW;
    ctx.beginPath();
    ctx.rect(sx, rimY, panelW + 0.5, domeH + 1);
    ctx.clip();
    ctx.fillStyle = TUBE_COLORS[i % TUBE_COLORS.length];
    ctx.beginPath();
    ctx.ellipse(pX, rimY, halfW, domeH, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }
  // 밑단 라인 + 꼭지
  ctx.strokeStyle = 'rgba(0, 0, 0, 0.15)';
  ctx.lineWidth = 0.8;
  ctx.beginPath();
  ctx.moveTo(pX - halfW, rimY);
  ctx.lineTo(pX + halfW, rimY);
  ctx.stroke();
  ctx.fillStyle = 'rgb(245, 77, 84)';
  fillEllipse(pX - 1.3, rimY + domeH - 1, 2.6, 2.6);
}

function updateAndDrawBubbles(): void {
  // 아래에서 위로 떠오르는 비눗방울
  if (bubbles.length < MAX_BUBBLES && animationFrame % 14 === 0) {
    bubbles.push({
      x: 8 + Math.random() * Math.max(1, W - 16),
      y: -4,
      size: 2.5 + Math.random() * 2.5,
      speed: 0.4 + Math.random() * 0.5,
      swayPhase: Math.random() * 2 * Math.PI,
      rotation: 0,
      alpha: 0.35 + Math.random() * 0.35,
    });
  }
  for (let i = bubbles.length - 1; i >= 0; i--) {
    const b = bubbles[i];
    b.y += b.speed;
    b.x += Math.sin(b.swayPhase + b.y * 0.05) * 0.4;
    if (b.y < H + 6) {
      const s = b.size;
      ctx.fillStyle = `rgba(153, 217, 255, ${b.alpha * 0.35})`;
      fillEllipse(b.x, b.y, s, s);
      ctx.strokeStyle = `rgba(184, 230, 255, ${b.alpha})`;
      ctx.lineWidth = 0.8;
      ctx.beginPath();
      ctx.ellipse(b.x + s / 2, b.y + s / 2, s / 2, s / 2, 0, 0, Math.PI * 2);
      ctx.stroke();
      ctx.fillStyle = `rgba(255, 255, 255, ${b.alpha})`;
      fillEllipse(b.x + s * 0.2, b.y + s * 0.55, s * 0.25, s * 0.25);
    } else {
      bubbles.splice(i, 1);
    }
  }
}

// ===== Autumn Skin (PetWindow.swift Autumn Skin 1:1 포팅) =====

const MAPLE = 'rgb(192, 67, 42)';
const MAPLE_DARK = 'rgb(140, 44, 28)';
const LEAF_STEM = 'rgb(120, 78, 44)';
const AUTUMN_SCARF_STRIPES = ['rgb(178, 62, 44)', 'rgb(222, 198, 158)'];   // 러스트 · 크림
const LEAF_COLORS = ['rgb(192,67,42)', 'rgb(214,120,44)', 'rgb(224,180,62)', 'rgb(150,96,50)'];

/** 단풍잎 한 장. 골 반경을 얕게(0.55~) 두고 같은 색 stroke 를 덧대야
 *  96x64 크기에서 뾰족한 별이 아니라 잎으로 읽힌다. */
function drawMapleLeaf(cx: number, cy: number, s: number, tilt: number): void {
  const pts: [number, number][] = [
    [8, 0.66], [26, 0.56], [44, 0.90], [67, 0.55], [90, 1.00],
    [113, 0.55], [136, 0.90], [154, 0.56], [172, 0.66],
  ];
  ctx.save();
  ctx.translate(cx, cy);
  ctx.rotate(tilt);

  // 잎자루 — 길면 눈(headTopY-10 ~ -2)까지 내려와 '꽂힌' 모양이 된다
  ctx.strokeStyle = LEAF_STEM;
  ctx.lineWidth = 1.3;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.lineTo(-0.8, -s * 0.30);
  ctx.stroke();

  ctx.beginPath();
  ctx.moveTo(0, s * 0.06);
  for (const [deg, r] of pts) {
    const a = (deg * Math.PI) / 180;
    ctx.lineTo(Math.cos(a) * r * s, Math.sin(a) * r * s);
  }
  ctx.closePath();
  ctx.lineJoin = 'round';
  ctx.fillStyle = MAPLE;
  ctx.fill();
  ctx.strokeStyle = MAPLE;
  ctx.lineWidth = 2.6;
  ctx.stroke();
  ctx.strokeStyle = MAPLE_DARK;
  ctx.lineWidth = 0.8;
  ctx.stroke();

  // 잎맥
  ctx.strokeStyle = 'rgba(255, 232, 214, 0.55)';
  ctx.lineWidth = 0.8;
  for (const deg of [44, 90, 136]) {
    const a = (deg * Math.PI) / 180;
    ctx.beginPath();
    ctx.moveTo(0, s * 0.12);
    ctx.lineTo(Math.cos(a) * s * 0.58, Math.sin(a) * s * 0.58);
    ctx.stroke();
  }
  ctx.restore();
}

function drawAutumnAccessory(centerX: number, bodyY: number, headTopY: number): void {
  drawScarfFront(centerX, bodyY, AUTUMN_SCARF_STRIPES);

  // 단풍잎 (머리 위로 띄움)
  const tilt = Math.sin(animationFrame * 0.09) * 0.10 - 0.30;
  drawMapleLeaf(centerX + 8.5, headTopY + 2.5, 9.5, tilt);
}

function updateAndDrawLeaves(): void {
  // 새 낙엽 추가
  if (leaves.length < MAX_LEAVES && animationFrame % 11 === 0) {
    leaves.push({
      x: -10 + Math.random() * (W + 20),
      y: H + 6,
      size: 3.0 + Math.random() * 2.4,
      speed: 0.30 + Math.random() * 0.45,
      swayPhase: Math.random() * 2 * Math.PI,
      rotation: Math.random() * 2 * Math.PI,
      alpha: 0.55 + Math.random() * 0.4,
    });
  }

  for (let i = leaves.length - 1; i >= 0; i--) {
    const leaf = leaves[i];
    leaf.y -= leaf.speed;
    leaf.x += Math.sin(leaf.swayPhase + leaf.y * 0.06) * 0.85;
    leaf.rotation += 0.04 + leaf.speed * 0.06;

    if (leaf.y < -10) { leaves.splice(i, 1); continue; }

    // 색은 Petal 타입을 건드리지 않으려고 swayPhase 에서 뽑는다 (macOS 와 동일)
    const idx = Math.floor(leaf.swayPhase * 100) % LEAF_COLORS.length;
    // cos(rotation) 으로 가로 폭을 줄여 뒤집히며 떨어지는 느낌
    const flip = Math.abs(Math.cos(leaf.rotation));
    const w = leaf.size * (0.35 + flip * 0.65);
    const h = leaf.size * 0.78;

    ctx.save();
    ctx.globalAlpha = leaf.alpha;
    ctx.translate(leaf.x, leaf.y);
    ctx.rotate(Math.sin(leaf.swayPhase + leaf.y * 0.05) * 0.5);
    ctx.fillStyle = LEAF_COLORS[idx];
    ctx.beginPath();
    ctx.ellipse(0, 0, w / 2, h / 2, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = 'rgba(70, 40, 20, 0.35)';
    ctx.lineWidth = 0.5;
    ctx.beginPath();
    ctx.moveTo(-w / 2, 0);
    ctx.lineTo(w / 2, 0);
    ctx.stroke();
    ctx.restore();
    ctx.globalAlpha = 1;
  }
}

// ===== Scarf (가을·겨울 공용, PetWindow.swift Scarf 1:1 포팅) =====
// 목도리는 가을·겨울이 같이 두르는 몸통 레이어다. 모양은 같고 줄무늬 색만 스킨마다 다르다.

// 목이 없는 체형이라 얼굴이 아니라 머리 아래 어깨선에 걸쳐야 '두른' 것으로 읽힌다
function scarfY(bodyY: number): number { return bodyY + 13; }

/** 줄무늬 목도리 한 장 (호출 측 클립으로 앞/뒤 절반만 보이게). 줄무늬는 stripes 를 차례로 돈다. */
function drawScarfBand(centerX: number, bodyY: number, stripes: string[]): void {
  const sy = scarfY(bodyY);
  const outerW = 40, outerH = 11;
  const panels = 9, pw = outerW / panels;

  // 세로 패널로 니트 줄무늬 (파라솔 캐노피와 같은 트릭)
  for (let i = 0; i < panels; i++) {
    ctx.save();
    const sx = centerX - outerW / 2 + i * pw;
    ctx.beginPath();
    ctx.rect(sx, sy - outerH, pw + 0.5, outerH * 2);
    ctx.clip();
    ctx.fillStyle = stripes[i % stripes.length];
    ctx.beginPath();
    ctx.ellipse(centerX, sy, outerW / 2, outerH / 2, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }
  ctx.strokeStyle = 'rgba(0, 0, 0, 0.14)';
  ctx.lineWidth = 0.8;
  ctx.beginPath();
  ctx.ellipse(centerX, sy, outerW / 2, outerH / 2, 0, 0, Math.PI * 2);
  ctx.stroke();
}

/** 목도리 뒤쪽(위 절반) — 몸통 그리기 전에 호출 */
function drawScarfBack(centerX: number, bodyY: number, stripes: string[]): void {
  const sy = scarfY(bodyY);
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, sy, W, H - sy);
  ctx.clip();
  drawScarfBand(centerX, bodyY, stripes);
  ctx.restore();
}

/** 목도리 앞쪽(아래 절반) + 늘어진 꼬리 — 머리 그린 뒤에 호출해야 '두른' 느낌. 술은 두 번째 색. */
function drawScarfFront(centerX: number, bodyY: number, stripes: string[]): void {
  const sy = scarfY(bodyY);
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 0, W, sy);
  ctx.clip();
  drawScarfBand(centerX, bodyY, stripes);
  ctx.restore();

  // 늘어진 꼬리 (걸음에 맞춰 흔들림)
  const sway = Math.sin(animationFrame * 0.16) * 1.6;
  const tw = 6.5, tlen = 10;
  ctx.save();
  ctx.translate(centerX + 10 + sway * 0.4, sy - 1);
  ctx.rotate(sway * 0.045);
  for (let i = 0; i < 4; i++) {
    ctx.fillStyle = stripes[i % stripes.length];
    fillRoundRect(-tw / 2, -(i + 1) * (tlen / 4), tw, tlen / 4 + 0.4, 1.2);
  }
  ctx.strokeStyle = stripes[1];
  ctx.lineWidth = 1;
  ctx.lineCap = 'round';
  for (let f = -1; f <= 1; f++) {
    ctx.beginPath();
    ctx.moveTo(f * 2.2, -tlen);
    ctx.lineTo(f * 2.2 + sway * 0.25, -tlen - 3);
    ctx.stroke();
  }
  ctx.restore();
}

// ===== Winter Skin (PetWindow.swift Winter Skin 1:1 포팅) =====
// 세션 펫은 세모 산타 모자와 귀도리를 번갈아 쓰고(winterHat) 레드·크림·그린 목도리를 두른다.
// 데스크톱 펫은 루돌프 — 뿔·빛나는 빨간 코·방울 목걸이, 안경은 벗고 커피만 든다. 파티클은 눈.
// 모양과 값은 겨울 에디션 최종 시안 보드에서 사용자가 고른 그대로다.

// 레드·그린만 두르면 실제 크기에서 몸통색(주황·분홍·초록)에 묻혀 어두운 띠로 보여, 사이사이 크림을 넣는다
const WINTER_SCARF_STRIPES = ['rgb(198, 52, 48)', 'rgb(240, 236, 228)', 'rgb(58, 130, 82)', 'rgb(240, 236, 228)'];

function drawWinterAccessory(centerX: number, bodyY: number, headTopY: number): void {
  const walking = state === 'walkingLeft' || state === 'walkingRight';
  const f = animationFrame;
  if (petMode === 'desktop') {
    drawAntlers(centerX, headTopY);
    drawRudolphCollar(centerX, bodyY, false);
    drawBell(centerX, bodyY, walking ? Math.sin(f * 0.6) * 0.32 : Math.sin(f * 0.16) * 0.1);
  } else {
    if (winterHat === 'earmuffs') drawEarmuffs(centerX, headTopY);
    else drawSantaHat(centerX, headTopY, walking ? Math.sin(f * 0.6) * 1.4 : Math.sin(f * 0.16) * 1.6 * 0.6);
    drawScarfFront(centerX, bodyY, WINTER_SCARF_STRIPES);
  }
}

function fillDot(x: number, y: number, r: number): void {
  ctx.beginPath();
  ctx.arc(x, y, Math.max(0.01, r), 0, Math.PI * 2);
  ctx.fill();
}

/** 세션 펫 볼터치 (눈 바깥 아래) */
function drawWinterCheeks(centerX: number, bodyY: number): void {
  ctx.fillStyle = 'rgba(255, 112, 132, 0.42)';
  for (const cx of [centerX - 10.4, centerX + 11.4]) {
    ctx.beginPath();
    ctx.ellipse(cx, bodyY + 21.4, 2.7, 1.6, 0, 0, Math.PI * 2);
    ctx.fill();
  }
}

// --- 털 (산타 모자 챙·방울, 귀도리) ---
const FUR = 'rgb(251, 251, 249)';
const FUR_EDGE = 'rgba(128, 142, 168, 0.45)';   // 흰 창 위에서도 털 뭉치 윤곽이 보이게, 한 겹 크게 깔아 테두리로 쓴다

/** 털 띠: 둥근 띠 + 위아래로 살짝 엇갈린 털 뭉치 6개. grow 만큼 키워 그리면 테두리가 된다. */
function furBandShape(x0: number, y: number, w: number, h: number, grow: number): void {
  const n = 6, step = (w - h) / (n - 1);
  fillRoundRect(x0 - w / 2 - grow, y - h / 2 - grow, w + grow * 2, h + grow * 2, h / 2 + grow);
  for (let i = 0; i < n; i++) fillDot(x0 - w / 2 + h / 2 + i * step, y + (i % 2 ? 0.45 : -0.35), h * 0.56 + grow);
}

function drawFurBand(x0: number, y: number, w: number, h: number): void {
  ctx.fillStyle = FUR_EDGE; furBandShape(x0, y, w, h, 0.6);
  ctx.fillStyle = FUR; furBandShape(x0, y, w, h, 0);
}

function drawPompom(x: number, y: number, r: number): void {
  ctx.fillStyle = FUR_EDGE; fillDot(x, y, r + 0.6);
  ctx.fillStyle = FUR; fillDot(x, y, r);
  ctx.fillStyle = 'rgba(176, 192, 216, 0.35)'; fillDot(x + r * 0.28, y - r * 0.3, r * 0.55);
  ctx.fillStyle = 'rgba(255, 255, 255, 0.95)'; fillDot(x - r * 0.32, y + r * 0.34, r * 0.3);
}

/** 복슬복슬한 털 뭉치 (가운데 원 + 가장자리 작은 원 9개) */
function drawFluffBall(x: number, y: number, r: number): void {
  const n = 9;
  const ring = (grow: number) => {
    for (let i = 0; i < n; i++) {
      const a = i / n * Math.PI * 2;
      fillDot(x + Math.cos(a) * r * 0.92, y + Math.sin(a) * r * 0.92, r * 0.36 + grow);
    }
  };
  ctx.fillStyle = FUR_EDGE; fillDot(x, y, r + 0.6); ring(0.6);
  ctx.fillStyle = FUR; fillDot(x, y, r); ring(0);
  ctx.fillStyle = 'rgba(176, 192, 216, 0.30)'; fillDot(x + r * 0.22, y - r * 0.28, r * 0.62);
  ctx.fillStyle = 'rgba(255, 255, 255, 0.95)'; fillDot(x - r * 0.3, y + r * 0.32, r * 0.26);
}

// --- 세션 펫: 산타 모자 ---
const SANTA_HAT = 'rgb(208, 40, 50)';
const SANTA_HAT_DARK = 'rgb(146, 22, 34)';

/** 끝이 옆으로 접힌 세모 산타 모자. s 는 걸음·숨쉬기 흔들림 — 끝의 털 방울이 달랑인다. */
function drawSantaHat(centerX: number, ht: number, s: number): void {
  const x0 = centerX + 0.5;
  const tipX = x0 + 15.2 + s * 0.6, tipY = ht + 3.4 + s * 0.2;

  // 원뿔: 왼쪽 옆선 → 접힌 꼭대기 → 오른쪽으로 접혀 내려온 끝 → 접힌 안쪽 → 오른쪽 옆선
  ctx.beginPath();
  ctx.moveTo(x0 - 13.2, ht + 0.4);
  ctx.quadraticCurveTo(x0 - 9.6, ht + 9.4, x0 + 2.2, ht + 11.6);
  ctx.quadraticCurveTo(x0 + 11.4, ht + 13.1, tipX + 0.6, tipY + 1.2);
  ctx.quadraticCurveTo(x0 + 11.2, ht + 8.2, x0 + 7.2, ht + 7.2);
  ctx.quadraticCurveTo(x0 + 10.2, ht + 4.4, x0 + 13, ht + 0.4);
  ctx.closePath();
  ctx.fillStyle = SANTA_HAT;
  ctx.fill();

  // 접힌 자리 그늘 + 왼쪽 옆선 빛
  ctx.lineCap = 'round';
  ctx.strokeStyle = SANTA_HAT_DARK;
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(tipX - 0.4, tipY + 0.6);
  ctx.quadraticCurveTo(x0 + 11.2, ht + 8.2, x0 + 7.2, ht + 7.2);
  ctx.stroke();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.22)';
  ctx.lineWidth = 0.9;
  ctx.beginPath();
  ctx.moveTo(x0 - 11, ht + 3.2);
  ctx.quadraticCurveTo(x0 - 8.2, ht + 8.6, x0 + 0.4, ht + 10.6);
  ctx.stroke();

  drawFurBand(x0, ht - 0.5, 30, 5);
  drawPompom(tipX, tipY, 3.3);
}

// --- 세션 펫: 귀도리 ---
/** 빨간 머리띠 + 양옆 하얀 털 귀마개 */
function drawEarmuffs(centerX: number, ht: number): void {
  const x0 = centerX + 0.5;
  ctx.lineCap = 'round';
  for (const [color, width] of [['rgba(96, 28, 36, 0.35)', 3], ['rgb(204, 50, 58)', 2.2]] as [string, number][]) {
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.beginPath();
    ctx.moveTo(x0 - 15.6, ht - 4.5);
    ctx.quadraticCurveTo(x0, ht + 10.2, x0 + 15.6, ht - 4.5);
    ctx.stroke();
  }
  drawFluffBall(x0 - 17.2, ht - 5.6, 4.4);
  drawFluffBall(x0 + 17.2, ht - 5.6, 4.4);
}

// --- 데스크톱 펫: 루돌프 ---
const ANTLER = 'rgb(190, 140, 92)';
const ANTLER_EDGE = 'rgb(98, 64, 38)';
// 오른쪽 뿔 기준 [시작x, 시작y, 조절x, 조절y, 끝x, 끝y] — x 는 얼굴 가운데(centerX+0.5), y 는 머리 꼭대기 기준. 왼쪽은 x 를 뒤집는다.
// - 데스크톱 펫은 작업시간 뱃지가 늘 떠 있어서, 왼쪽 뿔이 뱃지 숫자(오른쪽 끝 centerX-14)를 안 가리게 세워 폭을 줄였다(가장 바깥 centerX-12.8).
// - 뿌리(+0.5)는 눈(위 끝 -2.03)에 안 걸리는 높이다. 끝(11.0)은 걸을 때 창 위(64pt)에 안 닿는 높이다.
const ANTLER_STROKES: number[][] = [
  [5.6, 0.5, 6.2, 6.7, 9.2, 11.0],      // 줄기
  [6.4, 4.29, 9.4, 4.63, 11.4, 7.56],   // 바깥 가지
  [8.0, 8.07, 7.2, 9.8, 5.6, 10.83],    // 안쪽 가지
];

function drawAntlers(centerX: number, ht: number): void {
  const x0 = centerX + 0.5;
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  for (const d of [-1, 1]) {
    for (const [color, width] of [[ANTLER_EDGE, 3.8], [ANTLER, 2.3]] as [string, number][]) {
      ctx.beginPath();
      for (const q of ANTLER_STROKES) {
        ctx.moveTo(x0 + d * q[0], ht + q[1]);
        ctx.quadraticCurveTo(x0 + d * q[2], ht + q[3], x0 + d * q[4], ht + q[5]);
      }
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.stroke();
    }
  }
}

/** 빨간 코 둘레의 은은한 빛 (천천히 밝아졌다 어두워짐) */
function drawRudolphNoseGlow(centerX: number, bodyY: number): void {
  const nx = centerX + 0.5, ny = bodyY + 21.2;
  const k = 0.55 + 0.45 * Math.sin(animationFrame * 0.18);
  const g = ctx.createRadialGradient(nx, ny, 1.4, nx, ny, 7.5);
  g.addColorStop(0, `rgba(255, 92, 80, ${(0.6 * k).toFixed(3)})`);
  g.addColorStop(1, 'rgba(255, 92, 80, 0)');
  ctx.fillStyle = g;
  fillDot(nx, ny, 7.5);
}

function drawRudolphNose(centerX: number, bodyY: number): void {
  const nx = centerX + 0.5, ny = bodyY + 21.2;
  ctx.fillStyle = 'rgb(222, 42, 44)';
  fillDot(nx, ny, 2.7);
  ctx.fillStyle = 'rgba(255, 255, 255, 0.85)';
  fillDot(nx - 0.9, ny + 0.9, 0.8);
}

/** 방울 목걸이 끈 — 뒤쪽(위 절반)은 몸통 전에, 앞쪽(아래 절반)은 머리 장식 뒤에 그린다 (목도리와 같은 방식) */
function drawRudolphCollar(centerX: number, bodyY: number, back: boolean): void {
  const sy = scarfY(bodyY);
  ctx.save();
  ctx.beginPath();
  if (back) ctx.rect(0, sy, W, H - sy);
  else ctx.rect(0, 0, W, sy);
  ctx.clip();
  ctx.beginPath();
  ctx.ellipse(centerX, sy, 20.3, 2.7, 0, 0, Math.PI * 2);
  ctx.fillStyle = 'rgb(198, 40, 52)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(0, 0, 0, 0.18)';
  ctx.lineWidth = 0.7;
  ctx.stroke();
  ctx.restore();
}

/** 목걸이에 매달린 금색 방울 — 걸으면 크게, 서 있으면 살짝 흔들린다 */
function drawBell(centerX: number, bodyY: number, swing: number): void {
  const BELL = 'rgb(238, 188, 66)', BELL_DARK = 'rgb(172, 120, 30)', BROWN = 'rgba(96, 62, 18, 0.9)';
  ctx.save();
  ctx.translate(centerX + 0.5, bodyY + 10.6);
  ctx.rotate(swing);
  ctx.fillStyle = BELL_DARK;
  fillDot(0, -0.5, 1.1);
  ctx.fillStyle = BELL;
  fillDot(0, -4.3, 3.6);
  ctx.strokeStyle = BELL_DARK;
  ctx.lineWidth = 0.7;
  ctx.stroke();
  ctx.strokeStyle = BROWN;
  ctx.lineWidth = 0.8;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(-2, -5.5);
  ctx.lineTo(2, -5.5);
  ctx.stroke();
  ctx.fillStyle = BROWN;
  fillDot(0, -6.6, 0.8);
  // 반짝임 (기울인 작은 타원)
  ctx.fillStyle = 'rgba(255, 255, 255, 0.8)';
  ctx.beginPath();
  ctx.ellipse(-1.3, -3, 1, 0.65, -0.6, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
}

/** 결정 모양 눈송이 (루돌프용) — 가지 6개에 잔가지 2개씩 */
function drawSnowCrystal(x: number, y: number, size: number, rotation: number, alpha: number): void {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(rotation);
  const arm = size / 2, twig = arm * 0.38;
  ctx.beginPath();
  for (let i = 0; i < 6; i++) {
    const a = i * Math.PI / 3;
    const mx = Math.cos(a) * arm * 0.55, my = Math.sin(a) * arm * 0.55;
    ctx.moveTo(0, 0);
    ctx.lineTo(Math.cos(a) * arm, Math.sin(a) * arm);
    ctx.moveTo(mx, my);
    ctx.lineTo(mx + Math.cos(a + 0.8) * twig, my + Math.sin(a + 0.8) * twig);
    ctx.moveTo(mx, my);
    ctx.lineTo(mx + Math.cos(a - 0.8) * twig, my + Math.sin(a - 0.8) * twig);
  }
  ctx.strokeStyle = `rgba(178, 202, 238, ${alpha})`;
  ctx.lineWidth = 0.75;
  ctx.lineCap = 'round';
  ctx.stroke();
  ctx.restore();
}

function updateAndDrawSnow(): void {
  const crystal = petMode === 'desktop';   // 루돌프에게는 결정 모양 눈이 내린다

  // 새 눈송이 추가
  if (snowflakes.length < MAX_SNOWFLAKES && animationFrame % 9 === 0) {
    snowflakes.push({
      x: -6 + Math.random() * (W + 12),
      y: H + (crystal ? 6 : 5),
      size: crystal ? 3.4 + Math.random() * 1.8 : 1.8 + Math.random() * 1.8,
      speed: crystal ? 0.18 + Math.random() * 0.22 : 0.22 + Math.random() * 0.32,
      swayPhase: Math.random() * 2 * Math.PI,
      rotation: crystal ? Math.random() * 2 * Math.PI : 0,
      alpha: 0.6 + Math.random() * 0.4,
    });
  }

  for (let i = snowflakes.length - 1; i >= 0; i--) {
    const flake = snowflakes[i];
    flake.y -= flake.speed;
    flake.x += Math.sin(flake.swayPhase + flake.y * 0.05) * 0.45;
    if (flake.y <= -6) { snowflakes.splice(i, 1); continue; }

    if (crystal) {
      flake.rotation += 0.02;
      drawSnowCrystal(flake.x, flake.y, flake.size, flake.rotation, flake.alpha);
    } else {
      // 순백이면 흰 창 위에서 안 보이고, 테두리를 두르면 비눗방울처럼 보여서 옅은 하늘색으로 칠한다
      ctx.fillStyle = `rgba(214, 230, 250, ${flake.alpha})`;
      fillEllipse(flake.x, flake.y, flake.size, flake.size);
    }
  }
}

// ===== Time Badge (텍스트, 일반 좌표계로 그림) =====

/**
 * 시간 뱃지 문자열 — 메인 펫(Desktop)은 오늘 총 작업을 "1h 15m", 세션 펫은 작업 시간을 "MM:SS"
 * 세션 펫의 "01:15"(1분 15초)와 헷갈리지 않게 단위를 붙인다. 10시간부터는 칸이 좁아 띄어쓰기를 뺀다
 */
function timeBadgeText(): string {
  const totalMins = Math.floor(workingSeconds / 60);
  if (petMode === 'desktop') {
    const hours = Math.floor(totalMins / 60);
    const mins = totalMins % 60;
    if (hours === 0) return `${mins}m`;
    if (mins === 0) return `${hours}h`;
    return hours < 10 ? `${hours}h ${mins}m` : `${hours}h${mins}m`;
  }
  const secs = workingSeconds % 60;
  return `${String(totalMins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}

function drawTimeBadge(bodyX: number, headTopY: number, bounceY: number): void {
  const timeText = timeBadgeText();

  ctx.font = '600 8px -apple-system, "Segoe UI", system-ui, sans-serif';
  const textMetrics = ctx.measureText(timeText);
  const textWidth = textMetrics.width;
  const textHeight = 10;

  // 뱃지는 왼쪽으로 늘어난다 — 글자가 길면 좌우 여백을 줄여 펫 창 왼쪽에서 잘리지 않게 한다
  const badgeWidth = Math.min(textWidth + 8, bodyX + 9.5);
  const badgeHeight = textHeight + 4;
  // Cocoa coords → canvas coords flip
  const badgeXLogical = bodyX - badgeWidth + 10;
  const badgeYLogical = headTopY + bounceY - 2;
  const badgeXCanvas = badgeXLogical;
  const badgeYCanvas = H - badgeYLogical - badgeHeight;

  // 뱃지 배경
  ctx.fillStyle = skin === 'spring'
    ? 'rgba(255, 237, 242, 0.9)'
    : 'rgba(242, 242, 242, 0.9)';
  ctx.beginPath();
  if (typeof (ctx as any).roundRect === 'function') {
    (ctx as any).roundRect(badgeXCanvas, badgeYCanvas, badgeWidth, badgeHeight, 5);
  } else {
    ctx.rect(badgeXCanvas, badgeYCanvas, badgeWidth, badgeHeight);
  }
  ctx.fill();

  // 테두리
  ctx.strokeStyle = skin === 'spring'
    ? 'rgba(229, 191, 204, 0.7)'
    : 'rgba(204, 204, 204, 0.7)';
  ctx.lineWidth = 0.5;
  ctx.stroke();

  // 텍스트
  ctx.fillStyle = 'rgb(89, 89, 89)';
  ctx.textBaseline = 'top';
  ctx.fillText(timeText, badgeXCanvas + (badgeWidth - textWidth) / 2, badgeYCanvas + 2);
}

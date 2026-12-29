/**
 * 연말 선물 장면의 밤하늘과 불꽃 (펫·색종이·글자 아래에 깔리는 캔버스).
 *
 * 빛은 색만 더하고 불투명도는 그대로 둔다. 불투명도까지 더하면 투명한 창 뒤의 화면이 가려져 불꽃 둘레가 까맣게 번진다.
 * 2D 캔버스로는 이렇게 못 그려서 WebGL 을 쓰고, WebGL 이 없는 PC 에서만 2D 로 비슷하게 그린다.
 */

export interface Light {
  /** 한 장면 시작. night 는 밤하늘이 깔린 정도 (0~1) */
  begin(night: number): void;
  glow(x: number, y: number, radius: number, color: number, alpha: number): void;
  line(x1: number, y1: number, x2: number, y2: number, width: number, color: number, alpha: number): void;
  end(): void;
}

/** 불꽃 색 (빨강, 초록, 파랑) */
const FIRE = [[255, 205, 96], [255, 122, 132], [110, 226, 214], [190, 152, 255], [140, 214, 110], [120, 176, 255]];

export function makeLight(canvas: HTMLCanvasElement, w: number, h: number): Light {
  return GlLight.make(canvas, w, h) ?? new CanvasLight(canvas, w, h);
}

const VERTEX = `
attribute vec2 place; attribute vec2 corner; attribute vec4 tint; attribute float kind;
uniform vec2 size;
varying vec2 at; varying vec4 color; varying float shape;
void main() {
  at = corner; color = tint; shape = kind;
  gl_Position = vec4(place.x / size.x * 2.0 - 1.0, 1.0 - place.y / size.y * 2.0, 0.0, 1.0);
}`;

const FRAGMENT = `
precision highp float;
varying vec2 at; varying vec4 color; varying float shape;
void main() {
  float d = length(at);
  if (shape > 1.5) {          // 밤하늘: 가운데 아래가 조금 밝고, 뒤의 화면이 비쳐 보인다
    vec4 sky = mix(vec4(0.149, 0.125, 0.361, 0.70), vec4(0.035, 0.039, 0.133, 0.86), min(d, 1.0));
    gl_FragColor = vec4(sky.rgb * sky.a, sky.a) * color.a;
  } else if (shape > 0.5) {   // 불똥이 지나간 줄
    gl_FragColor = vec4(color.rgb * color.a * (1.0 - smoothstep(0.7, 1.0, abs(at.y))), 0.0);
  } else {                    // 가운데가 하얗게 타는 불빛
    vec4 c = d < 0.14 ? vec4(1.0, 1.0, 1.0, mix(1.0, 0.95, d / 0.14))
           : d < 0.26 ? mix(vec4(1.0, 1.0, 1.0, 0.95), vec4(color.rgb, 0.85), (d - 0.14) / 0.12)
           : d < 0.55 ? vec4(color.rgb, mix(0.85, 0.22, (d - 0.26) / 0.29))
           : vec4(color.rgb, max(0.0, mix(0.22, 0.0, (d - 0.55) / 0.45)));
    gl_FragColor = vec4(c.rgb * c.a * color.a, 0.0);
  }
}`;

const CORNERS = [[-1, -1], [1, -1], [-1, 1], [-1, 1], [1, -1], [1, 1]];
const FLOATS = 9;        // 꼭짓점 하나: 자리 2, 모서리 2, 색 4, 종류 1
const MOST = 4000;       // 한 장면에 그리는 빛 조각은 많아야 2000개쯤

class GlLight implements Light {
  private readonly data = new Float32Array(MOST * 6 * FLOATS);
  private count = 0;   // 이번 장면의 빛 조각 수
  private next = 0;    // data 에 다음 꼭짓점을 쓸 자리

  static make(canvas: HTMLCanvasElement, w: number, h: number): GlLight | null {
    const gl = canvas.getContext('webgl', { alpha: true, premultipliedAlpha: true, antialias: false });
    if (!gl) return null;
    const program = gl.createProgram()!;
    for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]] as const) {
      const shader = gl.createShader(type)!;
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(`newyear light: ${gl.getProgramInfoLog(program)}`);
    return new GlLight(gl, program, w, h);
  }

  private constructor(private readonly gl: WebGLRenderingContext, program: WebGLProgram, private readonly w: number, private readonly h: number) {
    gl.useProgram(program);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, this.data.byteLength, gl.DYNAMIC_DRAW);
    let offset = 0;
    for (const [name, size] of [['place', 2], ['corner', 2], ['tint', 4], ['kind', 1]] as const) {
      const at = gl.getAttribLocation(program, name);
      gl.enableVertexAttribArray(at);
      gl.vertexAttribPointer(at, size, gl.FLOAT, false, FLOATS * 4, offset * 4);
      offset += size;
    }
    gl.uniform2f(gl.getUniformLocation(program, 'size'), w, h);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE);
    gl.viewport(0, 0, gl.drawingBufferWidth, gl.drawingBufferHeight);
  }

  begin(night: number): void {
    this.count = 0;
    this.next = 0;
    const { w, h } = this;
    const reach = Math.hypot(w, h) * 0.62;
    const cx = w / 2;
    const cy = h * 0.62;
    CORNERS.forEach(([u, v]) => {
      const x = u < 0 ? 0 : w;
      const y = v < 0 ? 0 : h;
      this.vertex(x, y, (x - cx) / reach, (y - cy) / reach, 0, night, 2);
    });
    this.count++;
  }

  glow(x: number, y: number, radius: number, color: number, alpha: number): void {
    if (alpha <= 0.01 || radius <= 0.05 || this.count >= MOST) return;
    const r = radius * 4;
    CORNERS.forEach(([u, v]) => this.vertex(x + u * r, y + v * r, u, v, color, Math.min(1, alpha), 0));
    this.count++;
  }

  line(x1: number, y1: number, x2: number, y2: number, width: number, color: number, alpha: number): void {
    if (alpha <= 0.01 || this.count >= MOST) return;
    const length = Math.hypot(x2 - x1, y2 - y1);
    const dx = length > 0 ? (x2 - x1) / length : 1;
    const dy = length > 0 ? (y2 - y1) / length : 0;
    const along = length / 2 + 0.5;
    const across = width / 2 + 0.4;   // 가장자리를 부드럽게 깎는 만큼 살짝 넓게
    const cx = (x1 + x2) / 2;
    const cy = (y1 + y2) / 2;
    CORNERS.forEach(([u, v]) => this.vertex(cx + dx * along * u - dy * across * v, cy + dy * along * u + dx * across * v, u, v, color, alpha, 1));
    this.count++;
  }

  end(): void {
    const { gl } = this;
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, this.data.subarray(0, this.next));
    gl.drawArrays(gl.TRIANGLES, 0, this.count * 6);
  }

  private vertex(x: number, y: number, u: number, v: number, color: number, alpha: number, kind: number): void {
    const { data } = this;
    const rgb = FIRE[color];
    let i = this.next;
    data[i++] = x;
    data[i++] = y;
    data[i++] = u;
    data[i++] = v;
    data[i++] = rgb[0] / 255;
    data[i++] = rgb[1] / 255;
    data[i++] = rgb[2] / 255;
    data[i++] = alpha;
    data[i++] = kind;
    this.next = i;
  }
}

/** WebGL 이 없을 때 — 같은 그림이지만 밝은 화면 위에서는 불꽃 둘레가 조금 어두워 보인다 */
class CanvasLight implements Light {
  private readonly ctx: CanvasRenderingContext2D;
  private readonly glows: HTMLCanvasElement[];

  constructor(private readonly canvas: HTMLCanvasElement, private readonly w: number, private readonly h: number) {
    this.ctx = canvas.getContext('2d')!;
    this.glows = FIRE.map((rgb) => {
      const glow = document.createElement('canvas');
      glow.width = glow.height = 64;
      const ctx = glow.getContext('2d')!;
      const light = ctx.createRadialGradient(32, 32, 0, 32, 32, 32);
      light.addColorStop(0, 'rgba(255, 255, 255, 1)');
      light.addColorStop(0.14, 'rgba(255, 255, 255, 0.95)');
      light.addColorStop(0.26, `rgba(${rgb}, 0.85)`);
      light.addColorStop(0.55, `rgba(${rgb}, 0.22)`);
      light.addColorStop(1, `rgba(${rgb}, 0)`);
      ctx.fillStyle = light;
      ctx.fillRect(0, 0, 64, 64);
      return glow;
    });
  }

  begin(night: number): void {
    const { ctx, w, h } = this;
    ctx.setTransform(this.canvas.width / w, 0, 0, this.canvas.height / h, 0, 0);
    ctx.globalCompositeOperation = 'source-over';
    ctx.clearRect(0, 0, w, h);
    const sky = ctx.createRadialGradient(w / 2, h * 0.62, 0, w / 2, h * 0.62, Math.hypot(w, h) * 0.62);
    sky.addColorStop(0, 'rgba(38, 32, 92, 0.70)');
    sky.addColorStop(1, 'rgba(9, 10, 34, 0.86)');
    ctx.globalAlpha = night;
    ctx.fillStyle = sky;
    ctx.fillRect(0, 0, w, h);
    ctx.globalCompositeOperation = 'lighter';
    ctx.lineCap = 'round';
  }

  glow(x: number, y: number, radius: number, color: number, alpha: number): void {
    if (alpha <= 0.01 || radius <= 0.05) return;
    this.ctx.globalAlpha = Math.min(1, alpha);
    this.ctx.drawImage(this.glows[color], x - radius * 4, y - radius * 4, radius * 8, radius * 8);
  }

  line(x1: number, y1: number, x2: number, y2: number, width: number, color: number, alpha: number): void {
    if (alpha <= 0.01) return;
    const { ctx } = this;
    ctx.globalAlpha = alpha;
    ctx.strokeStyle = `rgb(${FIRE[color]})`;
    ctx.lineWidth = width;
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.stroke();
  }

  end(): void {}
}

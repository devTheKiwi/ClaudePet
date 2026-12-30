/**
 * 화면 전체 장면 창(newyear.html). 메인 프로세스(main/newyear.ts)와 이렇게 주고받는다:
 * 요청 → 준비됨 → (창이 뜨면) 시작 → 보임 → 끝
 */

import { YearEnd } from './newyear.js';
import { clamp } from './show.js';
import { Sunrise } from './sunrise.js';

const bridge = window.newYearBridge;

bridge.onRequest((request) => {
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const scene = new (request.surprise === 'sunrise' ? Sunrise : YearEnd)(request, window.innerWidth, window.innerHeight,
    document.getElementById('light') as HTMLCanvasElement, document.getElementById('scene') as HTMLCanvasElement);
  const { stills, stillEach } = scene;
  const length = still ? stillEach * stills.length : scene.length;
  scene.draw(still ? stills[0] : 0);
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
      scene.draw(still ? stills[Math.floor(t / stillEach)] : t);
      if (still) document.body.style.opacity = String(clamp(t / 0.4) * (1 - clamp((t - length + 0.6) / 0.6)));
      requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  });
  bridge.ready();
});

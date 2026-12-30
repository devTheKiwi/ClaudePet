// 처음 설치하는 PC 에서 설치 파일이 창도 못 띄우고 꺼지는 일을 막는다.
//
// electron-builder 24.13.3 의 설치 파일은 설치 폴더 이름을 읽을 때 글자가 끝난 뒤까지 16KB 를 더 읽는다.
// 그 자리에 메모리가 없으면 켜지자마자 꺼진다. (이미 설치한 PC 에서는 이 줄을 건너뛰어 괜찮다)
// 글자가 끝나는 데까지만 읽게 그 한 줄을 바꾼다. 26.12 버전부터는 고쳐져 있으니(electron-builder #10296),
// 그 버전으로 올리면 이 파일은 지워도 된다.
const fs = require('fs');
const path = require('path');

const file = path.join(path.dirname(require.resolve('app-builder-lib/package.json')), 'templates', 'nsis', 'multiUser.nsh');
const broken = "System::Call '*$2(&w${NSIS_MAX_STRLEN} .s)'";
const fixed = "System::Call 'kernel32::lstrcpyW(t .s, p r2)v'";

const script = fs.readFileSync(file, 'utf8');
if (script.includes(broken)) {
  fs.writeFileSync(file, script.replace(broken, () => fixed));
  console.log('installer script patched');
} else if (script.includes(fixed)) {
  console.log('installer script already patched');
} else {
  throw new Error('multiUser.nsh 가 달라졌어요. electron-builder 26.12 이상이면 scripts/patch-installer.js 를 지워 주세요.');
}

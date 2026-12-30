import { contextBridge, ipcRenderer } from 'electron';

// 연말 선물과 새해 복주머니: 펫 머리 위 상자(gift.html)와 화면 전체 장면(newyear.html)이 같이 쓴다. 타입은 renderer/newyear-art.ts
contextBridge.exposeInMainWorld('newYearBridge', {
  onLook: (cb: (look: any) => void) => {
    ipcRenderer.on('newyear:look', (_e, look) => cb(look));
  },
  open: () => ipcRenderer.send('newyear:open'),
  onRequest: (cb: (request: any) => void) => {
    ipcRenderer.on('newyear:request', (_e, request) => cb(request));
  },
  ready: () => ipcRenderer.send('newyear:ready'),
  onGo: (cb: () => void) => {
    ipcRenderer.on('newyear:go', () => cb());
  },
  shown: () => ipcRenderer.send('newyear:shown'),
  done: () => ipcRenderer.send('newyear:done'),
});

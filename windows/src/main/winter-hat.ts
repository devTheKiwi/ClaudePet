/**
 * 겨울 에디션 세션 펫 모자 — PetWindow.swift WinterHat 포팅.
 * 데스크톱 펫은 루돌프라 모자를 안 쓴다.
 */

export type WinterHat = 'santa' | 'earmuffs';

/**
 * 새 세션 펫 모자 — 지금 떠 있는 세션 펫이 덜 쓴 모자, 같으면 바로 전에 준 모자의 반대.
 * 여럿이 같이 있으면 둘이 섞이고, 세션을 하나씩만 띄워도 세션마다 번갈아 나온다.
 */
export function nextWinterHat(worn: WinterHat[], last: WinterHat): WinterHat {
  const santa = worn.filter((h) => h === 'santa').length;
  const earmuffs = worn.length - santa;
  if (santa !== earmuffs) return santa < earmuffs ? 'santa' : 'earmuffs';
  return last === 'santa' ? 'earmuffs' : 'santa';
}

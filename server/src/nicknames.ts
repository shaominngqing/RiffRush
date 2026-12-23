import { randomInt } from 'node:crypto';
import type { DatabaseSync } from 'node:sqlite';

export function nicknameKey(name: string) {
  return name.normalize('NFKC').trim().toLowerCase();
}

export function availableNames(db: DatabaseSync, taken: (name: string) => boolean, count: number) {
  const terms = db.prepare('SELECT term FROM nickname_terms WHERE kind=?');
  const words = (kind: string) => terms.all(kind).map(row => String(row.term));
  const themes = words('theme'), music = words('music'), places = words('place');
  const names = new Set<string>();
  const size = themes.length * music.length;
  for (let i = 0; names.size < count; i++) {
    const index = size ? randomInt(size) : 0;
    const base = size ? themes[Math.floor(index / music.length)] + music[index % music.length] : '玩家';
    const name = i < 16 ? base : i < 64 && places.length ? places[randomInt(places.length)] + '的' + base : base + '·' + i;
    if (!taken(name)) names.add(name);
  }
  return [...names];
}

export class NicknameTaken extends Error {
  constructor(readonly suggestions: string[]) { super('这个昵称已经有人用了，换一个试试'); }
}

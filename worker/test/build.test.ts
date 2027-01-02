import { describe, expect, it } from 'vitest';
import book from '../../assets/rivers/systems.json';
import data from '../../assets/rivers/tasks.json';
import { overlap } from '../src/games/build';
import { riverGame as game } from '../src/games/rivers';
import { HttpError } from '../src/validate';

// Stage 5 of the river game: "Put the system together".

const env = {} as Env, nowhere = { lat: 0, lon: 0 };
type R = { id: string; ka: string; to: number | null; km: number };
type Basin = { west: number; north: number; rows: number[][] };
const rivers = data.rivers as unknown as R[];
const byId = (id: string) => rivers.find((r) => r.id === id)!;
const river = (ka: string) => rivers.filter((r) => r.ka === ka).reduce((a, b) => (b.km > a.km ? b : a));
const ids = (...names: string[]) => names.map((n) => river(n).id);
const asked = (more = {}) => ({ mode: 'build', system: null, count: 3, level: 'normal', area: true, names: true, show: true, ...more });
const make = (more = {}) => game.settings({ rivers: asked(more) }, env) as Record<string, any>;
const refused = (fn: () => unknown, code = 'bad_rivers') => {
  try {
    fn();
  } catch (e) {
    expect(e).toBeInstanceOf(HttpError);
    return expect((e as HttpError).message).toBe(code);
  }
  throw new Error('not refused');
};
const linksOf = (list: string[]) => Object.fromEntries(list.filter((id) => byId(id).to !== null && list.includes(rivers[byId(id).to!].id)).map((id) => [id, rivers[byId(id).to!].id]));
const basinOf = (ka: string) => book.systems.find((s) => s.id === river(ka).id)!.basin as unknown as Basin;
/** A box around a basin, in cells more on each side. */
const box = (b: Basin, more = 0): [number, number][] => {
  const rows = b.rows.flatMap((r, i) => (r.length ? [i] : []));
  const west = Math.min(...b.rows.flatMap((r) => r.slice(0, 1))), east = Math.max(...b.rows.filter((r) => r.length).map((r) => r.at(-2)! + r.at(-1)!));
  const lat = (v: number) => b.north - v * book.step, lon = (v: number) => b.west + v * book.step;
  const [n, s, w, e] = [lat(rows[0] - more), lat(rows.at(-1)! + 1 + more), lon(west - more), lon(east + more)];
  return [[n, w], [n, e], [s, e], [s, w]];
};

describe('drawing the systems', () => {
  it('each a whole of its own: one main river, and every other flows into one of the task', () => {
    for (const [level, n] of [['easy', 3], ['normal', 5], ['hard', 8]] as const) {
      for (let k = 0; k < 20; k++) {
        const { tasks } = make({ level, count: 5 });
        expect(tasks).toHaveLength(5);
        for (const t of tasks) {
          expect(new Set(t.rivers).size).toBe(t.rivers.length);
          expect(t.rivers.length).toBeGreaterThanOrEqual(4);
          expect(t.rivers.length).toBeLessThanOrEqual(n + 1);
          expect(Object.keys(linksOf(t.rivers))).toHaveLength(t.rivers.length - 1);
        }
      }
    }
  });
  it('the chosen system and those in it; fewer tasks where there are no more', () => {
    for (const { id } of data.systems) {
      const { tasks } = make({ system: id, count: 5 });
      expect(tasks.length).toBeGreaterThan(0);
      for (const t of tasks) {
        let at: R | null = byId(t.rivers[0]);
        while (at && at.id !== id) at = at.to === null ? null : rivers[at.to];
        expect(at?.id).toBe(id);
      }
    }
    expect(make({ system: river('ენგური').id, count: 5 }).tasks).toHaveLength(1);
  });
  it('the boundary only where the basin is known, and if the teacher wants it', () => {
    for (let k = 0; k < 20; k++) {
      for (const t of make({ count: 5 }).tasks) {
        const main = t.rivers.find((id: string) => !(id in linksOf(t.rivers)));
        expect(t.area).toBe(book.systems.find((s) => s.id === main)!.basin !== undefined);
      }
    }
    expect(make({ area: false, count: 5 }).tasks.some((t: any) => t.area)).toBe(false);
  });
  it('refuses nonsense; a backup keeps the tasks', () => {
    for (const m of [{ system: 'x' }, { count: 0 }, { count: 6 }, { level: 'x' }, { area: 1 }, { names: 1 }, { show: null }]) refused(() => make(m));
    const s = make();
    expect(game.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    const [a, b, c] = ids('რიონი', 'ყვირილა', 'ლოჭინი'), alazani = ids('ალაზანი', 'სტორი');
    for (const tasks of [[], [{ rivers: [a], area: false }], [{ rivers: [a, b, c], area: false }], [{ rivers: [a, a], area: false }], [{ rivers: [a, 'x'], area: false }], [{ rivers: [a, b] }], [{ rivers: alazani, area: true }]]) {
      refused(() => game.restoreSettings({ ...s, tasks }));
    }
  });
});

describe('the common part of two areas', () => {
  const square: Basin = { west: 42, north: 43, rows: Array.from({ length: 100 }, () => [0, 100]) };
  it('of a square', () => {
    const at = (n: number, w: number, s: number, e: number) => overlap(square, [[n, w], [n, e], [s, e], [s, w]]);
    expect(at(43, 42, 42, 43)).toBeCloseTo(1, 5);
    expect(at(43, 42, 42, 42.5)).toBeCloseTo(0.5, 5);
    expect(at(44, 42, 42, 43)).toBeCloseTo(0.5, 5);
    expect(at(43, 42.5, 42, 43.5)).toBeCloseTo(1 / 3, 5);
    expect(at(43, 44, 42, 45)).toBe(0);
  });
  it('does not mind the way round', () => {
    const p: [number, number][] = [[43, 42], [43, 43], [42, 43]];
    expect(overlap(square, p)).toBeCloseTo(0.5, 1);
    expect(overlap(square, [...p].reverse())).toBeCloseTo(overlap(square, p), 9);
  });
  it('a box around the Rioni basin is not the basin', () => {
    const b = basinOf('რიონი');
    expect(overlap(b, box(b))).toBeGreaterThan(0.4);
    expect(overlap(b, box(b))).toBeLessThan(0.8);
  });
});

describe('points', () => {
  const list = ids('ძირულა', 'რიონი', 'ყვირილა', 'ტეხური'), [dzirula, rioni, qvirila, tekhuri] = list;
  const s = game.restoreSettings({ ...asked(), tasks: [{ rivers: list, area: true }, { rivers: list, area: false }] });
  const right = { ...nowhere, main: rioni, links: linksOf(list), area: null as null | [number, number][] };
  const told = async (answer: object, round = 0, settings = s) => {
    const a = game.validateAnswer(answer, settings), r = await game.score(settings, a, nowhere, round, env);
    return { ...game.feedback(settings, { ...r, distance_m: null, answer: JSON.stringify(a) }), score: r.score } as Record<string, any>;
  };
  /** The basin's own outline, down one side and up the other. */
  const outline = () => {
    const b = basinOf('რიონი'), rows = b.rows.flatMap((r, i) => (r.length && i % 6 === 3 ? [[i, r[0], r.at(-2)! + r.at(-1)!]] : []));
    const p = (i: number, x: number): [number, number] => [b.north - (i + 0.5) * book.step, b.west + x * book.step];
    return [...rows.map(([i, w]) => p(i, w)), ...rows.reverse().map(([i, , e]) => p(i, e))];
  };
  it('20 for the main river, 50 for the links, 30 for the boundary', async () => {
    expect(right.links).toEqual({ [dzirula]: qvirila, [qvirila]: rioni, [tekhuri]: rioni });
    expect(await told({ ...right, area: outline() })).toMatchObject({ score: 100, main: rioni, links: right.links });
    expect(await told(right)).toMatchObject({ score: 70, common: 0 });
    expect((await told({ ...right, main: qvirila })).score).toBe(50);
    expect((await told({ ...right, links: { ...right.links, [dzirula]: rioni } })).score).toBe(53);
    expect((await told({ ...right, links: {} })).score).toBe(20);
  });
  it('30 and 70 where no boundary is asked', async () => {
    const r = await told(right, 1);
    expect(r.score).toBe(100);
    expect(r).not.toHaveProperty('common');
    expect((await told({ ...right, main: tekhuri }, 1)).score).toBe(70);
  });
  it('a bad answer is refused; an exam says nothing', async () => {
    const many = Array.from({ length: 61 }, () => [42, 42]);
    for (const m of [{ main: 'x' }, { links: null }, { links: [] }, { links: { [rioni]: 'x' } }, { links: { [rioni]: rioni } }, { area: [[42, 42], [43, 43]] }, { area: many }, { area: [[1, 2], [3, 4], [5, 'x']] }, { lat: 'x' }, { area: undefined }]) {
      refused(() => game.validateAnswer({ ...right, ...m }, s), 'bad_answer');
    }
    refused(() => game.score(s, right, nowhere, 2, env), 'bad_round');
    expect(game.feedback({ ...s, show: false }, { round: 0, score: 5, distance_m: null, answer: '{}' })).toEqual({ stored: true });
  });
});

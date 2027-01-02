import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import data from '../../assets/rivers/tasks.json';
import { riverGame } from '../src/games/rivers';
import type { GameModule } from '../src/games/types';
import { HttpError } from '../src/validate';

// Stage 3 of the river game: the questions of "Find it on the map" and their points.

const game = riverGame as unknown as GameModule;
const env = {} as Env, nowhere = { lat: 0, lon: 0 };
type R = { id: string; ka: string; to: number | null; km: number; ask?: string[]; line: number[][] };
const rivers = data.rivers as unknown as R[];
const river = (ka: string) => rivers.filter((r) => r.ka === ka).reduce((a, b) => (b.km > a.km ? b : a));
const kinds = ['source', 'mouth', 'tributary', 'main', 'divide'];
const asked = (more = {}) => ({ mode: 'find', system: null, kinds, count: 10, level: 'normal', names: true, show: true, ...more });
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
/** A session of one question, which a backup may bring. */
const one = (kind: string, ka?: string, more = {}) => game.restoreSettings({ ...asked(more), tasks: [{ kind, river: ka && river(ka).id }] });
const at = ([lon, lat]: number[], dLat = 0) => ({ lat: lat + dLat, lon });
const middle = (ka: string) => river(ka).line[Math.floor(river(ka).line.length / 2)];
const told = async (s: Record<string, unknown>, place: object) => {
  const answer = game.validateAnswer(place, s);
  const r = await game.score(s, answer, nowhere, 0, env);
  return { ...r, ...game.feedback(s, { round: 0, score: r.score, distance_m: r.distance, answer: JSON.stringify(answer) }) } as Record<string, any>;
};

describe('the list of questions', () => {
  it('asks only where the checked data is sure', () => {
    for (const r of rivers) for (const k of r.ask ?? []) expect(kinds).toContain(k);
    // One source only for the place where the Aragvi begins; the Khobi is not settled at all.
    expect(river('არაგვი').ask).not.toContain('source');
    expect(river('ხობი').ask).toBeUndefined();
    expect(river('სუფსა').ask).toContain('source');
    expect(river('რიონი').ask).toContain('tributary');
  });
  it('every river ends at the sea, the border or a river of the list', () => {
    for (const r of rivers) expect(r.to === null || rivers[r.to] !== undefined).toBe(true);
  });
});

describe('drawing the questions', () => {
  it('gives as many as asked, of every kind, and none twice', () => {
    for (let i = 0; i < 20; i++) {
      const { tasks } = make();
      expect(tasks).toHaveLength(10);
      expect(new Set(tasks.map((t: object) => JSON.stringify(t))).size).toBe(10);
      expect(new Set(tasks.map((t: any) => t.kind))).toEqual(new Set(kinds));
    }
  });
  it('every system has enough for the longest game', () => {
    for (const { id } of data.systems) {
      const s = make({ system: id, count: 15 });
      expect(s.tasks).toHaveLength(15);
      for (const t of s.tasks) {
        let r: R | null = rivers.find((x) => x.id === t.river)!;
        expect(t.kind === 'main' && r.id === id).toBe(false);
        while (r && r.id !== id) r = r.to === null ? null : rivers[r.to];
        expect(r?.id).toBe(id);
      }
    }
  });
  it('says so when there are too few, and refuses nonsense', () => {
    refused(() => make({ kinds: ['divide'], count: 5 }), 'rivers_too_few');
    for (const m of [{ mode: 'x' }, { system: 'x' }, { system: river('სუფსა').id }, { kinds: [] }, { kinds: ['x'] }, { kinds: ['source', 'source'] },
      { count: 0 }, { count: 16 }, { level: 'x' }, { names: 1 }, { show: null }]) refused(() => make(m));
  });
  it('a backup keeps the questions', () => {
    const s = make();
    expect(game.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    refused(() => game.restoreSettings({ ...s, tasks: [{ kind: 'main', river: river('რიონი').id }] }));
  });
});

describe('points', () => {
  it('a source and a mouth: by the distance', async () => {
    const s = one('source', 'სუფსა'), start = river('სუფსა').line[0];
    expect(await told(s, at(start))).toMatchObject({ score: 100, m: 0 });
    const near = await told(s, at(start, 0.1));
    expect(near.score).toBeGreaterThan(50);
    expect(near.score).toBeLessThan(80);
    expect((await told(s, at(river('სუფსა').line.at(-1)!))).score).toBe(0);
    expect((await told(one('mouth', 'სუფსა'), at(river('სუფსა').line.at(-1)!))).score).toBe(100);
  });
  it('the strictness changes how near is near', async () => {
    const p = at(river('სუფსა').line[0], 0.1);
    const scores = [];
    for (const level of ['easy', 'normal', 'hard']) scores.push((await told(one('source', 'სუფსა', { level }), p)).score);
    expect(scores[0]).toBeGreaterThan(scores[1]);
    expect(scores[1]).toBeGreaterThan(scores[2]);
  });
  it('the river it flows into: not the river itself, and not another', async () => {
    const s = one('main', 'ყვირილა');
    expect(await told(s, at(middle('რიონი')))).toMatchObject({ score: 100, right: [river('რიონი').id], touched: river('რიონი').id });
    expect(await told(s, at(middle('ყვირილა')))).toMatchObject({ score: 0, touched: river('ყვირილა').id });
    expect((await told(s, at(middle('ენგური')))).score).toBe(0);
  });
  it('a tributary: any sure one of it', async () => {
    const s = one('tributary', 'რიონი');
    const r = await told(s, at(middle('ცხენისწყალი')));
    expect(r.score).toBe(100);
    expect(r.right).toContain(river('ყვირილა').id);
    expect((await told(s, at(middle('რიონი')))).score).toBe(0);
    // The Dzirula flows into the Kvirila, not into the Rioni itself.
    expect((await told(s, at(middle('ძირულა')))).score).toBe(0);
  });
  it('the line between the seas', async () => {
    const s = one('divide'), line = data.divide[0] as number[][];
    expect((await told(s, at(line[Math.floor(line.length / 2)]))).score).toBe(100);
    expect(await told(s, { lat: 41.72, lon: 44.79 })).toMatchObject({ score: 0 });
  });
  it('an exam says nothing, and a bad answer is refused', async () => {
    const s = one('source', 'სუფსა', { show: false });
    expect(game.feedback(s, { round: 0, score: 3, distance_m: 9, answer: '{"lat":42,"lon":43}' })).toEqual({ stored: true });
    for (const a of [null, {}, { lat: 'x', lon: 1 }, { lat: 91, lon: 1 }]) refused(() => game.validateAnswer(a, s), 'bad_answer');
    refused(() => game.score(s, { lat: 1, lon: 1 }, nowhere, 1, env), 'bad_round');
  });
});

describe('hints and time, in every mode', () => {
  const modes = {
    find: {}, drop: { mode: 'drop', by: 'game', count: 3 }, build: { mode: 'build', area: false, count: 3 },
  };
  for (const [mode, more] of Object.entries(modes)) {
    it(`${mode}: absent when off, kept by the session, the student's view and a backup when on`, () => {
      for (const off of [make(more), make({ ...more, hints: false, minutes: null })]) {
        expect(off).not.toHaveProperty('hints');
        expect(off).not.toHaveProperty('minutes');
      }
      const s = make({ ...more, hints: true, minutes: 10 });
      for (const x of [s, game.studentView(s, 'id'), game.restoreSettings(JSON.parse(JSON.stringify(s)))]) {
        expect(x).toMatchObject({ hints: true, minutes: 10 });
      }
      for (const wrong of [{ hints: 1 }, { minutes: 0 }, { minutes: 61 }, { minutes: 2.5 }, { minutes: '5' }]) refused(() => make({ ...more, ...wrong }));
    });
  }
  it('what was used is kept only where the session asks for it, and takes no points', async () => {
    const end = at(river('სუფსა').line[0]), on = one('source', 'სუფსა', { hints: true, minutes: 5 }), off = one('source', 'სუფსა');
    const used = { ...end, hint: true, seconds: 42 };
    expect(game.validateAnswer(used, on)).toEqual(used);
    expect(game.validateAnswer(used, off)).toEqual(end);
    // An app that does not know them.
    expect(game.validateAnswer(end, on)).toEqual({ ...end, seconds: 0 });
    expect((await told(on, used)).score).toBe(100);
    for (const wrong of [{ hint: 'yes' }, { seconds: -1 }, { seconds: 1.5 }, { seconds: 1e9 }]) refused(() => game.validateAnswer({ ...end, ...wrong }, on), 'bad_answer');
  });
});

it('a whole session over the API: the first answer counts', async () => {
  const call = async (path: string, body: unknown, headers: Record<string, string> = {}) => {
    const r = await exports.default.fetch(`https://geoclass.test/api/${path}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body),
    });
    expect(r.status).toBeLessThan(300);
    return (await r.json()) as Record<string, any>;
  };
  const { token } = await call('sessions', { name: 'rivers', game: 'rivers', rivers: asked({ kinds: ['mouth'], count: 3 }) }, { Authorization: 'Bearer test-teacher-key' });
  const { settings } = await call('join', { token });
  expect(settings.tasks).toHaveLength(3);
  const end = rivers.find((r) => r.id === settings.tasks[1].river)!.line.at(-1)!;
  const send = (submissionId: string, place: object) => call('submit', { token, submissionId, participantId: 'par-0000-river', round: 1, answer: place, ...place });
  expect(await send('sub-0000-river1', { lat: 10, lon: 10 })).toMatchObject({ duplicate: false, score: 0 });
  expect(await send('sub-0000-river2', at(end))).toMatchObject({ duplicate: true, score: 0 });
});

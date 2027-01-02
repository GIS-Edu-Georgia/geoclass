import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import places from '../../assets/spin/places.json';
import { kmhAt, spinGame } from '../src/games/spin';
import type { GameModule } from '../src/games/types';
import { HttpError } from '../src/validate';

const game = spinGame as unknown as GameModule;
const env = {} as Env, nowhere = { lat: 0, lon: 0 };
const kinds = ['speed', 'find', 'order'];
const asked = (more = {}) => ({ kinds, count: 10, level: 'normal', lat: true, show: true, ...more });
const make = (more = {}) => game.settings({ spin: asked(more) }, env) as Record<string, any>;
const one = (task: object, more = {}) => game.restoreSettings({ ...asked(more), tasks: [task] });
const at = (id: string) => places.find((p) => p.id === id)!;
const refused = (fn: () => unknown, code = 'bad_spin') => {
  try {
    fn();
  } catch (e) {
    expect(e).toBeInstanceOf(HttpError);
    return expect((e as HttpError).message).toBe(code);
  }
  throw new Error('not refused');
};
const points = async (s: Record<string, unknown>, raw: object) => game.score(s, game.validateAnswer(raw, s), nowhere, 0, env);

describe('the speed', () => {
  it('is that of the WGS 84 ellipsoid turning once in a sidereal day', () => {
    for (const [lat, kmh] of [[0, 1674.4], [15, 1617.7], [30, 1451.3], [60, 839.3], [90, 0]]) {
      expect(kmhAt(lat)).toBeCloseTo(kmh, 1);
      expect(kmhAt(-lat)).toBeCloseTo(kmh, 1);
    }
  });
});

describe('drawing the tasks', () => {
  it('gives as many as asked, of every kind, with no place asked twice and one of them Georgian', () => {
    for (let i = 0; i < 30; i++) {
      const { tasks } = make({ count: 15 });
      expect(tasks).toHaveLength(15);
      expect(new Set(tasks.map((t: any) => t.kind))).toEqual(new Set(kinds));
      const speeds = tasks.filter((t: any) => t.kind === 'speed').map((t: any) => t.place);
      expect(new Set(speeds).size).toBe(speeds.length);
      expect(speeds.filter((id: string) => 'ge' in at(id))).toHaveLength(1);
      const finds = tasks.filter((t: any) => t.kind === 'find').map((t: any) => t.kmh);
      expect(new Set(finds).size).toBe(finds.length);
    }
    for (const k of kinds) expect(make({ kinds: [k], count: 15 }).tasks).toHaveLength(15);
  });
  it('places to put in order differ enough, and do not come in order', async () => {
    for (const [level, gap] of [['easy', 80], ['normal', 50], ['hard', 25]] as const) {
      for (const t of make({ kinds: ['order'], count: 15, level }).tasks) {
        expect(t.places).toHaveLength(4);
        const v = t.places.map((id: string) => kmhAt(at(id).lat)).sort((a: number, b: number) => a - b);
        for (let i = 1; i < 4; i++) expect(v[i] - v[i - 1]).toBeGreaterThanOrEqual(gap);
        expect((await points(one(t), { order: t.places })).score).toBeLessThan(100);
      }
    }
  });
  it('refuses nonsense, and a backup keeps the tasks', () => {
    for (const m of [{ kinds: [] }, { kinds: ['x'] }, { kinds: ['find', 'find'] }, { count: 0 }, { count: 16 }, { level: 'x' }, { lat: 1 }, { show: null }]) refused(() => make(m));
    const s = make();
    expect(game.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    for (const t of [{ kind: 'speed', place: 'x' }, { kind: 'find', kmh: 1700 }, { kind: 'order', places: ['quito', 'quito', 'rome', 'oslo'] }, { kind: 'x' }]) refused(() => one(t));
  });
});

describe('points', () => {
  it('a speed: by how far off it is', async () => {
    const s = one({ kind: 'speed', place: 'quito' });
    expect(await points(s, { kmh: 1674 })).toMatchObject({ score: 100, distance: 0 });
    // What a day of 24 hours gives, as many books have it.
    for (const level of ['easy', 'normal', 'hard']) expect((await points(one({ kind: 'speed', place: 'quito' }, { level }), { kmh: 1670 })).score).toBe(100);
    expect(await points(s, { kmh: 1534 })).toMatchObject({ score: 50, distance: 140 });
    expect((await points(s, { kmh: 1000 })).score).toBe(0);
  });
  it('a place for a speed: north or south, at any longitude', async () => {
    const s = one({ kind: 'find', kmh: 840 });
    for (const p of [{ lat: 60, lon: 0 }, { lat: -60, lon: 170 }]) expect((await points(s, p)).score).toBe(100);
    expect((await points(s, { lat: 30, lon: 0 })).score).toBe(0);
  });
  it('an order: by the pairs that are right', async () => {
    const s = one({ kind: 'order', places: ['oslo', 'quito', 'rome', 'cairo'] });
    expect((await points(s, { order: ['quito', 'cairo', 'rome', 'oslo'] })).score).toBe(100);
    expect((await points(s, { order: ['cairo', 'quito', 'rome', 'oslo'] })).score).toBe(83);
    expect((await points(s, { order: ['oslo', 'rome', 'cairo', 'quito'] })).score).toBe(0);
    refused(() => game.score(s, { order: ['quito', 'quito', 'rome', 'oslo'] }, nowhere, 0, env), 'bad_answer');
  });
  it('refuses an answer to another kind of task, and says nothing in a test', () => {
    const s = one({ kind: 'speed', place: 'quito' }, { show: false });
    refused(() => game.score(s, { lat: 1, lon: 1 }, nowhere, 0, env), 'bad_answer');
    refused(() => game.score(s, { kmh: 1 }, nowhere, 1, env), 'bad_round');
    for (const a of [null, {}, { kmh: -1 }, { kmh: 1.5 }, { kmh: 1701 }, { lat: 91, lon: 0 }, { order: [1, 2, 3, 4] }, { order: ['quito'] }]) refused(() => game.validateAnswer(a, s), 'bad_answer');
    const row = { round: 0, score: 3, distance_m: 9 };
    expect(game.feedback(s, row)).toEqual({ stored: true });
    expect(game.feedback({ ...s, show: true }, row)).toEqual({ score: 3, off: 9 });
  });
});

it('a session over the API: the first answer counts', async () => {
  const call = async (path: string, body: unknown, headers: Record<string, string> = {}) => {
    const r = await exports.default.fetch(`https://geoclass.test/api/${path}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body),
    });
    expect(r.status).toBeLessThan(300);
    return (await r.json()) as Record<string, any>;
  };
  const { token } = await call('sessions', { name: 'spin', game: 'spin', spin: asked({ kinds: ['find'], count: 2 }) }, { Authorization: 'Bearer test-teacher-key' });
  const { settings } = await call('join', { token });
  expect(settings.tasks).toHaveLength(2);
  const send = (submissionId: string, lat: number) => call('submit', { token, submissionId, participantId: 'par-0000-spin', round: 1, answer: { lat, lon: 5 }, lat, lon: 5 });
  const first = await send('sub-0000-spin1', 90);
  expect(first).toMatchObject({ duplicate: false });
  expect(await send('sub-0000-spin2', 1)).toMatchObject({ duplicate: true, score: first.score });
});

import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import grid from '../../assets/rivers/drops.json';
import data from '../../assets/rivers/tasks.json';
import { sameWay, wayFrom } from '../src/games/drop';
import { riverGame as game } from '../src/games/rivers';
import { HttpError } from '../src/validate';

// Stage 4 of the river game: "Follow the drop".

const env = {} as Env, nowhere = { lat: 0, lon: 0 };
type R = { id: string; ka: string; to: number | null; km: number };
const rivers = data.rivers as unknown as R[];
const byId = (id: string) => rivers.find((r) => r.id === id)!;
const river = (ka: string) => rivers.filter((r) => r.ka === ka).reduce((a, b) => (b.km > a.km ? b : a));
const ids = (...names: string[]) => names.map((n) => river(n).id);
const names = (way: string[]) => way.map((id) => byId(id).ka);
const asked = (more = {}) => ({ mode: 'drop', system: null, by: 'game', count: 5, level: 'normal', names: true, show: true, ...more });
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
/** Valleys on both sides of the Likhi range, about 30 km apart. */
const khashuri = { lat: 42.1, lon: 43.65 }, kharagauli = { lat: 42.0, lon: 43.25 };

describe('the places for a drop', () => {
  it('the grid is whole, and its rivers are known', () => {
    let cells = 0;
    for (let i = 1; i < grid.runs.length; i += 2) cells += grid.runs[i];
    expect(cells).toBe(grid.width * grid.height);
    for (const id of grid.rivers) expect(byId(id).km).toBeGreaterThanOrEqual(12);
  });
  it('the two sides of the Likhi range', () => {
    const east = wayFrom(null, khashuri.lat, khashuri.lon)!, west = wayFrom(null, kharagauli.lat, kharagauli.lon)!;
    expect([east.sea, names(east.way).at(-1)]).toEqual(['caspian', 'მტკვარი']);
    expect([west.sea, names(west.way).slice(-3)]).toEqual(['black', ['ძირულა', 'ყვირილა', 'რიონი']]);
  });
  it('a system ends its ways at its own river, and keeps its shorter ones', () => {
    const id = river('რიონი').id;
    expect(names(wayFrom(id, kharagauli.lat, kharagauli.lon)!.way).at(-1)).toBe('რიონი');
    expect(wayFrom(id, khashuri.lat, khashuri.lon)).toBeNull();
  });
  it('not in the sea nor outside the map', () => {
    for (const [lat, lon] of [[42, 41], [0, 0], [41.7, 50], [NaN, 43]]) expect(wayFrom(null, lat, lon)).toBeNull();
  });
});

describe('drawing the drops', () => {
  it('both seas, each time another river, and a way that is known', () => {
    for (let n = 0; n < 5; n++) {
      const { tasks } = make({ count: 10 });
      const ways = tasks.map((t: any) => wayFrom(null, t.lat, t.lon)!);
      expect(ways).toHaveLength(10);
      expect(ways.filter((w: any) => w.sea === 'black')).toHaveLength(5);
      expect(new Set(ways.map((w: any) => w.way[0])).size).toBe(10);
    }
  });
  it('every system has enough for the longest game', () => {
    for (const { id } of data.systems) {
      for (const t of make({ system: id, count: 10 }).tasks) expect(wayFrom(id, t.lat, t.lon)!.way.at(-1)).toBe(id);
    }
  });
  it('the student may put the drops', () => expect(make({ by: 'student', count: 3 }).tasks).toEqual([{}, {}, {}]));
  it('refuses nonsense; a backup keeps the drops', () => {
    for (const m of [{ system: 'x' }, { by: 'x' }, { count: 0 }, { count: 11 }, { level: 'x' }, { names: 1 }, { show: null }]) refused(() => make(m));
    for (const by of ['game', 'student']) {
      const s = make({ by });
      expect(game.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    }
    refused(() => game.restoreSettings({ ...make(), tasks: [{ lat: 42, lon: 41 }] }));
    refused(() => game.restoreSettings({ ...make(), tasks: [] }));
  });
});

describe('points', () => {
  const s = game.restoreSettings({ ...asked({ by: 'student' }), tasks: [{}] });
  const right = ids('ძირულა', 'ყვირილა', 'რიონი');
  const told = async (settings: Record<string, unknown>, answer: object) => {
    const a = game.validateAnswer(answer, settings), r = await game.score(settings, a, nowhere, 0, env);
    return { ...game.feedback(settings, { ...r, distance_m: null, answer: JSON.stringify(a) }), score: r.score } as Record<string, any>;
  };
  it('the order counts, and what is left out or too many', () => {
    expect(sameWay(['a', 'b', 'c'], ['a', 'b', 'c'])).toBe(1);
    expect(sameWay(['a', 'b', 'c'], ['a', 'c'])).toBeCloseTo(2 / 3);
    expect(sameWay(['a', 'b'], ['b', 'a'])).toBe(0.5);
    expect(sameWay(['a', 'b'], ['a', 'x', 'y', 'b'])).toBe(0.5);
    expect(sameWay(['a'], ['x'])).toBe(0);
  });
  it('30 for the sea and 70 for the way', async () => {
    const way = wayFrom(null, kharagauli.lat, kharagauli.lon)!.way;
    expect(way.slice(-3)).toEqual(right);
    expect(await told(s, { ...kharagauli, sea: 'black', way })).toEqual({ score: 100, sea: 'black', way });
    expect((await told(s, { ...kharagauli, sea: 'caspian', way })).score).toBe(70);
    expect((await told(s, { ...kharagauli, sea: 'black', way: ids('მტკვარი') })).score).toBe(30);
  });
  it('where the game puts the drop, the place sent does not matter', async () => {
    const g = game.restoreSettings({ ...asked(), tasks: [khashuri] });
    expect((await told(g, { ...kharagauli, sea: 'caspian', way: wayFrom(null, khashuri.lat, khashuri.lon)!.way })).score).toBe(100);
  });
  it('an unsure place and a bad answer are refused; an exam says nothing', async () => {
    const ok = { ...kharagauli, sea: 'black', way: right };
    refused(() => game.score(s, { ...ok, lat: 42, lon: 41 }, nowhere, 0, env), 'rivers_bad_place');
    refused(() => game.score(s, ok, nowhere, 1, env), 'bad_round');
    for (const m of [{ sea: 'x' }, { way: [] }, { way: ['x'] }, { way: [right[0], right[0]] }, { lat: 'x' }]) refused(() => game.validateAnswer({ ...ok, ...m }, s), 'bad_answer');
    expect(game.feedback({ ...s, show: false }, { round: 0, score: 5, distance_m: null, answer: '{}' })).toEqual({ stored: true });
  });
});

it('a whole session over the API', async () => {
  const call = async (path: string, body: unknown, headers: Record<string, string> = {}) => {
    const r = await exports.default.fetch(`https://geoclass.test/api/${path}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body),
    });
    expect(r.status).toBeLessThan(300);
    return (await r.json()) as Record<string, any>;
  };
  const { token } = await call('sessions', { name: 'drop', game: 'rivers', rivers: asked({ count: 2 }) }, { Authorization: 'Bearer test-teacher-key' });
  const { settings } = await call('join', { token });
  expect(settings).toMatchObject({ mode: 'drop', least: 25 });
  const { lat, lon } = settings.tasks[1], right = wayFrom(null, lat, lon)!;
  const send = (submissionId: string, way: string[]) =>
    call('submit', { token, submissionId, participantId: 'par-0000-drop', round: 1, answer: { lat, lon, sea: right.sea, way }, lat, lon });
  expect(await send('sub-0000-drop1', right.way)).toMatchObject({ duplicate: false, score: 100, way: right.way });
  expect(await send('sub-0000-drop2', right.way.slice(0, 1))).toMatchObject({ duplicate: true, score: 100 });
});

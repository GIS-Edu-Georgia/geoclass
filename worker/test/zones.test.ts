import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import { zones } from '../src/games/zones';
import { HttpError } from '../src/validate';

const auth = { Authorization: 'Bearer test-teacher-key' };
const call = (method: string, path: string, body?: unknown, headers: Record<string, string> = auth) =>
  exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

const question = (zone: string) => ({ zone, choices: ['tundra', 'taiga', 'desert', 'ice'] });
const quiz = () => ({ level: 'easy', rounds: [question('taiga'), question('desert')] });
const env = {} as Env;
const at0 = { lat: 0, lon: 0 };
const of = (o: unknown) => zones.settings({ zones: o }, env) as any;

function refused(fn: () => unknown) {
  let error: unknown;
  try {
    fn();
  } catch (e) {
    error = e;
  }
  expect(error).toBeInstanceOf(HttpError);
  expect((error as HttpError).status).toBe(400);
}

describe('which zone is it', () => {
  it('keeps the known fields only, up to twelve questions', () => {
    expect(of({ ...quiz(), extra: 1, startedAt: 5 })).toEqual(quiz());
    const ids = [...'abcdefghijkl'];
    const many = ids.map((zone, i) => ({ zone, choices: [0, 1, 2, 3].map((n) => ids[(i + n) % 12]) }));
    expect(of({ level: 'hard', rounds: many }).rounds).toHaveLength(12);
  });

  it('refuses what is no quiz', () => {
    for (const change of [
      { level: 'medium' }, { level: 'toString' }, { level: 1 }, { rounds: [] }, { rounds: 'x' }, { rounds: [null] },
      { rounds: [question('savanna')] }, { rounds: [{ zone: 'taiga', choices: ['taiga'] }] },
      { rounds: [{ zone: 'taiga', choices: ['taiga', 'taiga', 'ice', 'desert'] }] },
      { rounds: [question('taiga'), question('taiga')] },
      { rounds: [{ zone: 'Bad Id', choices: ['Bad Id', 'taiga', 'ice', 'desert'] }] },
      { rounds: Array.from({ length: 13 }, (_, i) => ({ zone: `z${i}`, choices: [`z${i}`, 'a', 'b', 'c'] })) },
    ]) refused(() => of({ ...quiz(), ...change }));
    refused(() => of(undefined));
  });

  it('a right answer is 100, a wrong one 0, and only one of the four is taken', async () => {
    const s = of(quiz());
    const score = async (pick: unknown, n = 0) => (await zones.score(s, zones.validateAnswer({ pick }, s), at0, n, env)).score;
    expect(await score('taiga')).toBe(100);
    expect(await score('ice')).toBe(0);
    expect(await score('desert', 1)).toBe(100);
    for (const pick of [undefined, null, 5, 'Bad Id']) refused(() => zones.validateAnswer({ pick }, s));
    await expect(score('savanna')).rejects.toMatchObject({ status: 400 });
    await expect(score('taiga', 2)).rejects.toMatchObject({ status: 400 });
  });

  it('a restored session keeps its clock', () => {
    expect(zones.restoreSettings({ ...quiz(), startedAt: 10, endsAt: 'x' })).toEqual({ ...quiz(), startedAt: 10 });
  });

  it('through the API: waits for the clock, takes the first answer, forgets with a reset', async () => {
    const made = await call('POST', 'sessions', { name: 'zones', game: 'zones', zones: quiz() });
    expect(made.status).toBe(201);
    const { session, token } = (await made.json()) as { session: { id: string }; token: string };
    const join = async () => ((await (await call('POST', 'join', { token }, {})).json()) as any).settings;
    const play = (submissionId: string, pick: string, round = 0) =>
      call('POST', 'submit', { token, submissionId, participantId: 'par-0000-zone1', answer: { pick }, lat: 0, lon: 0, round }, {});
    const before = await join();
    expect(before).toMatchObject({ rounds: [], count: 2 });
    expect(JSON.stringify(before)).not.toContain('taiga');
    expect((await play('sub-0000-zone0', 'taiga')).status).toBe(409);

    expect((await call('POST', `sessions/${session.id}/timer`, { seconds: 300 })).status).toBe(200);
    expect((await join()).rounds).toEqual(quiz().rounds);
    expect(await (await play('sub-0000-zone1', 'ice')).json()).toMatchObject({ duplicate: false, score: 0 });
    expect(await (await play('sub-0000-zone2', 'taiga')).json()).toMatchObject({ duplicate: true, score: 0 });
    expect(await (await play('sub-0000-zone3', 'desert', 1)).json()).toMatchObject({ duplicate: false, score: 100 });

    expect((await call('DELETE', `sessions/${session.id}/responses`)).status).toBeLessThan(300);
    const reset = await join();
    expect(reset.rounds).toEqual([]);
    expect(reset.resetAt).toBeGreaterThan(0);
  });

  const finding = () => ({ level: 'hard', mode: 'find', rounds: [{ zone: 'desert' }, { zone: 'wetlands' }] });

  it('finding: keeps only the zones to find, and refuses the unknown', () => {
    expect(of({ ...finding(), extra: 1, rounds: [question('desert'), { zone: 'wetlands' }] })).toEqual(finding());
    for (const change of [
      { mode: 'other' }, { mode: null }, { rounds: [{ zone: 'moon' }] }, { rounds: [{ zone: 'taiga' }, { zone: 'taiga' }] }, { rounds: [] },
    ]) refused(() => of({ ...finding(), ...change }));
    expect(zones.restoreSettings({ ...finding(), startedAt: 10 })).toEqual({ ...finding(), startedAt: 10 });
  });

  it('the relief under the zones is kept in both ways of playing, and only when chosen', () => {
    for (const make of [quiz, finding]) {
      expect(of({ ...make(), relief: true })).toEqual({ ...make(), relief: true });
      expect(zones.restoreSettings({ ...make(), relief: true, startedAt: 10 })).toEqual({ ...make(), relief: true, startedAt: 10 });
      expect(of({ ...make(), relief: false })).toEqual(make());
      for (const relief of [1, 'true', null, {}]) refused(() => of({ ...make(), relief }));
    }
  });

  it('students are told of the relief before the start', () => {
    expect(zones.studentView(of({ ...finding(), relief: true }), 'par-0000-aaaa')).toMatchObject({ relief: true, rounds: [] });
  });

  // The same places as in the app's test (test/zone_touch_test.dart): both must judge a touch alike.
  it('finding: well-known places lie in their zones', async () => {
    const places: [number, number, string[]][] = [
      [0.497, 0.401, ['desert']], [0.297, 0.543, ['rainforest', 'equatorial']], [0.817, 0.145, ['taiga']],
      [0.747, 0.067, ['tundra']], [0.358, 0.074, ['ice']], [0.566, 0.54, ['savanna']], [0.653, 0.23, ['steppe']],
      [0.504, 0.288, ['mediterranean']], [0.497, 0.226, ['broadleaf']], [0.878, 0.625, ['reefs']],
      [0.236, 0.205, ['taiga', 'wetlands']], [0.358, 0.361, []],
    ];
    const ids = ['taiga', 'tundra', 'mediterranean', 'rainforest', 'equatorial', 'desert', 'ice', 'reefs', 'savanna', 'steppe', 'wetlands', 'broadleaf'];
    const s = of({ level: 'hard', mode: 'find', rounds: ids.map((zone) => ({ zone })) });
    for (const [x, y, want] of places) {
      const got = [];
      for (const [n, id] of ids.entries()) {
        const { score } = await zones.score(s, zones.validateAnswer({ x, y, near: 0 }, s), at0, n, env);
        if (score === 100) got.push(id);
      }
      expect(got, `${x} ${y}`).toEqual(want);
    }
  });

  it('finding: a finger may miss a little, but not as much as it says', async () => {
    const s = of(finding());
    const score = async (x: number, near: number, n = 0) =>
      (await zones.score(s, zones.validateAnswer({ x, y: 0.401, near }, s), at0, n, env)).score;
    // From the Sahara west into the ocean.
    let edge = 0.497;
    while ((await score(edge, 0)) === 100) edge -= 0.001;
    expect(await score(edge - 0.005, 0)).toBe(0);
    expect(await score(edge - 0.005, 0.015)).toBe(100);
    expect(await score(edge - 0.03, 0.015)).toBe(0);
    expect(await score(edge - 0.06, 1)).toBe(0);
    await expect(score(0.5, 0, 2)).rejects.toBeInstanceOf(HttpError);
    const good = { x: 0.5, y: 0.5, near: 0.01 };
    expect(zones.validateAnswer({ ...good, extra: 1 }, s)).toEqual(good);
    for (const change of [{ x: -0.1 }, { x: 1.1 }, { y: '0.5' }, { y: NaN }, { near: -1 }, { near: undefined }])
      refused(() => zones.validateAnswer({ ...good, ...change }, s));
    refused(() => zones.validateAnswer({ pick: 'desert' }, s));
  });

  const GEORGIA = ['ge_colchis', 'ge_dry', 'ge_forest', 'ge_msteppe', 'ge_subalpine', 'ge_alpine', 'ge_nival'];

  it('Georgia: its own zones only, in both ways of playing', () => {
    const naming = { level: 'ge_easy', rounds: [{ zone: 'ge_dry', choices: ['ge_forest', 'ge_dry', 'ge_nival', 'ge_colchis'] }] };
    const georgia = { level: 'ge_hard', mode: 'find', rounds: GEORGIA.map((zone) => ({ zone })) };
    for (const good of [naming, georgia]) {
      expect(of({ ...good, extra: 1 })).toEqual(good);
      expect(zones.restoreSettings({ ...good, startedAt: 10 })).toEqual({ ...good, startedAt: 10 });
    }
    // Apps that do not know the level say so before the start, not only at it.
    expect(zones.studentView(of(georgia), 'par-0000-aaaa')).toMatchObject({ level: 'ge_hard', rounds: [] });
    refused(() => of({ ...georgia, rounds: [{ zone: 'taiga' }] }));
    refused(() => of({ ...georgia, level: 'hard' }));
    refused(() => of({ ...naming, rounds: quiz().rounds }));
    refused(() => of({ ...naming, rounds: [{ zone: 'ge_dry', choices: ['ge_dry', 'ge_forest', 'ge_nival', 'taiga'] }] }));
  });

  // The same places as in the app's test (test/zones_georgia_test.dart).
  it('Georgia: well-known places lie in their zones', async () => {
    const s = of({ level: 'ge_hard', mode: 'find', rounds: GEORGIA.map((zone) => ({ zone })) });
    const places: [string, number, number, string | null][] = [
      ['Poti', 41.67, 42.15, 'ge_colchis'], ['Marneuli', 44.8, 41.475, 'ge_dry'], ['Shiraki', 46.25, 41.38, 'ge_dry'],
      ['Gori', 44.11, 41.98, 'ge_forest'], ['Akhalkalaki', 43.48, 41.41, 'ge_msteppe'], ['the Jvari pass', 44.45, 42.505, 'ge_subalpine'],
      ['the Abano pass', 45.52, 42.29, 'ge_alpine'], ['Shkhara', 43.11, 43.0, 'ge_nival'], ['the Black Sea', 41.0, 42.0, null],
    ];
    for (const [name, lon, lat, want] of places) {
      const at = { x: (lon - 39.92) / 7.06, y: (43.7 - lat) / 2.7, near: 0.003 };
      const got = [];
      for (const [n, id] of GEORGIA.entries())
        if ((await zones.score(s, zones.validateAnswer(at, s), at0, n, env)).score === 100) got.push(id);
      if (want) expect(got, name).toContain(want);
      else expect(got, name).toEqual([]);
      expect(got.length, name).toBeLessThan(4);
    }
  });

  it('finding through the API: the first touch counts', async () => {
    const made = await call('POST', 'sessions', { name: 'find', game: 'zones', zones: finding() });
    expect(made.status).toBe(201);
    const { session, token } = (await made.json()) as { session: { id: string }; token: string };
    const join = async () => ((await (await call('POST', 'join', { token }, {})).json()) as any).settings;
    expect(await join()).toMatchObject({ mode: 'find', rounds: [], count: 2 });
    expect((await call('POST', `sessions/${session.id}/timer`, { seconds: 300 })).status).toBe(200);
    expect((await join()).rounds).toEqual(finding().rounds);
    const play = async (submissionId: string, x: number, y: number, round: number) =>
      (await call('POST', 'submit', { token, submissionId, participantId: 'par-0000-find1', answer: { x, y, near: 0.01 }, lat: 0, lon: 0, round }, {})).json();
    expect(await play('sub-0000-find1', 0.497, 0.401, 0)).toMatchObject({ duplicate: false, score: 100 });
    expect(await play('sub-0000-find2', 0.358, 0.361, 0)).toMatchObject({ duplicate: true, score: 100 });
    expect(await play('sub-0000-find3', 0.358, 0.361, 1)).toMatchObject({ duplicate: false, score: 0 });
  });
});

import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import { MAX_MOVES, rings, turning, turnNames } from '../src/games/turning';
import { HttpError } from '../src/validate';

const auth = { Authorization: 'Bearer test-teacher-key' };
const call = (method: string, path: string, body?: unknown, headers: Record<string, string> = auth) =>
  exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

// Five places; both rounds are mixed by known turns.
const triples = [[0, 1, 2], [2, 3, 4]];
const names = () => ({
  level: 'easy',
  kind: 'regions',
  places: ['ge_a', 'ge_b', 'ge_c', 'ge_d', 'ge_e'],
  triples,
  rounds: [{ at: turnNames([0, 1, 2, 3, 4], triples, [[0, 1]]) }, { at: turnNames([0, 1, 2, 3, 4], triples, [[0, 1], [1, 0]]) }],
});
const round = (at: number[]) => ({ place: 'borjomi', choices: ['mestia', 'borjomi', 'poti', 'tbilisi'], at });
const discs = () => ({ level: 'hard', rounds: [round([1, 2, 3, 11]), round([5, 5, 5, 5])] });

const env = {} as Env;
const at0 = { lat: 0, lon: 0 };
const namesOf = (o: unknown) => turning.settings({ turning: o }, env) as any;
const discsOf = (o: unknown) => rings.settings({ rings: o }, env) as any;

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

describe('turned games: settings', () => {
  it('keeps the known fields only', () => {
    expect(namesOf({ ...names(), extra: 1, startedAt: 5 })).toEqual(names());
    expect(discsOf({ ...discs(), extra: 1 })).toEqual(discs());
    const one = { ...names(), kind: 'municipalities', region: 'ge_imereti' };
    expect(namesOf(one)).toEqual(one);
  });

  it('refuses names that are not a mixed map', () => {
    for (const change of [
      { level: 'toString' }, { level: 1 }, { kind: 'x' }, { kind: 'municipalities' }, { region: 'ge_imereti' },
      { places: ['ge_a', 'ge_a', 'ge_c', 'ge_d', 'ge_e'] }, { triples: [] }, { triples: [[0, 1, 1]] }, { triples: [[0, 1, 5]] },
      { rounds: [] }, { rounds: Array(6).fill(names().rounds[0]) }, { rounds: [{ at: [0, 1, 2, 3, 4] }] },
      { rounds: [{ at: [1, 1, 2, 3, 4] }] }, { rounds: [{ at: [1, 0] }] }, { rounds: [null] },
    ]) refused(() => namesOf({ ...names(), ...change }));
    refused(() => namesOf(undefined));
  });

  it('refuses rings that do not fit the level', () => {
    for (const rounds of [[round([1, 2, 3])], [round([0, 2, 3, 4])], [round([1, 2, 3, 12])], [{ ...round([1, 2, 3, 4]), place: 'gori' }],
      [{ ...round([1, 2, 3, 4]), choices: ['borjomi'] }], []]) refused(() => discsOf({ ...discs(), rounds }));
  });

  it('a student gets the maps only after the start', () => {
    const before = turning.studentView(namesOf(names()), 's');
    expect(before).toMatchObject({ rounds: [], count: 2 });
    const after = turning.studentView({ ...namesOf(names()), startedAt: 10, endsAt: 20, resetAt: 3 }, 's');
    expect(after).toMatchObject({ rounds: names().rounds, endsAt: 20, resetAt: 3 });
    expect(JSON.stringify(rings.studentView(discsOf(discs()), 's'))).not.toContain('borjomi');
  });

  it('a restored session keeps its clock', () => {
    expect(turning.restoreSettings({ ...names(), startedAt: 10, endsAt: 'x' })).toEqual({ ...names(), startedAt: 10 });
  });
});

describe('turned games: scoring', () => {
  const s = namesOf(names());
  const score = (moves: number[][], n = 0) => (turning.score(s, turning.validateAnswer({ moves }, s), at0, n, env) as any).score;
  it('names: 100 when all are right, a share of those put right, nothing for doing nothing', () => {
    expect(score([[0, 0]])).toBe(100);
    expect(score([[0, 1], [0, 1]])).toBe(100);
    expect(score([])).toBe(0);
    expect(score([[1, 1]])).toBe(0);
    expect(score([[1, 1], [0, 0]], 1)).toBe(100);
    // After the first turn back the names 3 and 4 stand right again, and one of the other three by chance or not.
    const part = score([[1, 1]], 1);
    expect(part).toBeGreaterThan(0);
    expect(part).toBeLessThan(100);
  });

  it('names: refuses turns that do not exist', () => {
    for (const moves of [[[2, 0]], [[0, 2]], [[0]], ['x'], null, Array(MAX_MOVES + 1).fill([0, 1])]) {
      refused(() => turning.validateAnswer({ moves }, s));
    }
    refused(() => turning.score(s, { moves: [] }, at0, 2, env));
  });

  const d = discsOf(discs());
  const ringScore = (moves: number[][], pick?: unknown) => (rings.score(d, rings.validateAnswer({ moves, pick }, d), at0, 0, env) as any).score;
  // Linked: each turn takes the next ring with it. [1,2,3,11] -> [0,1,3,11] -> [0,0,2,11] -> [0,0,0,9] -> whole.
  const whole = [[0, -1], [1, -1], [2, -2], [3, 3]];
  it('rings: 80 for the whole map and 20 for the place, asked only then', () => {
    expect(ringScore(whole, 'borjomi')).toBe(100);
    expect(ringScore(whole, 'poti')).toBe(80);
    expect(ringScore(whole)).toBe(80);
    expect(ringScore(whole.slice(0, 3), 'borjomi')).toBe(60);
    expect(ringScore([], 'borjomi')).toBe(0);
  });

  it('rings: refuses turns that do not exist', () => {
    for (const moves of [[[4, 1]], [[0, 0]], [[0, 12]], [[0, 0.5]]]) refused(() => rings.validateAnswer({ moves }, d));
    refused(() => rings.validateAnswer({ moves: [], pick: 5 }, d));
  });
});

describe('turned games through the API', () => {
  it('waits for the clock, scores once, forgets with a reset', async () => {
    const made = await call('POST', 'sessions', { name: 'turning', game: 'turning', turning: names() });
    expect(made.status).toBe(201);
    const { session, token } = (await made.json()) as { session: { id: string }; token: string };
    const join = async () => ((await (await call('POST', 'join', { token }, {})).json()) as any).settings;
    const play = (submissionId: string, moves: number[][]) =>
      call('POST', 'submit', { token, submissionId, participantId: 'par-0000-turn1', answer: { moves }, lat: 0, lon: 0, round: 0 }, {});
    expect((await join()).rounds).toEqual([]);
    const early = await play('sub-0000-turn0', [[0, 0]]);
    expect(early.status).toBe(409);
    expect(await early.json()).toEqual({ error: 'not_started' });

    expect((await call('POST', `sessions/${session.id}/timer`, { seconds: 300 })).status).toBe(200);
    const open = await join();
    expect(open.rounds).toEqual(names().rounds);
    expect(open.endsAt - open.startedAt).toBe(300);
    expect(await (await play('sub-0000-turn1', [[1, 1], [0, 0]])).json()).toMatchObject({ duplicate: false, score: 0 });
    expect(await (await play('sub-0000-turn2', [[0, 0]])).json()).toMatchObject({ duplicate: true, score: 0 });

    expect((await call('DELETE', `sessions/${session.id}/responses`)).status).toBeLessThan(300);
    const reset = await join();
    expect(reset.rounds).toEqual([]);
    expect(reset.resetAt).toBeGreaterThan(0);
  });
});

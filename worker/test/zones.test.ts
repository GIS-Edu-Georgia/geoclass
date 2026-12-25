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

  it('a right answer is 100, a wrong one 0, and only one of the four is taken', () => {
    const s = of(quiz());
    const score = (pick: unknown, n = 0) => (zones.score(s, zones.validateAnswer({ pick }, s), at0, n, env) as any).score;
    expect(score('taiga')).toBe(100);
    expect(score('ice')).toBe(0);
    expect(score('desert', 1)).toBe(100);
    for (const pick of [undefined, null, 5, 'Bad Id']) refused(() => zones.validateAnswer({ pick }, s));
    refused(() => score('savanna'));
    refused(() => score('taiga', 2));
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
});

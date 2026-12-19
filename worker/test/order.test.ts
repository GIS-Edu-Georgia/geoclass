import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import { order } from '../src/games/order';
import { HttpError } from '../src/validate';

const auth = { Authorization: 'Bearer test-teacher-key' };

function call(method: string, path: string, body?: unknown, headers: Record<string, string> = auth) {
  return exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

const item = (id: string) => ({ id, ka: `ka-${id}`, en: `en-${id}` });
const question = (ids: string[], right = ids) => ({ items: ids.map(item), order: right });
const valid = () => ({
  map: 'world',
  direction: 'ns',
  questions: [question(['a', 'b', 'c', 'd']), question(['e', 'f', 'g', 'h', 'i'], ['i', 'h', 'g', 'f', 'e'])],
});
const settingsOf = (o: unknown) => order.settings({ order: o }, {} as Env) as ReturnType<typeof valid>;
const env = {} as Env;
const place = { lat: 0, lon: 0 };

function refused(fn: () => unknown) {
  try {
    fn();
  } catch (e) {
    expect(e).toBeInstanceOf(HttpError);
    expect((e as HttpError).status).toBe(400);
    return;
  }
  throw new Error('not refused');
}

describe('order game settings', () => {
  it('accepts a valid body', () => {
    expect(settingsOf(valid())).toEqual(valid());
  });

  it('refuses bad maps, directions, sizes and orders', () => {
    const cases: ((v: ReturnType<typeof valid>) => void)[] = [
      (v) => (v.map = 'Mars'),
      (v) => (v.direction = 'up'),
      (v) => (v.questions[0] = question(['a', 'b', 'c'])),
      (v) => (v.questions[0] = question(['a', 'b', 'c', 'd', 'e', 'f', 'g'])),
      (v) => (v.questions = Array.from({ length: 11 }, () => question(['a', 'b', 'c', 'd']))),
      (v) => (v.questions = []),
      (v) => (v.questions[0].order = ['a', 'b', 'c', 'x']),
      (v) => (v.questions[0].order = ['a', 'b', 'c']),
      (v) => (v.questions[0] = question(['a', 'a', 'c', 'd'])),
      (v) => (v.questions[0].items[0].ka = 'x'.repeat(81)),
    ];
    for (const change of cases) {
      const v = valid();
      change(v);
      refused(() => settingsOf(v));
    }
    refused(() => order.settings({}, env));
  });

  it('restores what it accepts and refuses the rest', () => {
    expect(order.restoreSettings(valid())).toEqual(valid());
    refused(() => order.restoreSettings({ ...valid(), direction: 'x' }));
  });
});

describe('order game student view', () => {
  it('never shows the right order, keeps the places and is stable per session', () => {
    const s = settingsOf(valid());
    const view = order.studentView(s, 'session-1');
    expect(JSON.stringify(view).includes('"order"')).toBe(false);
    const qs = view.questions as { items: { id: string }[] }[];
    expect(qs[0].items.map((i) => i.id).sort()).toEqual(['a', 'b', 'c', 'd']);
    expect(qs[1].items.map((i) => i.id).sort()).toEqual(['e', 'f', 'g', 'h', 'i']);
    expect(order.studentView(s, 'session-1')).toEqual(view);
    expect(view.map).toBe('world');
    expect(view.direction).toBe('ns');
  });
  it('never hands out a list already in the right order', () => {
    const s = settingsOf(valid());
    for (let n = 0; n < 300; n++) {
      const qs = order.studentView(s, `session-${n}`).questions as { items: { id: string }[] }[];
      qs.forEach((q, i) => expect(q.items.map((x) => x.id)).not.toEqual(s.questions[i].order));
    }
  });
});

describe('order game scoring', () => {
  const s = settingsOf(valid());
  const score = (ids: string[], round = 0) => (order.score(s, order.validateAnswer({ order: ids }, s), place, round, env) as { score: number }).score;

  it('counts the pairs in the right order', () => {
    expect(score(['a', 'b', 'c', 'd'])).toBe(100);
    expect(score(['d', 'c', 'b', 'a'])).toBe(0);
    expect(score(['b', 'a', 'c', 'd'])).toBe(83);
    expect(score(['i', 'h', 'g', 'f', 'e'], 1)).toBe(100);
  });

  it('refuses answers that are not an order of the question', () => {
    for (const bad of [['a', 'b', 'c'], ['a', 'a', 'b', 'c'], ['a', 'b', 'c', 'x'], 'abcd', null]) {
      refused(() => order.score(s, order.validateAnswer({ order: bad }, s), place, 0, env));
    }
    refused(() => order.score(s, { order: ['a', 'b', 'c', 'd'] }, place, 2, env));
    refused(() => order.score(s, { order: ['a', 'b', 'c', 'd'] }, place, 'x', env));
  });

  it('feedback is the score alone', () => {
    expect(order.feedback(s, { round: 0, score: 83, distance_m: null })).toEqual({ score: 83 });
  });
});

describe('order game through the API', () => {
  it('creates, joins and scores; the first answer of a round counts', async () => {
    const made = await call('POST', 'sessions', { name: 'order', game: 'order', order: valid() });
    expect(made.status).toBe(201);
    const { token } = (await made.json()) as { token: string };
    const joined = (await (await call('POST', 'join', { token }, {})).json()) as { game: string; settings: Record<string, unknown> };
    expect(joined.game).toBe('order');
    expect(JSON.stringify(joined.settings).includes('"order"')).toBe(false);
    const play = (ids: string[], submissionId: string) =>
      call('POST', 'submit', { token, submissionId, participantId: 'par-0000-order1', answer: { order: ids }, lat: 0, lon: 0, round: 0 }, {});
    const first = await play(['b', 'a', 'c', 'd'], 'sub-0000-order1');
    expect(first.status).toBe(201);
    expect(await first.json()).toEqual({ ok: true, duplicate: false, score: 83 });
    const again = await play(['a', 'b', 'c', 'd'], 'sub-0000-order2');
    expect(((await again.json()) as { score: number }).score).toBe(83);
  });
});

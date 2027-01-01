import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import { moduleIds } from '../src/games/registry';
import { studentSettings } from '../src/index';

// When a teacher clears the answers, a student's device forgets its own copy of them only if it is told: by a new
// resetAt in the settings it gets. Without it the device goes on showing the old scores and lets no one answer again.

const auth = { Authorization: 'Bearer test-teacher-key' };
const call = (method: string, path: string, body?: unknown, headers: Record<string, string> = auth) =>
  exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

/** As little as every game can show a student. */
const bare = { answers: 'online', secrets: [], points: [], questions: [], rounds: [], tasks: [], pairs: [], order: [], deck: [], spots: [], names: [], at: 0 };

describe('clearing the answers reaches the students', () => {
  for (const game of [...moduleIds(), 'coordinates', 'mapping', 'cards', 'evidence', 'plates', 'puzzle', 'layout']) {
    it(`${game}: the device is told, and only after a clearing`, () => {
      expect(studentSettings(game, { ...bare, resetAt: 7 }, 's').resetAt).toBe(7);
      expect(studentSettings(game, { ...bare }, 's')).not.toHaveProperty('resetAt');
    });
  }

  it('put in order: a student who joins again can answer again', async () => {
    const items = ['a', 'b', 'c', 'd'].map((id) => ({ id, ka: `ka-${id}`, en: `en-${id}` }));
    const order = { map: 'world', direction: 'ns', questions: [{ items, order: ['a', 'b', 'c', 'd'] }] };
    const made = await call('POST', 'sessions', { name: 'order', game: 'order', order });
    expect(made.status).toBe(201);
    const { session, token } = (await made.json()) as { session: { id: string }; token: string };
    const join = async () => ((await (await call('POST', 'join', { token }, {})).json()) as { settings: Record<string, unknown> }).settings;
    const play = async (submissionId: string, ids: string[]) =>
      (await call('POST', 'submit', { token, submissionId, participantId: 'par-0000-reset', answer: { order: ids }, lat: 0, lon: 0, round: 0 }, {})).json();
    expect(await join()).not.toHaveProperty('resetAt');
    expect(await play('sub-0000-reset1', ['d', 'c', 'b', 'a'])).toMatchObject({ duplicate: false, score: 0 });

    expect((await call('DELETE', `sessions/${session.id}/responses`)).status).toBeLessThan(300);
    const after = await join();
    expect(after.resetAt).toBeGreaterThan(0);
    // The right order still stays with the teacher.
    expect(JSON.stringify(after)).not.toContain('"order"');
    expect(await play('sub-0000-reset2', ['a', 'b', 'c', 'd'])).toMatchObject({ duplicate: false, score: 100 });
  });
});

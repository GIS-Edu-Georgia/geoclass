import { env, exports } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';

const KEY = 'test-teacher-key';
let room: string;
let n = 0;

function call(method: string, path: string, body?: unknown, key: string | null = KEY) {
  return exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...(key && { Authorization: `Bearer ${key}` }) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

type Got = { rev: string | null; value: Record<string, unknown> | null; mine: boolean; peer: boolean };
const get = async (side: string, seen?: string | null, key = KEY) =>
  (await (await call('GET', `duel/${room}/${side}${seen ? `?seen=${seen}` : ''}`, undefined, key)).json()) as Got;

beforeEach(async () => {
  await env.DB.exec('DELETE FROM auth_failures');
  await env.DB.exec('DELETE FROM teachers');
  room = `room-${String(++n).padStart(17, '0')}`;
});

describe('the map duel: big screen and phone', () => {
  it('gives the phone the latest message of the screen, and the screen that of the phone', async () => {
    await call('POST', `duel/${room}/screen`, { n: 1, ka: 'იტალია' });
    await call('POST', `duel/${room}/screen`, { n: 2, ka: 'პერუ' });
    const first = await get('phone');
    expect(first).toMatchObject({ value: { n: 2, ka: 'პერუ' }, mine: false, peer: true });
    await call('POST', `duel/${room}/phone`, { n: 2, do: 'right' });
    expect(await get('screen')).toMatchObject({ value: { n: 2, do: 'right' }, mine: true, peer: true });
  });

  it('holds the call until something new comes', async () => {
    await call('POST', `duel/${room}/screen`, { n: 1 });
    const { rev } = await get('phone');
    const started = Date.now();
    const waiting = get('phone', rev);
    await new Promise((r) => setTimeout(r, 300));
    await call('POST', `duel/${room}/screen`, { n: 2 });
    expect((await waiting).value).toEqual({ n: 2 });
    expect(Date.now() - started).toBeGreaterThanOrEqual(290);
    expect(Date.now() - started).toBeLessThan(4000);
  });

  it('answers with the same message when nothing comes, and says that nobody is there', async () => {
    const stub = env.DUEL.get(env.DUEL.idFromName(`owner:${room}`));
    expect(await stub.wait('phone', null, 50)).toEqual({ rev: null, value: null, mine: false, peer: false });
  });

  it('is for teachers only, each in their own rooms', async () => {
    await call('POST', `duel/${room}/screen`, { n: 1, ka: 'იტალია' });
    const student = await call('GET', `duel/${room}/phone`, undefined, null);
    expect(student.status).toBe(401);
    expect(await student.text()).not.toContain('იტალია');
    const made = (await (await call('POST', 'teachers', { name: 'Nino', amount: 1, unit: 'months' })).json()) as { key: string };
    await call('POST', `duel/${room}/phone`, { do: 'hello' }, made.key);
    // Nino's phone found a room of its own, not the owner's.
    expect((await get('screen', null, made.key)).value).toEqual({ do: 'hello' });
    expect((await get('phone', null)).value).toEqual({ n: 1, ka: 'იტალია' });
  });

  it('refuses wrong rooms, sides and messages', async () => {
    expect((await call('GET', 'duel/short/phone')).status).toBe(404);
    expect((await call('GET', `duel/${room}/student`)).status).toBe(404);
    expect((await call('DELETE', `duel/${room}/phone`)).status).toBe(404);
    expect((await call('POST', `duel/${room}/phone`, [1])).status).toBe(400);
    expect((await call('POST', `duel/${room}/phone`, 'x')).status).toBe(400);
    expect((await call('POST', `duel/${room}/phone`, { a: 'x'.repeat(2000) })).status).toBe(413);
  });

  it('serves the app at /duel, out of search results', async () => {
    const page = await exports.default.fetch('https://geoclass.test/duel');
    expect(await page.text()).toBe('picture of /');
    expect(page.headers.get('X-Robots-Tag')).toBe('noindex');
  });
});

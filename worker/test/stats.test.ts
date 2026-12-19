import { env, exports } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';

const auth = { Authorization: 'Bearer test-teacher-key' };

function call(method: string, path: string, body?: unknown, headers: Record<string, string> = auth) {
  return exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

let n = 0;
const id = (prefix: string) => `${prefix}-0000-${++n}`;
const answer = { place: 'Paris', country: 'FR', reason: 'Louvre', transport: 'plane', company: 'friends' };

async function newTeacher(name: string) {
  const res = await call('POST', 'teachers', { name, amount: 30, unit: 'day' });
  const body = (await res.json()) as { teacher: { id: string }; key: string };
  return { id: body.teacher.id, auth: { Authorization: `Bearer ${body.key}` } };
}

/** A travel session with [students] students, each sending one answer. */
async function session(students: number, headers = auth, game = 'travel') {
  const res = await call('POST', 'sessions', { name: 'VII a', game }, headers);
  expect(res.status).toBe(201);
  const { session: s, token } = (await res.json()) as { session: { id: string }; token: string };
  for (let i = 0; i < students; i++) {
    const r = await call('POST', 'submit', { token, submissionId: id('sub'), participantId: id('par'), answer, lat: 48.85, lon: 2.35 }, {});
    expect(r.status).toBe(201);
  }
  return s.id;
}

type Row = { sessions: number; students: number; answers: number };
type Stats = {
  days: number | null;
  totals: Row;
  teachers: (Row & { id: string; name: string | null; owner: boolean; last: number; games: string[] })[];
  games: (Row & { game: string; teachers: number })[];
  weeks: { week: string; sessions: number }[];
};

async function stats(query = '') {
  const res = await call('GET', `stats${query}`);
  expect(res.status).toBe(200);
  return (await res.json()) as Stats;
}

beforeEach(async () => {
  await env.DB.exec('DELETE FROM sessions');
  await env.DB.exec('DELETE FROM teachers');
  await env.DB.exec('DELETE FROM usage_totals');
});

describe('usage statistics', () => {
  it('is for the owner only', async () => {
    const t = await newTeacher('Nino');
    expect((await call('GET', 'stats', undefined, t.auth)).status).toBe(403);
    expect((await call('GET', 'stats', undefined, {})).status).toBe(401);
  });

  it('counts sessions, students and answers by teacher and by game', async () => {
    const nino = await newTeacher('Nino');
    await session(3);
    await session(2, nino.auth);
    await session(1, nino.auth);
    const s = await stats('?days=30');
    expect(s.days).toBe(30);
    expect(s.totals).toEqual({ sessions: 3, students: 6, answers: 6 });
    const [first, second] = s.teachers;
    expect(first).toMatchObject({ id: nino.id, name: 'Nino', owner: false, sessions: 2, students: 3, answers: 3, games: ['travel'] });
    expect(second).toMatchObject({ owner: true, sessions: 1, students: 3, answers: 3 });
    const travel = s.games.find((g) => g.game === 'travel')!;
    expect(travel).toEqual({ game: 'travel', sessions: 3, students: 6, answers: 6, teachers: 2 });
    // Every game is listed, played or not.
    expect(s.games.find((g) => g.game === 'order')).toEqual({ game: 'order', sessions: 0, students: 0, answers: 0, teachers: 0 });
    expect(s.weeks.reduce((a, w) => a + w.sessions, 0)).toBe(3);
  });

  it('keeps to the period', async () => {
    const old = await session(1);
    await session(1);
    const now = Math.floor(Date.now() / 1000);
    await env.DB.prepare('UPDATE sessions SET created_at = ? WHERE id = ?').bind(now - 40 * 86400, old).run();
    // The weeks between show as empty, so the chart keeps its gaps.
    expect((await stats('?days=180')).weeks.length).toBeGreaterThanOrEqual(6);
    expect((await stats('?days=180')).weeks.some((w) => w.sessions === 0)).toBe(true);
    expect((await stats('?days=30')).totals.sessions).toBe(1);
    expect((await stats('?days=180')).totals.sessions).toBe(2);
    const all = await stats();
    expect(all.days).toBeNull();
    expect(all.totals.sessions).toBe(2);
    expect((await call('GET', 'stats?days=abc')).status).toBe(400);
  });

  it('a deleted session stays in the numbers: nightly, one by one, or several at once', async () => {
    const { deleteOld, KEEP_SEC } = await import('../src/retention');
    const nino = await newTeacher('Nino');
    const a = await session(2);
    const b = await session(3, nino.auth);
    const c = await session(1, nino.auth);
    await session(4);
    const before = await stats();
    const now = Math.floor(Date.now() / 1000);
    await env.DB.prepare('UPDATE sessions SET created_at = ? WHERE id = ?').bind(now - KEEP_SEC - 60, a).run();
    expect(await deleteOld(env)).toBe(1);
    expect((await call('DELETE', `sessions/${b}`)).status).toBe(200);
    expect((await call('POST', 'sessions/delete', { ids: [c] })).status).toBe(200);
    expect((await env.DB.prepare('SELECT COUNT(*) AS n FROM sessions').first<{ n: number }>())!.n).toBe(1);
    const after = await stats();
    expect(after.totals).toEqual(before.totals);
    const strip = (x: Stats) => x.teachers.map((t) => ({ ...t, last: 0 }));
    expect(strip(after)).toEqual(strip(before));
    expect(after.games).toEqual(before.games);
    // The 6-month-old session is outside a 30-day period, the others in it.
    expect((await stats('?days=30')).totals.sessions).toBe(3);
  });

  it('a teacher whose record is gone shows without a name; no student data is kept', async () => {
    const nino = await newTeacher('Nino');
    const s = await session(2, nino.auth);
    expect((await call('DELETE', `sessions/${s}`)).status).toBe(200);
    await env.DB.prepare('DELETE FROM teachers WHERE id = ?').bind(nino.id).run();
    const st = await stats();
    expect(st.teachers).toHaveLength(1);
    expect(st.teachers[0]).toMatchObject({ id: nino.id, name: null, owner: false, sessions: 1, students: 2 });
    const cols = await env.DB.prepare("SELECT name FROM pragma_table_info('usage_totals')").all<{ name: string }>();
    expect(cols.results.map((c) => c.name).sort()).toEqual(['answers', 'day', 'game', 'sessions', 'students', 'teacher']);
  });

  it('deleting, restoring and deleting again counts a session once', async () => {
    const nino = await newTeacher('Nino');
    const s = await session(2, nino.auth);
    const before = await stats();
    const file = await (await call('GET', 'backup', undefined, nino.auth)).json();
    for (let i = 0; i < 3; i++) {
      expect((await call('DELETE', `sessions/${s}`, undefined, nino.auth)).status).toBe(200);
      expect((await stats()).totals).toEqual(before.totals);
      expect((await call('POST', 'restore', file, nino.auth)).status).toBe(200);
      // While it is back, it is not counted a second time either.
      expect((await stats()).totals).toEqual(before.totals);
    }
  });

  it('a backup with an impossible date is refused, and the period edge is the same before and after deletion', async () => {
    const s = await session(1);
    const file = (await (await call('GET', 'backup')).json()) as { sessions: { createdAt: number }[] };
    expect((await call('DELETE', `sessions/${s}`)).status).toBe(200);
    for (const bad of [-1e15, 1e15, 253402300799, 1.5]) {
      file.sessions[0].createdAt = bad;
      expect((await call('POST', 'restore', file)).status).toBe(400);
    }
    // Early on the first day of a 30-day period: counted the same while live and once deleted.
    await env.DB.exec('DELETE FROM usage_totals');
    const now = Math.floor(Date.now() / 1000);
    const day = Math.floor((now - 30 * 86400) / 86400) * 86400;
    const edge = await session(1);
    await env.DB.prepare('UPDATE sessions SET created_at = ? WHERE id = ?').bind(day + 1, edge).run();
    const live = (await stats('?days=30')).totals.sessions;
    expect((await call('DELETE', `sessions/${edge}`)).status).toBe(200);
    expect((await stats('?days=30')).totals.sessions).toBe(live);
  });

  it('finds a period\'s sessions by an index, not by reading them all', async () => {
    const plan = await env.DB.prepare(
      "EXPLAIN QUERY PLAN SELECT id FROM sessions s WHERE s.created_at >= ? AND s.id NOT IN (SELECT id FROM counted_sessions)",
    )
      .bind(0)
      .all<{ detail: string }>();
    expect(plan.results.map((r) => r.detail).join(' | ')).toMatch(/sessions_created/);
  });
});

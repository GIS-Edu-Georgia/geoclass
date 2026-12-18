import { env, exports } from 'cloudflare:workers';
import { FREE_LIMITS, readAnalytics, usage, type UsageEnv } from '../src/usage';
import { beforeEach, describe, expect, it } from 'vitest';

const owner = { Authorization: 'Bearer test-teacher-key' };
const call = (path: string, headers: Record<string, string> = owner, body?: unknown) =>
  exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method: body === undefined ? 'GET' : 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

type Usage = {
  analytics: string;
  limits: typeof FREE_LIMITS;
  classes: { sessions: number; students: number; answers: number };
  storage: { dbBytes: number; r2Bytes: number; r2Objects: number };
  days: unknown[];
  resetsAt: number;
  cached: boolean;
};

beforeEach(async () => {
  await env.DB.exec('DELETE FROM sessions');
  await env.DB.exec('DELETE FROM auth_failures');
  await env.DB.exec('DELETE FROM teachers');
  await caches.default.delete('https://usage.geoclass.internal/v1');
});

describe('GET /api/usage', () => {
  it('is for the owner only', async () => {
    expect((await call('usage', {})).status).toBe(401);
    const made = (await (await call('teachers', owner, { name: 'Nino', amount: 30, unit: 'day' })).json()) as { key: string };
    expect((await call('usage', { Authorization: `Bearer ${made.key}` })).status).toBe(403);
  });

  it("counts today's classes and storage without analytics", async () => {
    const created = (await (await call('sessions', owner, { name: 'VII a', game: 'travel' })).json()) as { token: string };
    const answer = { place: 'Paris', country: 'FR', reason: 'Louvre', transport: 'plane', company: 'friends' };
    for (const p of ['p-1', 'p-2']) {
      const res = await call('submit', {}, { token: created.token, submissionId: `sub-0000-${p}`, participantId: `par-0000-${p}`, answer, lat: 48.85, lon: 2.35 });
      expect(res.status).toBeLessThan(300);
    }
    await env.AREAS.put('areas/usage-test.bin', new Uint8Array(1234));

    const res = await call('usage?fresh=1');
    expect(res.status).toBe(200);
    expect(res.headers.get('Cache-Control')).toBe('no-store');
    const body = (await res.json()) as Usage;
    expect(body.analytics).toBe('not_set');
    expect(body.days).toEqual([]);
    expect(body.classes).toEqual({ sessions: 1, students: 2, answers: 2 });
    expect(body.storage.dbBytes).toBeGreaterThan(0);
    expect(body.storage.r2Bytes).toBeGreaterThanOrEqual(1234);
    expect(body.limits.workerRequests).toBe(100_000);
    expect(body.resetsAt % 86_400).toBe(0);
    await env.AREAS.delete('areas/usage-test.bin');
  });

  it('answers from its cache until asked for fresh numbers', async () => {
    expect(((await (await call('usage')).json()) as Usage).cached).toBe(false);
    expect(((await (await call('usage')).json()) as Usage).cached).toBe(true);
    expect(((await (await call('usage?fresh=1')).json()) as Usage).cached).toBe(false);
  });
});

describe('Cloudflare analytics', () => {
  const withToken = { ...env, CF_ACCOUNT_ID: 'acc', CF_ANALYTICS_TOKEN: 'tok' } as UsageEnv;
  const now = Date.parse('2026-12-18T10:00:00Z');

  /** Answers each dataset's query with the given rows, or an error for a dataset named in `failing`. */
  function fakeApi(rows: Record<string, unknown[]>, failing: string[] = []): { fetcher: typeof fetch; seen: { auth: string | null; body: string }[] } {
    const seen: { auth: string | null; body: string }[] = [];
    const fetcher = (async (_url: RequestInfo | URL, init?: RequestInit) => {
      const body = String(init?.body);
      seen.push({ auth: new Headers(init?.headers).get('Authorization'), body });
      const name = ['workersInvocationsAdaptive', 'd1AnalyticsAdaptiveGroups', 'durableObjectsInvocationsAdaptiveGroups'].find((n) => body.includes(n))!;
      if (failing.includes(name)) return Response.json({ data: null, errors: [{ message: `unknown field in ${name}` }] });
      return Response.json({ data: { viewer: { accounts: [{ rows: rows[name] ?? [] }] } }, errors: null });
    }) as typeof fetch;
    return { fetcher, seen };
  }

  it('adds rows up per day over the last 30 days', async () => {
    const api = fakeApi({
      workersInvocationsAdaptive: [
        { sum: { requests: 1200, errors: 3 }, dimensions: { date: '2026-12-18' } },
        { sum: { requests: 800, errors: 0 }, dimensions: { date: '2026-12-18' } },
        { sum: { requests: 50, errors: 1 }, dimensions: { date: '2026-12-01' } },
      ],
      d1AnalyticsAdaptiveGroups: [{ sum: { rowsRead: 3179, rowsWritten: 52 }, dimensions: { date: '2026-12-18' } }],
      durableObjectsInvocationsAdaptiveGroups: [{ sum: { requests: 40 }, dimensions: { date: '2026-12-17' } }],
    });
    const { days, problems } = await readAnalytics(withToken, now, api.fetcher);
    expect(problems).toEqual([]);
    expect(days).toHaveLength(30);
    expect(days[0].date).toBe('2026-11-19');
    expect(days.at(-1)).toEqual({ date: '2026-12-18', workerRequests: 2000, workerErrors: 3, d1RowsRead: 3179, d1RowsWritten: 52, doRequests: 0 });
    expect(days.find((d) => d.date === '2026-12-17')?.doRequests).toBe(40);
    expect(days.find((d) => d.date === '2026-12-01')?.workerRequests).toBe(50);
    // The token goes only in the header; the account is asked for 30 days.
    expect(api.seen.every((s) => s.auth === 'Bearer tok' && !s.body.includes('tok"'))).toBe(true);
    expect(JSON.parse(api.seen[1].body).variables).toEqual({ account: 'acc', from: '2026-11-19', to: '2026-12-18' });
  });

  it('keeps the datasets that answered when one fails', async () => {
    const api = fakeApi({ workersInvocationsAdaptive: [{ sum: { requests: 10, errors: 0 }, dimensions: { date: '2026-12-18' } }] }, [
      'd1AnalyticsAdaptiveGroups',
    ]);
    const { days, problems } = await readAnalytics(withToken, now, api.fetcher);
    expect(problems).toEqual([{ dataset: 'd1', message: 'unknown field in d1AnalyticsAdaptiveGroups' }]);
    expect(days.at(-1)).toEqual({ date: '2026-12-18', workerRequests: 10, workerErrors: 0, doRequests: 0 });
  });

  it('says partial or error in the page data', async () => {
    const partial = fakeApi({}, ['d1AnalyticsAdaptiveGroups']);
    expect(((await usage(withToken, true, partial.fetcher)) as Usage).analytics).toBe('partial');
    const broken = fakeApi({}, ['workersInvocationsAdaptive', 'd1AnalyticsAdaptiveGroups', 'durableObjectsInvocationsAdaptiveGroups']);
    expect(((await usage(withToken, true, broken.fetcher)) as Usage).analytics).toBe('error');
    expect(((await usage(withToken, true, fakeApi({}).fetcher)) as Usage).analytics).toBe('ok');
  });
});

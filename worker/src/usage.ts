// The owner's resource page (GET /api/usage): how close the account is to Cloudflare's free daily limits.
//
// What GeoClass can see itself (classes today, database size, R2 size) needs nothing more. Request and row counts
// only exist in Cloudflare's analytics, read with an "Account Analytics: Read" token kept as two Worker secrets:
// CF_ACCOUNT_ID and CF_ANALYTICS_TOKEN. Without them the page shows the rest and says the counts are missing.
// The free limits count for the whole account, so the analytics are read for the whole account, not one Worker.

export type UsageEnv = Env & { CF_ACCOUNT_ID?: string; CF_ANALYTICS_TOKEN?: string };

/** Cloudflare's free plan, as of December 2026. Counters reset at 00:00 UTC. */
export const FREE_LIMITS = {
  workerRequests: 100_000,
  d1RowsRead: 5_000_000,
  d1RowsWritten: 100_000,
  doRequests: 100_000,
  dbBytes: 500_000_000,
  r2Bytes: 10_000_000_000,
} as const;

const DAYS = 30;
const CACHE_SEC = 300;
// Anything on this made-up host stays in this Worker's own cache.
const CACHE_KEY = 'https://usage.geoclass.internal/v1';
const GRAPHQL = 'https://api.cloudflare.com/client/v4/graphql';

type Day = { date: string; workerRequests?: number; workerErrors?: number; d1RowsRead?: number; d1RowsWritten?: number; doRequests?: number };
type Metric = Exclude<keyof Day, 'date'>;

/** One analytics dataset: its query and how its rows turn into per-day numbers. */
type Dataset = { name: string; query: string; usesTime: boolean; fields: Partial<Record<Metric, string>> };

const DATASETS: Dataset[] = [
  {
    name: 'workers',
    usesTime: true,
    query: `query ($account: string!, $from: Time!, $to: Time!) { viewer { accounts(filter: {accountTag: $account}) {
      rows: workersInvocationsAdaptive(limit: 10000, filter: {datetime_geq: $from, datetime_leq: $to}) {
        sum { requests errors } dimensions { date } } } } }`,
    fields: { workerRequests: 'requests', workerErrors: 'errors' },
  },
  {
    name: 'd1',
    usesTime: false,
    query: `query ($account: string!, $from: Date!, $to: Date!) { viewer { accounts(filter: {accountTag: $account}) {
      rows: d1AnalyticsAdaptiveGroups(limit: 10000, filter: {date_geq: $from, date_leq: $to}) {
        sum { rowsRead rowsWritten } dimensions { date } } } } }`,
    fields: { d1RowsRead: 'rowsRead', d1RowsWritten: 'rowsWritten' },
  },
  {
    name: 'durable_objects',
    usesTime: false,
    query: `query ($account: string!, $from: Date!, $to: Date!) { viewer { accounts(filter: {accountTag: $account}) {
      rows: durableObjectsInvocationsAdaptiveGroups(limit: 10000, filter: {date_geq: $from, date_leq: $to}) {
        sum { requests } dimensions { date } } } } }`,
    fields: { doRequests: 'requests' },
  },
];

type Row = { sum?: Record<string, number>; dimensions?: { date?: string } };
type Problem = { dataset: string; message: string };

const dateOf = (ms: number) => new Date(ms).toISOString().slice(0, 10);

/** Reads one dataset. A failure (a renamed field, a token without the right permission) only loses that dataset. */
async function readDataset(env: UsageEnv, set: Dataset, fromMs: number, toMs: number, fetcher: typeof fetch): Promise<Row[]> {
  const variables = set.usesTime
    ? { account: env.CF_ACCOUNT_ID, from: new Date(fromMs).toISOString(), to: new Date(toMs).toISOString() }
    : { account: env.CF_ACCOUNT_ID, from: dateOf(fromMs), to: dateOf(toMs) };
  const res = await fetcher(GRAPHQL, {
    method: 'POST',
    headers: { Authorization: `Bearer ${env.CF_ANALYTICS_TOKEN}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ query: set.query, variables }),
  });
  const body = (await res.json().catch(() => null)) as {
    data?: { viewer?: { accounts?: { rows?: Row[] }[] } };
    errors?: { message?: string }[] | null;
  } | null;
  if (!res.ok || !body || (body.errors && body.errors.length > 0)) {
    throw new Error(body?.errors?.[0]?.message ?? `HTTP ${res.status}`);
  }
  return body.data?.viewer?.accounts?.[0]?.rows ?? [];
}

/** The last DAYS days of account analytics, oldest first, and what went wrong reading them. */
export async function readAnalytics(env: UsageEnv, nowMs: number, fetcher: typeof fetch = fetch): Promise<{ days: Day[]; problems: Problem[] }> {
  const todayStart = Date.parse(`${dateOf(nowMs)}T00:00:00Z`);
  const fromMs = todayStart - (DAYS - 1) * 86_400_000;
  const days = new Map<string, Day>();
  for (let i = 0; i < DAYS; i++) {
    const date = dateOf(fromMs + i * 86_400_000);
    days.set(date, { date });
  }
  const problems: Problem[] = [];
  const results = await Promise.allSettled(DATASETS.map((set) => readDataset(env, set, fromMs, nowMs, fetcher)));
  results.forEach((result, i) => {
    const set = DATASETS[i];
    if (result.status === 'rejected') {
      const message = result.reason instanceof Error ? result.reason.message : String(result.reason);
      problems.push({ dataset: set.name, message: message.slice(0, 200) });
      return;
    }
    // A dataset that answered counts as zero on days it has no rows for.
    for (const day of days.values()) for (const metric of Object.keys(set.fields) as Metric[]) day[metric] = 0;
    for (const row of result.value) {
      const day = row.dimensions?.date ? days.get(row.dimensions.date) : undefined;
      if (!day) continue;
      for (const [metric, field] of Object.entries(set.fields) as [Metric, string][]) {
        day[metric] = (day[metric] ?? 0) + (row.sum?.[field] ?? 0);
      }
    }
  });
  return { days: [...days.values()], problems };
}

async function r2Size(bucket: R2Bucket): Promise<{ bytes: number; objects: number }> {
  let bytes = 0;
  let objects = 0;
  let cursor: string | undefined;
  for (let page = 0; page < 50; page++) {
    const list = await bucket.list({ cursor, limit: 1000 });
    for (const o of list.objects) {
      bytes += o.size;
      objects++;
    }
    if (!list.truncated) break;
    cursor = list.cursor;
  }
  return { bytes, objects };
}

async function build(env: UsageEnv, nowMs: number, fetcher: typeof fetch) {
  const todayStart = Date.parse(`${dateOf(nowMs)}T00:00:00Z`);
  const classes = await env.DB.prepare(
    `SELECT COUNT(DISTINCT session_id) AS sessions, COUNT(DISTINCT session_id || ':' || participant_id) AS students,
            COUNT(*) AS answers
     FROM responses WHERE created_at >= ?`,
  )
    .bind(Math.floor(todayStart / 1000))
    .run<{ sessions: number; students: number; answers: number }>();
  const r2 = await r2Size(env.AREAS);

  const configured = Boolean(env.CF_ACCOUNT_ID && env.CF_ANALYTICS_TOKEN);
  const { days, problems } = configured ? await readAnalytics(env, nowMs, fetcher) : { days: [] as Day[], problems: [] as Problem[] };
  const analytics = !configured ? 'not_set' : problems.length === DATASETS.length ? 'error' : problems.length > 0 ? 'partial' : 'ok';

  return {
    generatedAt: Math.floor(nowMs / 1000),
    resetsAt: Math.floor(todayStart / 1000) + 86_400,
    limits: FREE_LIMITS,
    analytics,
    problems,
    today: days.find((d) => d.date === dateOf(nowMs)) ?? { date: dateOf(nowMs) },
    days,
    classes: classes.results[0] ?? { sessions: 0, students: 0, answers: 0 },
    storage: { dbBytes: classes.meta.size_after ?? null, r2Bytes: r2.bytes, r2Objects: r2.objects },
  };
}

/**
 * Builds the page's numbers at most every CACHE_SEC, so watching the page doesn't use up what it measures.
 * `fresh` skips the cache (the page's refresh button).
 */
export async function usage(env: UsageEnv, fresh: boolean, fetcher: typeof fetch = fetch): Promise<unknown> {
  const cache = typeof caches === 'undefined' ? null : caches.default;
  if (cache && !fresh) {
    const hit = await cache.match(CACHE_KEY);
    if (hit) return { ...((await hit.json()) as object), cached: true };
  }
  const data = await build(env, Date.now(), fetcher);
  if (cache) {
    await cache.put(
      CACHE_KEY,
      new Response(JSON.stringify(data), { headers: { 'Content-Type': 'application/json', 'Cache-Control': `max-age=${CACHE_SEC}` } }),
    );
  }
  return { ...data, cached: false };
}

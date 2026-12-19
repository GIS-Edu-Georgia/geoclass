// The owner's usage statistics (GET /api/stats, docs/superpowers/specs/2026-12-19-usage-stats-design.md): which
// teachers use GeoClass, which games, how much. Sessions still in the database are counted live; a deleted session's
// counts were added to usage_totals just before it went (keepTotals), so the two never overlap.

import { HttpError } from './validate';

/** One session's students (anyone who joined, answered or tried) and answers, for the session aliased s. */
const PER_SESSION = `
  (SELECT COUNT(*) FROM (
    SELECT participant_id AS p FROM responses WHERE session_id = s.id
    UNION SELECT pid FROM attempts WHERE session_id = s.id
    UNION SELECT pid FROM participants WHERE session_id = s.id)) AS students,
  (SELECT COUNT(*) FROM responses WHERE session_id = s.id)
    + (SELECT COUNT(*) FROM attempts WHERE session_id = s.id AND kind = 'answer') AS answers`;

/** The day a session counts on; a date SQLite can't read (only from an odd backup) counts on the first day. */
const DAY = "coalesce(date(s.created_at, 'unixepoch'), '1970-01-01')";

/** Sessions not yet added to usage_totals (one restored after it was deleted has been). */
const NOT_COUNTED = 's.id NOT IN (SELECT id FROM counted_sessions)';

/**
 * Adds the counts of the sessions matching [where] (SQL over the sessions table aliased s) to usage_totals, once per
 * session. Run these in the same batch as, and just before, the statement that deletes them.
 */
export function keepTotals(db: D1Database, where: string, ...binds: unknown[]): D1PreparedStatement[] {
  const add = db
    .prepare(
      `INSERT INTO usage_totals (day, teacher, game, sessions, students, answers)
       SELECT day, teacher, game, COUNT(*), SUM(students), SUM(answers) FROM (
         SELECT ${DAY} AS day, coalesce(s.teacher_id, '') AS teacher, s.game, ${PER_SESSION}
         FROM sessions s WHERE (${where}) AND ${NOT_COUNTED})
       WHERE true GROUP BY day, teacher, game
       ON CONFLICT (day, teacher, game) DO UPDATE SET
         sessions = sessions + excluded.sessions,
         students = students + excluded.students,
         answers = answers + excluded.answers`,
    )
    .bind(...binds);
  const mark = db.prepare(`INSERT OR IGNORE INTO counted_sessions (id) SELECT s.id FROM sessions s WHERE ${where}`).bind(...binds);
  return [add, mark];
}

type Counts = { sessions: number; students: number; answers: number };
type Line = Counts & { day: string; teacher: string; game: string; last: number };

const zero = (): Counts => ({ sessions: 0, students: 0, answers: 0 });
function add(to: Counts, c: Counts) {
  to.sessions += c.sessions;
  to.students += c.students;
  to.answers += c.answers;
}

/** The Monday of the week of a YYYY-MM-DD day, as YYYY-MM-DD. */
function weekOf(day: string): string {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - ((d.getUTCDay() + 6) % 7));
  return d.toISOString().slice(0, 10);
}

/** Sessions per week from the first week with any to the last, the empty weeks between as 0. */
function everyWeek(byWeek: Map<string, number>): { week: string; sessions: number }[] {
  const known = [...byWeek.keys()].sort();
  if (known.length === 0) return [];
  const out = [];
  const end = new Date(`${known[known.length - 1]}T00:00:00Z`);
  for (const d = new Date(`${known[0]}T00:00:00Z`); d <= end; d.setUTCDate(d.getUTCDate() + 7)) {
    const week = d.toISOString().slice(0, 10);
    out.push({ week, sessions: byWeek.get(week) ?? 0 });
  }
  return out;
}

/** [days]: from the query, a whole number of days back, or every day there is ('all' or absent). */
export function statsDays(raw: string | null): number | null {
  if (raw === null || raw === 'all') return null;
  if (!/^\d{1,4}$/.test(raw) || Number(raw) < 1) throw new HttpError(400, 'bad_days');
  return Number(raw);
}

export async function stats(env: Env, days: number | null, games: string[], now = Math.floor(Date.now() / 1000)) {
  const since = days === null ? 0 : now - days * 86400;
  const sinceDay = new Date(since * 1000).toISOString().slice(0, 10);
  // Both parts start at the same midnight (UTC): the live sessions by the time they were made, which an index
  // finds, the totals by their day.
  const [live, kept, teachers] = await env.DB.batch<Record<string, unknown>>([
    env.DB.prepare(
      `SELECT day, teacher, game, COUNT(*) AS sessions, SUM(students) AS students, SUM(answers) AS answers, MAX(created_at) AS last
       FROM (SELECT ${DAY} AS day, coalesce(s.teacher_id, '') AS teacher, s.game, s.created_at, ${PER_SESSION}
             FROM sessions s WHERE s.created_at >= ? AND ${NOT_COUNTED})
       GROUP BY day, teacher, game`,
    ).bind(days === null ? Number.MIN_SAFE_INTEGER : Date.parse(`${sinceDay}T00:00:00Z`) / 1000),
    env.DB.prepare(
      `SELECT day, teacher, game, sessions, students, answers, unixepoch(day) AS last FROM usage_totals WHERE day >= ?`,
    ).bind(days === null ? '' : sinceDay),
    env.DB.prepare('SELECT id, name FROM teachers'),
  ]);
  const lines = [...live.results, ...kept.results] as unknown as Line[];
  const names = new Map((teachers.results as { id: string; name: string }[]).map((t) => [t.id, t.name]));

  const totals = zero();
  const byTeacher = new Map<string, Counts & { last: number; games: Map<string, number> }>();
  const byGame = new Map<string, Counts & { teachers: Set<string> }>(games.map((g) => [g, { ...zero(), teachers: new Set<string>() }]));
  const byWeek = new Map<string, number>();
  for (const l of lines) {
    add(totals, l);
    const t = byTeacher.get(l.teacher) ?? { ...zero(), last: 0, games: new Map<string, number>() };
    add(t, l);
    t.last = Math.max(t.last, l.last);
    t.games.set(l.game, (t.games.get(l.game) ?? 0) + l.sessions);
    byTeacher.set(l.teacher, t);
    const g = byGame.get(l.game) ?? { ...zero(), teachers: new Set<string>() };
    add(g, l);
    g.teachers.add(l.teacher);
    byGame.set(l.game, g);
    const w = weekOf(l.day);
    byWeek.set(w, (byWeek.get(w) ?? 0) + l.sessions);
  }
  const bySessions = (a: Counts, b: Counts) => b.sessions - a.sessions || b.students - a.students;
  return {
    days,
    totals,
    teachers: [...byTeacher.entries()]
      .map(([id, t]) => ({
        id,
        owner: id === '',
        name: id === '' ? null : (names.get(id) ?? null),
        sessions: t.sessions,
        students: t.students,
        answers: t.answers,
        last: t.last,
        games: [...t.games.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).slice(0, 3).map(([g]) => g),
      }))
      .sort(bySessions),
    games: [...byGame.entries()]
      .map(([game, g]) => ({ game, sessions: g.sessions, students: g.students, answers: g.answers, teachers: g.teachers.size }))
      .sort((a, b) => bySessions(a, b) || a.game.localeCompare(b.game)),
    weeks: everyWeek(byWeek),
  };
}

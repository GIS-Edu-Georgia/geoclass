import book from '../../../assets/rivers/systems.json';
import data from '../../../assets/rivers/tasks.json';
import { HttpError } from '../validate';
import { isInt, record } from './contest';
import type { GameModule } from './types';

/**
 * The third mode of the river system: "Put the system together". The student gets some rivers of one system out of
 * order, says which of them is the main river, joins each of the others to the river it flows into, and marks the
 * boundary of the basin as a polygon. Only links that two sources confirm are asked, and only basins whose area is
 * confirmed as well (tool/rivers/build_systems.py). Which river is the main one is not in the settings, but it is not
 * secret from someone who reads the app's files.
 */

const MAX_TASKS = 5, MAX_CORNERS = 60;
/** How many tributaries make a task, and how much of the two areas together must be common: nothing, all the points. */
const LEVELS: Record<string, { rivers: number; area: [number, number] }> = {
  easy: { rivers: 3, area: [0.3, 0.7] },
  normal: { rivers: 5, area: [0.4, 0.8] },
  hard: { rivers: 8, area: [0.5, 0.88] },
};
/** Points for the main river, the links and the boundary; the second where no boundary is asked. */
const WHOLE = [20, 50, 30], NO_AREA = [30, 70, 0];

type River = { id: string; to: number | null; km: number };
type Basin = { west: number; north: number; rows: number[][] };
type System = { id: string; rivers: string[]; basin?: Basin };
/** [area]: whether the boundary is asked. The rivers are in no order. */
type Task = { rivers: string[]; area: boolean };
type BuildSettings = { mode: 'build'; system: string | null; level: string; area: boolean; names: boolean; show: boolean; tasks: Task[] };
type Place = [lat: number, lon: number];
type Answer = { lat: number; lon: number; main: string; links: Record<string, string>; area: Place[] | null };

const rivers = data.rivers as unknown as River[];
const byId = new Map(rivers.map((r) => [r.id, r]));
const systems = book.systems as unknown as System[];
const into = (id: string): string | null => {
  const { to } = byId.get(id)!;
  return to === null ? null : rivers[to].id;
};

function bad(code = 'bad_rivers'): never {
  throw new HttpError(400, code);
}

const chance = (n: number) => crypto.getRandomValues(new Uint32Array(1))[0] % n;

function shuffled<T>(list: T[]): T[] {
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) {
    const j = chance(i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

function within(id: string, system: string): boolean {
  for (let at: string | null = id; at; at = into(at)) if (at === system) return true;
  return false;
}

/** Some tributaries out of the longest, so that two sessions differ; each only after the river it flows into. */
function choose(s: System, n: number): string[] {
  const inside = new Set([s.id]), pool: string[] = [], out = new Set([s.id]);
  for (const id of s.rivers) {
    // Longest first, and a river longer than the one it flows into waits for it.
    const way = [id];
    while (!inside.has(into(way[0])!)) way.unshift(into(way[0])!);
    for (const r of way) if (!inside.has(r) && pool.length < 2 * n) inside.add(r), pool.push(r);
  }
  while (out.size <= n && out.size <= pool.length) {
    const open = pool.filter((id) => !out.has(id) && out.has(into(id)!));
    // Half of the time a tributary of a tributary: a system is more than one river with all the others.
    const deep = open.filter((id) => into(id) !== s.id);
    const from = deep.length > 0 && chance(2) === 0 ? deep : open;
    out.add(from[chance(from.length)]);
  }
  return shuffled([...out]);
}

/** One task to a system; fewer than asked where there are no more systems. */
function draw(system: string | null, level: string, area: boolean, count: number): Task[] {
  const fit = systems.filter((s) => system === null || within(s.id, system));
  return shuffled(fit).slice(0, count).map((s) => ({ rivers: choose(s, LEVELS[level].rivers), area: area && s.basin !== undefined }));
}

/** The river that gathers all the others of a task; null if there is none. */
function mainOf(ids: string[]): string | null {
  const here = new Set(ids), tops = ids.filter((id) => !here.has(into(id) ?? ''));
  return tops.length === 1 ? tops[0] : null;
}

/** The common part of the student's polygon and the basin, over both together: 0 to 1. */
export function overlap(basin: Basin, area: Place[]): number {
  const { step } = book;
  let both = 0, either = 0;
  // Rows of the basin's grid, and as many more above and under it as the polygon needs.
  const first = Math.min(0, Math.floor((basin.north - Math.max(...area.map((p) => p[0]))) / step));
  const last = Math.max(basin.rows.length, Math.ceil((basin.north - Math.min(...area.map((p) => p[0]))) / step));
  for (let r = first; r < last; r++) {
    const lat = basin.north - (r + 0.5) * step;
    const cuts: number[] = [];
    area.forEach(([a, x], i) => {
      const [b, y] = area[(i + 1) % area.length];
      if (a > lat !== b > lat) cuts.push((x + ((lat - a) / (b - a)) * (y - x) - basin.west) / step);
    });
    cuts.sort((a, b) => a - b);
    const row = basin.rows[r] ?? [];
    let mine = 0, right = 0, common = 0;
    for (let i = 0; i < cuts.length; i += 2) mine += cuts[i + 1] - cuts[i];
    for (let j = 0; j < row.length; j += 2) {
      right += row[j + 1];
      for (let i = 0; i < cuts.length; i += 2) common += Math.max(0, Math.min(cuts[i + 1], row[j] + row[j + 1]) - Math.max(cuts[i], row[j]));
    }
    both += common;
    either += mine + right - common;
  }
  return either === 0 ? 0 : both / either;
}

function rules(r: Record<string, unknown>): Omit<BuildSettings, 'tasks'> {
  if (r.mode !== 'build' || (r.system !== null && !data.systems.some((s) => s.id === r.system))) bad();
  if (!Object.hasOwn(LEVELS, r.level as string)) bad();
  if (typeof r.area !== 'boolean' || typeof r.names !== 'boolean' || typeof r.show !== 'boolean') bad();
  return {
    mode: 'build', system: r.system as string | null, level: r.level as string,
    area: r.area as boolean, names: r.names as boolean, show: r.show as boolean,
  };
}

const placeOk = (lat: unknown, lon: unknown) =>
  typeof lat === 'number' && typeof lon === 'number' && Math.abs(lat) <= 90 && Math.abs(lon) <= 180;

function judge(s: BuildSettings, round: unknown, a: Answer) {
  if (!isInt(round, 0, s.tasks.length - 1)) bad('bad_round');
  const task = s.tasks[round as number], main = mainOf(task.rivers)!;
  const links = Object.fromEntries(task.rivers.filter((id) => id !== main).map((id) => [id, into(id)!]));
  const ids = Object.keys(links), good = ids.filter((id) => a.links[id] === links[id]).length;
  const common = task.area ? (a.area ? overlap(systems.find((x) => x.id === main)!.basin!, a.area) : 0) : null;
  const [none, all] = LEVELS[s.level].area, [forMain, forLinks, forArea] = task.area ? WHOLE : NO_AREA;
  const score = (a.main === main ? forMain : 0) + (forLinks * good) / ids.length
    + (common === null ? 0 : forArea * Math.min(1, Math.max(0, (common - none) / (all - none))));
  return { score: Math.round(score), main, links, common };
}

export const buildGame: GameModule<BuildSettings> = {
  id: 'rivers',
  timed: false,
  answers: 'first',
  settings(body) {
    const r = record(body.rivers), s = rules(r);
    if (!isInt(r.count, 1, MAX_TASKS)) bad();
    return { ...s, tasks: draw(s.system, s.level, s.area, r.count as number) };
  },
  // Only the rivers of a task are on its map; [least] is there for all the modes.
  studentView: (s) => ({ ...s, least: 0 }),
  validateAnswer(raw) {
    const { lat, lon, main, links, area } = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
    if (!placeOk(lat, lon) || !byId.has(main as string)) bad('bad_answer');
    if (typeof links !== 'object' || links === null || Array.isArray(links)) bad('bad_answer');
    const pairs = Object.entries(links as object);
    if (pairs.length > 12 || !pairs.every(([a, b]) => byId.has(a) && byId.has(b) && a !== b)) bad('bad_answer');
    if (area !== null) {
      if (!Array.isArray(area) || area.length < 3 || area.length > MAX_CORNERS) bad('bad_answer');
      if (!(area as unknown[]).every((p) => Array.isArray(p) && p.length === 2 && placeOk(p[0], p[1]))) bad('bad_answer');
    }
    return { lat, lon, main, links, area };
  },
  score(s, answer, _place, round) {
    return { round: round as number, distance: null, score: judge(s, round, answer as Answer).score };
  },
  feedback(s, row) {
    if (!s.show) return { stored: true };
    const { main, links, common } = judge(s, row.round, JSON.parse(row.answer ?? '{}'));
    return { score: row.score, main, links, ...(common === null ? {} : { common: Math.round(100 * common) }) };
  },
  restoreSettings(raw) {
    const r = record(raw), s = rules(r);
    if (!Array.isArray(r.tasks) || r.tasks.length === 0 || r.tasks.length > MAX_TASKS) bad();
    const tasks = (r.tasks as unknown[]).map(record).map(({ rivers: list, area }): Task => {
      if (!Array.isArray(list) || list.length < 2 || list.length > 12 || new Set(list).size !== list.length) bad();
      const ids = list as string[];
      if (!ids.every((id) => byId.has(id)) || typeof area !== 'boolean') bad();
      const main = mainOf(ids) ?? bad();
      if (area && !systems.find((x) => x.id === main)?.basin) bad();
      return { rivers: ids, area: area as boolean };
    });
    return { ...s, tasks };
  },
};

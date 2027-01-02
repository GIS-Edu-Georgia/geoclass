import grid from '../../../assets/rivers/drops.json';
import data from '../../../assets/rivers/tasks.json';
import { HttpError } from '../validate';
import { isInt, record } from './contest';
import { metresToLines, type Line } from './range_shape';
import type { GameModule } from './types';

/**
 * The second mode of the river system: "Follow the drop". A drop of water falls on the relief, where the game or the
 * student puts it. The student says which sea its water ends in and by which rivers, in order; the server knows both
 * from the checked links (tool/rivers/build_drops.py). Only places whose whole way is sure are played.
 */

const MAX_DROPS = 10, MAX_WAY = 12;
const LEVELS = ['easy', 'normal', 'hard'];
const SEAS = ['black', 'caspian'] as const;
type Sea = (typeof SEAS)[number];
/** Points for the sea; the rest are for the rivers. */
const SEA_POINTS = 30;
/** Every third drop of the whole country falls this near to the divide between the seas. */
const BY_DIVIDE = 15000;

type River = { id: string; to: number | null; km: number };
type Task = { lat: number; lon: number } | Record<string, never>;
type DropSettings = { mode: 'drop'; system: string | null; by: 'game' | 'student'; level: string; names: boolean; show: boolean; tasks: Task[] };
export type Drop = { sea: Sea; way: string[] };

const rivers = data.rivers as unknown as River[];
const index = new Map(rivers.map((r, i) => [r.id, i]));
const divide = data.divide as unknown as Line[];
const seaOf = data.seas as Record<string, string>;

const codes = new Uint16Array(grid.width * grid.height);
for (let i = 0, at = 0; i < grid.runs.length; i += 2) {
  codes.fill(grid.runs[i], at, at + grid.runs[i + 1]);
  at += grid.runs[i + 1];
}

function bad(code = 'bad_rivers'): never {
  throw new HttpError(400, code);
}

const leastOf = (system: string | null) => data.systems.find((s) => s.id === system)?.least ?? data.least;

/** The rivers of this session's map that the water of a place goes by, in order, and its sea; null where that is not sure. */
export function wayFrom(system: string | null, lat: number, lon: number): Drop | null {
  const row = Math.floor((grid.north - lat) / grid.step), col = Math.floor((lon - grid.west) / grid.step);
  if (!(row >= 0 && col >= 0 && row < grid.height && col < grid.width)) return null;
  const code = codes[row * grid.width + col];
  if (code === 0) return null;
  const all: River[] = [];
  for (let at: number | null = index.get(grid.rivers[code - 1])!; at !== null; at = rivers[at].to) all.push(rivers[at]);
  const least = leastOf(system);
  // From the first river long enough to be on the map on, none is left out, however short.
  const from = all.findIndex((r) => r.km >= least), end = system === null ? all.length - 1 : all.findIndex((r) => r.id === system);
  if (from < 0 || end < from) return null;
  return { sea: seaOf[all[all.length - 1].id] as Sea, way: all.slice(from, end + 1).map((r) => r.id) };
}

const chance = (n: number) => crypto.getRandomValues(new Uint32Array(1))[0] % n;

/** Drops by chance: both seas in turn on the map of the whole country, some of them near the divide, each on its own river. */
function draw(system: string | null, count: number): Task[] {
  const out: Task[] = [], used = new Set<string>();
  for (let i = 0; i < count; i++) {
    let task: Task | null = null;
    for (let tries = 0; tries < 200000 && !task; tries++) {
      const cell = chance(codes.length);
      if (codes[cell] === 0) continue;
      const lat = Number((grid.north - (Math.floor(cell / grid.width) + 0.5) * grid.step).toFixed(4));
      const lon = Number((grid.west + ((cell % grid.width) + 0.5) * grid.step).toFixed(4));
      const d = wayFrom(system, lat, lon);
      if (!d || used.has(d.way[0])) continue;
      if (system === null && d.sea !== SEAS[i % 2]) continue;
      // A river straight to the sea makes a short task: now and then only.
      if (d.way.length < 2 && chance(4) > 0) continue;
      if (system === null && i % 3 === 0 && metresToLines(divide, lat, lon) > BY_DIVIDE) continue;
      used.add(d.way[0]);
      task = { lat, lon };
    }
    out.push(task ?? bad('rivers_too_few'));
  }
  for (let i = out.length - 1; i > 0; i--) {
    const j = chance(i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

function rules(r: Record<string, unknown>): Omit<DropSettings, 'tasks'> {
  if (r.mode !== 'drop' || (r.system !== null && !data.systems.some((s) => s.id === r.system))) bad();
  if ((r.by !== 'game' && r.by !== 'student') || !LEVELS.includes(r.level as string)) bad();
  if (typeof r.names !== 'boolean' || typeof r.show !== 'boolean') bad();
  return {
    mode: 'drop', system: r.system as string | null, by: r.by as 'game' | 'student', level: r.level as string,
    names: r.names as boolean, show: r.show as boolean,
  };
}

/** The part of the way that is right, 0 to 1: the rivers named in the right order, over the longer of the two lists. */
export function sameWay(right: string[], said: string[]): number {
  let row = new Array<number>(said.length + 1).fill(0);
  for (const r of right) {
    const next = [0];
    said.forEach((s, j) => next.push(r === s ? row[j] + 1 : Math.max(row[j + 1], next[j])));
    row = next;
  }
  return row[said.length] / Math.max(right.length, said.length);
}

type Answer = { lat: number; lon: number; sea: Sea; way: string[] };

/** Where the drop of a task is: the student's own place counts only when the student puts it. */
function dropOf(s: DropSettings, round: unknown, a: Answer): Drop {
  if (!isInt(round, 0, s.tasks.length - 1)) bad('bad_round');
  const at = s.by === 'game' ? (s.tasks[round as number] as { lat: number; lon: number }) : a;
  return wayFrom(s.system, at.lat, at.lon) ?? bad('rivers_bad_place');
}

export const dropGame: GameModule<DropSettings> = {
  id: 'rivers',
  timed: false,
  answers: 'first',
  settings(body) {
    const r = record(body.rivers), s = rules(r);
    if (!isInt(r.count, 1, MAX_DROPS)) bad();
    const count = r.count as number;
    return { ...s, tasks: s.by === 'game' ? draw(s.system, count) : Array.from({ length: count }, () => ({})) };
  },
  studentView: (s) => ({ ...s, least: leastOf(s.system) }),
  validateAnswer(raw) {
    const { lat, lon, sea, way } = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
    if (typeof lat !== 'number' || typeof lon !== 'number' || !(Math.abs(lat) <= 90) || !(Math.abs(lon) <= 180)) bad('bad_answer');
    if (!SEAS.includes(sea as Sea) || !Array.isArray(way) || way.length === 0 || way.length > MAX_WAY) bad('bad_answer');
    const ids = way as unknown[];
    if (new Set(ids).size !== ids.length || !ids.every((id) => index.has(id as string))) bad('bad_answer');
    return { lat, lon, sea, way: ids };
  },
  score(s, answer, _place, round) {
    const a = answer as Answer, right = dropOf(s, round, a);
    const points = (a.sea === right.sea ? SEA_POINTS : 0) + (100 - SEA_POINTS) * sameWay(right.way, a.way);
    return { round: round as number, distance: null, score: Math.round(points) };
  },
  feedback(s, row) {
    if (!s.show) return { stored: true };
    return { score: row.score, ...dropOf(s, row.round, JSON.parse(row.answer ?? '{}')) };
  },
  restoreSettings(raw) {
    const r = record(raw), s = rules(r);
    if (!Array.isArray(r.tasks) || r.tasks.length === 0 || r.tasks.length > MAX_DROPS) bad();
    const tasks = (r.tasks as unknown[]).map(record).map(({ lat, lon }): Task => {
      if (s.by === 'student') return {};
      if (typeof lat !== 'number' || typeof lon !== 'number' || !wayFrom(s.system, lat, lon)) bad();
      return { lat: lat as number, lon: lon as number };
    });
    return { ...s, tasks };
  },
};

import data from '../../../assets/rivers/tasks.json';
import { distanceM, HttpError } from '../validate';
import { buildGame } from './build';
import { isInt, record } from './contest';
import { dropGame } from './drop';
import { metresToLines, type Line } from './range_shape';
import type { GameModule } from './types';

/**
 * The river system (tool/rivers/build_tasks.py): "Find it on the map". The student is asked to touch a river's source,
 * its mouth, a tributary of it, the river it flows into, or the line that parts the waters of the two seas. Only what
 * two sources agree on is asked. The server draws the questions, so that no two sessions are the same, and scores
 * each touch by how far it is; the first answer to a question counts, and the right place comes back with it.
 * The student's map has all the rivers on it, so this is not secret from someone who reads the app's files.
 */

const KINDS = ['source', 'mouth', 'tributary', 'main', 'divide'] as const;
type Kind = (typeof KINDS)[number];
const MAX_TASKS = 15;

/** Metres: all the points up to the first number, none from the second. */
const LEVELS: Record<string, { place: [number, number]; line: [number, number] }> = {
  easy: { place: [8000, 40000], line: [5000, 20000] },
  normal: { place: [4000, 25000], line: [3000, 12000] },
  hard: { place: [2000, 12000], line: [1500, 6000] },
};
/** From this distance a touch says nothing about a river. */
const FAR = 15000;

type River = { id: string; ka: string; to: number | null; km: number; ask?: string[]; line: Line };
type Task = { kind: Kind; river?: string };
type RiverSettings = {
  mode: 'find'; system: string | null; kinds: Kind[]; level: string; names: boolean; show: boolean; tasks: Task[];
};

const rivers = data.rivers as unknown as River[];
const divide = data.divide as unknown as Line[];
const byId = new Map(rivers.map((r) => [r.id, r]));
const leastOf = (system: string | null) => data.systems.find((s) => s.id === system)?.least ?? data.least;

function bad(code = 'bad_rivers'): never {
  throw new HttpError(400, code);
}

function within(r: River, system: string): boolean {
  for (let at: River | null = r; at; at = at.to === null ? null : rivers[at.to]) if (at.id === system) return true;
  return false;
}

/** The tributaries of a river that are on the map of this session. One that only one source gives still counts for the student. */
const tributaries = (r: River, system: string | null) =>
  rivers.filter((t) => t.to !== null && rivers[t.to] === r && t.km >= leastOf(system));

/** Every question there is for these kinds. */
function possible(system: string | null, kinds: Kind[]): Map<Kind, Task[]> {
  const scope = rivers.filter((r) => r.km >= leastOf(system) && (system === null || within(r, system)));
  return new Map<Kind, Task[]>(
    kinds.map((kind): [Kind, Task[]] => {
      // The line between the seas is on no single system's map as a whole.
      if (kind === 'divide') return [kind, system === null ? [{ kind }] : []];
      // The river that gathers the system flows out of its map.
      const fit = scope.filter((r) => r.ask?.includes(kind) && !(kind === 'main' && r.id === system));
      return [kind, fit.filter((r) => kind !== 'tributary' || tributaries(r, system).length > 1).map((r) => ({ kind, river: r.id }))];
    }),
  );
}

const chance = (n: number) => crypto.getRandomValues(new Uint32Array(1))[0] % n;

/** The kinds in turn, each time a question by chance; a river comes back only when there are no others. */
function draw(system: string | null, kinds: Kind[], count: number): Task[] {
  const left = possible(system, kinds);
  const out: Task[] = [], used = new Set<string>();
  while (out.length < count) {
    const open = kinds.filter((k) => left.get(k)!.length > 0);
    if (open.length === 0) bad('rivers_too_few');
    for (const kind of open) {
      if (out.length === count) break;
      const list = left.get(kind)!;
      const fresh = list.filter((t) => t.river === undefined || !used.has(t.river));
      const from = fresh.length > 0 ? fresh : list;
      const task = from[chance(from.length)];
      list.splice(list.indexOf(task), 1);
      if (task.river) used.add(task.river);
      out.push(task);
    }
  }
  // Not always a source first.
  for (let i = out.length - 1; i > 0; i--) {
    const j = chance(i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

function rules(r: Record<string, unknown>): Omit<RiverSettings, 'tasks'> {
  if (r.mode !== 'find') bad();
  if (r.system !== null && !data.systems.some((s) => s.id === r.system)) bad();
  const { kinds } = r;
  if (!Array.isArray(kinds) || kinds.length === 0 || new Set(kinds).size !== kinds.length || !kinds.every((k) => KINDS.includes(k))) bad();
  if (!Object.hasOwn(LEVELS, r.level as string) || typeof r.names !== 'boolean' || typeof r.show !== 'boolean') bad();
  return {
    mode: 'find', system: r.system as string | null, kinds: KINDS.filter((k) => (kinds as string[]).includes(k)),
    level: r.level as string, names: r.names as boolean, show: r.show as boolean,
  };
}

const share = (metres: number, [near, far]: [number, number]) => Math.min(1, Math.max(0, (far - metres) / (far - near)));

/** The river whose line is nearest to a place. */
function nearest(lat: number, lon: number, least: number): { river: River; m: number } {
  let best = { river: rivers[0], m: Infinity };
  for (const river of rivers) {
    if (river.km < least) continue;
    const m = metresToLines([river.line], lat, lon);
    if (m < best.m) best = { river, m };
  }
  return best;
}

/** How far a touch is from what was asked, and the part of the points it earns. */
function judge(s: RiverSettings, task: Task, lat: number, lon: number): { m: number; part: number } {
  const limits = LEVELS[s.level];
  if (task.kind === 'divide') {
    const m = metresToLines(divide, lat, lon);
    return { m, part: share(m, limits.place) };
  }
  const river = byId.get(task.river!)!;
  if (task.kind === 'source' || task.kind === 'mouth') {
    const [x, y] = task.kind === 'source' ? river.line[0] : river.line[river.line.length - 1];
    const m = distanceM(lat, lon, y, x);
    return { m, part: share(m, limits.place) };
  }
  const right = task.kind === 'main' ? [rivers[river.to!]] : tributaries(river, s.system);
  const m = metresToLines(right.map((r) => r.line), lat, lon);
  // A touch on another river is an answer too, and not the right one.
  const other = nearest(lat, lon, leastOf(s.system));
  const missed = !right.includes(other.river) && other.m + limits.line[0] / 3 < m;
  return { m, part: missed ? 0 : share(m, limits.line) };
}

const placeOf = (raw: unknown): { lat: number; lon: number } => {
  const { lat, lon } = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
  if (typeof lat !== 'number' || typeof lon !== 'number' || !(Math.abs(lat) <= 90) || !(Math.abs(lon) <= 180)) bad('bad_answer');
  return { lat: lat as number, lon: lon as number };
};

const findGame: GameModule<RiverSettings> = {
  id: 'rivers',
  timed: false,
  answers: 'first',
  settings(body) {
    const r = record(body.rivers);
    const s = rules(r);
    if (!isInt(r.count, 1, MAX_TASKS)) bad();
    return { ...s, tasks: draw(s.system, s.kinds, r.count as number) };
  },
  // The shortest river on the map: what is not drawn cannot be touched.
  studentView: (s) => ({ ...s, least: leastOf(s.system) }),
  validateAnswer: (raw) => placeOf(raw),
  score(s, answer, _place, round) {
    if (!isInt(round, 0, s.tasks.length - 1)) throw new HttpError(400, 'bad_round');
    const { lat, lon } = answer as { lat: number; lon: number };
    const { m, part } = judge(s, s.tasks[round as number], lat, lon);
    return { round: round as number, distance: Math.round(m), score: Math.round(100 * part) };
  },
  feedback(s, row) {
    if (!s.show) return { stored: true };
    const task = s.tasks[row.round], { lat, lon } = placeOf(JSON.parse(row.answer ?? '{}'));
    const river = task.river ? byId.get(task.river)! : null;
    const right = task.kind === 'main' ? [rivers[river!.to!].id] : task.kind === 'tributary' ? tributaries(river!, s.system).map((r) => r.id) : [];
    const touched = nearest(lat, lon, leastOf(s.system));
    return {
      score: row.score, m: row.distance_m,
      ...(right.length ? { right } : {}),
      ...(touched.m < FAR ? { touched: touched.river.id } : {}),
    };
  },
  restoreSettings(raw) {
    const r = record(raw), s = rules(r);
    if (!Array.isArray(r.tasks) || r.tasks.length === 0 || r.tasks.length > MAX_TASKS) bad();
    // As they were asked, even if a later list of questions would not ask them: but only what can be scored.
    const tasks = (r.tasks as unknown[]).map(record).map((t): Task => {
      const kind = t.kind as Kind;
      if (!KINDS.includes(kind)) bad();
      if (kind === 'divide') return { kind };
      const river = byId.get(t.river as string) ?? bad();
      if (kind === 'main' && river.to === null) bad();
      if (kind === 'tributary' && tributaries(river, s.system).length === 0) bad();
      return { kind, river: river.id };
    });
    return { ...s, tasks };
  },
};

/** Each mode is scored on its own; a session says which one it is. */
const modeOf = (s: Record<string, unknown>) =>
  (s.mode === 'drop' ? dropGame : s.mode === 'build' ? buildGame : findGame) as unknown as GameModule;

const MAX_MINUTES = 60, MAX_SECONDS = 24 * 3600;
/**
 * What all the modes have: a hint to each task and a time for the whole game, both absent when off. They are counted
 * by the phone, as in the mountains game, and take no points; the teacher sees who used what.
 */
type Extras = { hints?: true; minutes?: number };

function extras(r: Record<string, unknown>): Extras {
  const { hints = false, minutes = null } = r;
  if (typeof hints !== 'boolean' || (minutes !== null && !isInt(minutes, 1, MAX_MINUTES))) bad();
  return { ...(hints ? { hints: true } : {}), ...(minutes === null ? {} : { minutes: minutes as number }) };
}

/** Whether the hint was used and how long the answer took; kept only where the session asks for it. */
function used(raw: unknown, s: Extras): { hint?: true; seconds?: number } {
  const { hint = false, seconds = 0 } = raw as Record<string, unknown>;
  if (typeof hint !== 'boolean' || !isInt(seconds, 0, MAX_SECONDS)) bad('bad_answer');
  return { ...(s.hints && hint ? { hint: true } : {}), ...(s.minutes ? { seconds: seconds as number } : {}) };
}

export const riverGame: GameModule = {
  id: 'rivers',
  timed: false,
  answers: 'first',
  settings: (body, env) => ({ ...(modeOf(record(body.rivers)).settings(body, env) as Record<string, unknown>), ...extras(record(body.rivers)) }),
  studentView: (s, id) => modeOf(s).studentView(s, id),
  validateAnswer: (raw, s) => ({ ...modeOf(s).validateAnswer(raw, s), ...used(raw, s) }),
  score: (s, answer, place, round, env) => modeOf(s).score(s, answer, place, round, env),
  feedback: (s, row) => modeOf(s).feedback(s, row),
  restoreSettings: (raw) => ({ ...modeOf(record(raw)).restoreSettings(raw), ...extras(record(raw)) }),
};

import list from '../../../assets/spin/places.json';
import { HttpError } from '../validate';
import { isInt, record } from './contest';
import type { GameModule } from './types';

/**
 * How fast the Earth's rotation carries a place. Three kinds of task: give the speed of a place, find on the globe a
 * place with a given speed, and put four places in order from the fastest. The server draws the tasks and scores the
 * first answer to each. The speed follows from the latitude alone, so it is no secret from someone who can work it out:
 * that is the point of the game.
 */

const KINDS = ['speed', 'find', 'order'] as const;
type Kind = (typeof KINDS)[number];
const MAX_TASKS = 15, IN_ORDER = 4, FASTEST = 1700;

/** km/h: all the points up to the first number, none from the second; and how far apart places to be ordered are. */
const LEVELS: Record<string, { off: [number, number]; gap: number }> = {
  easy: { off: [60, 400], gap: 80 },
  normal: { off: [30, 250], gap: 50 },
  hard: { off: [10, 120], gap: 25 },
};

// WGS 84: the equator's radius in km, the flattening and the rotation in radians a second.
const A = 6378.137, F = 1 / 298.257223563, OMEGA = 7.292115e-5;

/** The speed of the ground around the Earth's axis, km/h. The same in lib/spin/spin.dart. */
export function kmhAt(lat: number): number {
  const f = (lat * Math.PI) / 180, e2 = F * (2 - F);
  return (OMEGA * 3600 * A * Math.cos(f)) / Math.sqrt(1 - e2 * Math.sin(f) ** 2);
}

type Place = { id: string; ge?: boolean; lat: number };
type Task = { kind: 'speed'; place: string } | { kind: 'find'; kmh: number } | { kind: 'order'; places: string[] };
type SpinSettings = { kinds: Kind[]; level: string; lat: boolean; show: boolean; tasks: Task[] };

const places = list as Place[];
const speeds = new Map(places.map((p) => [p.id, kmhAt(p.lat)]));

function bad(code = 'bad_spin'): never {
  throw new HttpError(400, code);
}

const chance = (n: number) => crypto.getRandomValues(new Uint32Array(1))[0] % n;

function shuffled<T>(from: readonly T[]): T[] {
  const out = [...from];
  for (let i = out.length - 1; i > 0; i--) {
    const j = chance(i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** The part of the pairs that stand the right way round, the fastest first. */
function inOrder(ids: string[]): number {
  let right = 0, all = 0;
  for (let i = 0; i < ids.length; i++) {
    for (let j = i + 1; j < ids.length; j++, all++) if (speeds.get(ids[i])! > speeds.get(ids[j])!) right++;
  }
  return right / all;
}

function four(gap: number): string[] {
  for (;;) {
    const out: string[] = [];
    for (const { id } of shuffled(places)) {
      if (out.every((o) => Math.abs(speeds.get(o)! - speeds.get(id)!) >= gap)) out.push(id);
      if (out.length === IN_ORDER) break;
    }
    if (out.length === IN_ORDER && inOrder(out) < 1) return out;
  }
}

function draw(kinds: Kind[], count: number, gap: number): Task[] {
  // One place of Georgia and the rest from all over the world: within Georgia the speeds are almost the same.
  const ask = [shuffled(places.filter((p) => p.ge))[0], ...shuffled(places.filter((p) => !p.ge))];
  // A whole degree of latitude, as a round speed: no two alike.
  const finds = new Set<number>();
  const tasks = Array.from({ length: count }, (_, i): Task => {
    const kind = kinds[i % kinds.length];
    if (kind === 'speed') return { kind, place: ask.shift()!.id };
    if (kind === 'order') return { kind, places: four(gap) };
    let kmh: number;
    do kmh = Math.round(kmhAt(chance(81)) / 10) * 10; while (finds.has(kmh));
    finds.add(kmh);
    return { kind, kmh };
  });
  return shuffled(tasks);
}

function rules(r: Record<string, unknown>): Omit<SpinSettings, 'tasks'> {
  const { kinds } = r;
  if (!Array.isArray(kinds) || kinds.length === 0 || new Set(kinds).size !== kinds.length || !kinds.every((k) => KINDS.includes(k))) bad();
  if (!Object.hasOwn(LEVELS, r.level as string) || typeof r.lat !== 'boolean' || typeof r.show !== 'boolean') bad();
  return { kinds: KINDS.filter((k) => (kinds as string[]).includes(k)), level: r.level as string, lat: r.lat as boolean, show: r.show as boolean };
}

const isOrder = (v: unknown): v is string[] =>
  Array.isArray(v) && v.length === IN_ORDER && new Set(v).size === IN_ORDER && v.every((id) => speeds.has(id));

export const spinGame: GameModule<SpinSettings> = {
  id: 'spin',
  timed: false,
  answers: 'first',
  settings(body) {
    const r = record(body.spin), s = rules(r);
    if (!isInt(r.count, 1, MAX_TASKS)) bad();
    return { ...s, tasks: draw(s.kinds, r.count as number, LEVELS[s.level].gap) };
  },
  studentView: (s) => s,
  validateAnswer(raw) {
    const a = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
    if (isInt(a.kmh, 0, FASTEST)) return { kmh: a.kmh };
    if (isOrder(a.order)) return { order: a.order };
    const { lat, lon } = a;
    if (typeof lat !== 'number' || typeof lon !== 'number' || !(Math.abs(lat) <= 90) || !(Math.abs(lon) <= 180)) bad('bad_answer');
    return { lat, lon };
  },
  score(s, answer, _place, round) {
    if (!isInt(round, 0, s.tasks.length - 1)) bad('bad_round');
    const at = round as number, task = s.tasks[at];
    if (task.kind === 'order') {
      const order = answer.order;
      if (!isOrder(order) || !order.every((id) => task.places.includes(id))) bad('bad_answer');
      return { round: at, distance: null, score: Math.round(100 * inOrder(order as string[])) };
    }
    const said = task.kind === 'speed' ? answer.kmh : typeof answer.lat === 'number' ? kmhAt(answer.lat) : undefined;
    if (typeof said !== 'number') bad('bad_answer');
    const off = Math.round(Math.abs((said as number) - (task.kind === 'speed' ? speeds.get(task.place)! : task.kmh)));
    const [near, far] = LEVELS[s.level].off;
    // The distance of this game is in km/h.
    return { round: at, distance: off, score: Math.round(100 * Math.min(1, Math.max(0, (far - off) / (far - near)))) };
  },
  feedback: (s, row) => (s.show ? { score: row.score, off: row.distance_m } : { stored: true }),
  restoreSettings(raw) {
    const r = record(raw), s = rules(r);
    if (!Array.isArray(r.tasks) || r.tasks.length === 0 || r.tasks.length > MAX_TASKS) bad();
    const tasks = (r.tasks as unknown[]).map(record).map((t): Task => {
      if (t.kind === 'speed' && speeds.has(t.place as string)) return { kind: 'speed', place: t.place as string };
      if (t.kind === 'find' && isInt(t.kmh, 0, FASTEST - 20)) return { kind: 'find', kmh: t.kmh };
      if (t.kind === 'order' && isOrder(t.places)) return { kind: 'order', places: t.places };
      return bad();
    });
    return { ...s, tasks };
  },
};

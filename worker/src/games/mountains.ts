import data from '../../../assets/features/ge_peaks.json';
import { distanceM, HttpError } from '../validate';
import { isInt, record } from './contest';
import { nameKey, romanised, sameButOneLetter } from './feature_names';
import type { GameModule } from './types';

/**
 * Mountains of Georgia (tool/features/build_peaks.py). Two games in one module:
 *   match   names in a mixed order are put to places on the map. The session keeps its own copy of the summits, so
 *           a later change of the data doesn't touch it.
 *   recall  the student shows summits on an empty map and writes their names from memory. Any summit of the
 *           region counts, not only the well-known ones.
 * Either way the whole answer is sent once, and the first one counts.
 */

const MAX_PEAKS = 20;
const MIN_MATCH = 3;
const MAX_NAME = 60;
const MAPS = ['plain', 'osm', 'topo'];

/** Metres from the summit: all the points up to the first number, none from the second. */
const LEVELS: Record<string, [number, number]> = { easy: [5000, 30000], normal: [2000, 15000], hard: [1000, 8000] };

type Peak = { id: string; name: { ka: string; en?: string }; also?: string[]; at: number[]; regions: string[]; level: number };
type Spot = { id: string; ka: string; en: string; at: [number, number] };
type Common = { map: string; show: boolean };
type Match = Common & { mode: 'match'; drag: boolean; spots: Spot[]; names: number[] };
type Recall = Common & { mode: 'recall'; region: string | null; count: number; level: string; typos: boolean };
type MountainSettings = Match | Recall;
type Item = { lat: number; lon: number; name: string; named: boolean; place: number; m?: number; peak?: Spot; why?: 'unknown' | 'repeat' };

const peaks = data.features as Peak[];
const byId = new Map(peaks.map((p) => [p.id, p]));
const regions = new Set(peaks.flatMap((p) => p.regions));
const spot = (p: Peak): Spot => ({ id: p.id, ka: p.name.ka, en: p.name.en ?? p.name.ka, at: [p.at[0], p.at[1]] });

function bad(code = 'bad_mountains'): never {
  throw new HttpError(400, code);
}

const inRegion = (region: string | null) => (region === null ? peaks : peaks.filter((p) => p.regions.includes(region)));

let keys: Map<string, Set<string>> | undefined;
/** Every way a summit's name may be written. Worked out once, at the first answer. */
function keysOf(p: Peak): Set<string> {
  keys ??= new Map(
    peaks.map((q) => {
      const own = [q.name.ka, q.name.en ?? '', ...(q.also ?? [])].map(nameKey).filter(Boolean);
      return [q.id, new Set([...own, ...own.map(romanised)])];
    }),
  );
  return keys.get(p.id)!;
}

export function placeShare(metres: number, level: string): number {
  const [near, far] = LEVELS[level];
  return Math.min(1, Math.max(0, (far - metres) / (far - near)));
}

function common(r: Record<string, unknown>): Common {
  if (!MAPS.includes(r.map as string) || typeof r.show !== 'boolean') bad();
  return { map: r.map as string, show: r.show as boolean };
}

function recallSettings(r: Record<string, unknown>): Recall {
  if (r.region !== null && !regions.has(r.region as string)) bad();
  if (!isInt(r.count, 1, MAX_PEAKS) || !Object.hasOwn(LEVELS, r.level as string) || typeof r.typos !== 'boolean') bad();
  const region = r.region as string | null;
  if (inRegion(region).length < (r.count as number)) bad();
  return { mode: 'recall', ...common(r), region, count: r.count as number, level: r.level as string, typos: r.typos as boolean };
}

function shuffled(n: number): number[] {
  const list = Array.from({ length: n }, (_, i) => i);
  for (let i = n - 1; i > 0; i--) {
    const j = crypto.getRandomValues(new Uint32Array(1))[0] % (i + 1);
    [list[i], list[j]] = [list[j], list[i]];
  }
  return list;
}

function matchSettings(r: Record<string, unknown>): Match {
  if (!Array.isArray(r.peaks) || r.peaks.length < MIN_MATCH || r.peaks.length > MAX_PEAKS || typeof r.drag !== 'boolean') bad();
  const chosen = (r.peaks as unknown[]).map((id) => byId.get(id as string) ?? bad());
  // Two of one name could not be told apart in the list; this also refuses the same one twice.
  if (new Set(chosen.map((p) => p.name.ka)).size !== chosen.length) bad();
  // From west to east, so that the order of the places says nothing of the teacher's list.
  const spots = chosen.map(spot).sort((a, b) => a.at[0] - b.at[0]);
  return { mode: 'match', ...common(r), drag: r.drag as boolean, spots, names: shuffled(spots.length) };
}

function restoredMatch(r: Record<string, unknown>): Match {
  if (!Array.isArray(r.spots) || r.spots.length < MIN_MATCH || r.spots.length > MAX_PEAKS || typeof r.drag !== 'boolean') bad();
  const text = (v: unknown) => (typeof v === 'string' && v.length > 0 && v.length <= 80 ? v : bad());
  const degrees = (v: unknown, most: number) => (typeof v === 'number' && Math.abs(v) <= most ? v : bad());
  const spots = (r.spots as unknown[]).map(record).map((p): Spot => {
    const at = Array.isArray(p.at) ? p.at : bad();
    return { id: text(p.id), ka: text(p.ka), en: text(p.en), at: [degrees(at[0], 180), degrees(at[1], 90)] };
  });
  const names = r.names as number[];
  if (!Array.isArray(names) || names.length !== spots.length || new Set(names).size !== names.length) bad();
  if (!names.every((n) => isInt(n, 0, spots.length - 1))) bad();
  return { mode: 'match', ...common(r), drag: r.drag as boolean, spots, names: [...names] };
}

/** Which summit a written name means: the unused one nearest to the point, 'repeat' if all are used. */
function find(s: Recall, given: string, lat: number, lon: number, used: Set<string>): Peak | 'repeat' | null {
  const scope = inRegion(s.region);
  let found = scope.filter((p) => keysOf(p).has(given));
  if (found.length === 0 && s.typos) {
    found = scope.filter((p) => [...keysOf(p)].some((k) => sameButOneLetter(k, given)));
    // Near to two different names: no telling which was meant.
    if (new Set(found.map((p) => p.name.ka)).size > 1) return null;
  }
  if (found.length === 0) return null;
  const free = found.filter((p) => !used.has(p.id));
  if (free.length === 0) return 'repeat';
  const away = (p: Peak) => distanceM(lat, lon, p.at[1], p.at[0]);
  return free.reduce((a, b) => (away(b) < away(a) ? b : a));
}

function recallAnswer(raw: Record<string, unknown>, s: Recall): { items: Item[] } {
  if (!Array.isArray(raw.items) || raw.items.length === 0 || raw.items.length > s.count) bad('bad_answer');
  const used = new Set<string>();
  const items = (raw.items as unknown[]).map((v): Item => {
    const { lat, lon, name } = (typeof v === 'object' && v !== null ? v : {}) as Record<string, unknown>;
    if (typeof lat !== 'number' || typeof lon !== 'number' || !(Math.abs(lat) <= 90) || !(Math.abs(lon) <= 180)) bad('bad_answer');
    if (typeof name !== 'string' || !name.trim() || name.length > MAX_NAME) bad('bad_answer');
    const said = { lat: lat as number, lon: lon as number, name: (name as string).trim() };
    const key = nameKey(said.name);
    const p = key ? find(s, key, said.lat, said.lon, used) : null;
    if (p === null) return { ...said, named: false, place: 0, why: 'unknown' };
    if (p === 'repeat') return { ...said, named: false, place: 0, why: 'repeat' };
    used.add(p.id);
    const m = Math.round(distanceM(said.lat, said.lon, p.at[1], p.at[0]));
    return { ...said, named: true, place: Math.round(placeShare(m, s.level) * 100) / 100, m, peak: spot(p) };
  });
  // A wrong name still leaves the points of the place, but only at a well-known summit: with all 900 of them any
  // click in the mountains would be near one. After the names, so that these keep their summits.
  for (const item of items) {
    if (item.why !== 'unknown') continue;
    const away = (p: Peak) => distanceM(item.lat, item.lon, p.at[1], p.at[0]);
    const free = inRegion(s.region).filter((p) => p.level === 1 && !used.has(p.id));
    if (free.length === 0) break;
    const p = free.reduce((a, b) => (away(b) < away(a) ? b : a));
    const m = Math.round(away(p)), place = Math.round(placeShare(m, s.level) * 100) / 100;
    if (place === 0) continue;
    used.add(p.id);
    Object.assign(item, { place, m, peak: spot(p) });
  }
  return { items };
}

function matchAnswer(raw: Record<string, unknown>, s: Match): { pairs: (number | null)[] } {
  const n = s.spots.length;
  if (!Array.isArray(raw.pairs) || raw.pairs.length !== n) bad('bad_answer');
  const pairs = raw.pairs as (number | null)[];
  const given = pairs.filter((v) => v !== null);
  if (given.length === 0 || !given.every((v) => isInt(v, 0, n - 1)) || new Set(given).size !== given.length) bad('bad_answer');
  return { pairs: [...pairs] };
}

export const mountains: GameModule<MountainSettings> = {
  id: 'mountains',
  timed: false,
  answers: 'first',
  settings(body) {
    if (typeof body.mountains !== 'object' || body.mountains === null) bad();
    const r = body.mountains as Record<string, unknown>;
    return r.mode === 'match' ? matchSettings(r) : r.mode === 'recall' ? recallSettings(r) : bad();
  },
  studentView(s) {
    if (s.mode === 'recall') return { ...s };
    const { spots, names, ...rest } = s;
    return { ...rest, spots: spots.map((p) => p.at), names: names.map((i) => ({ ka: spots[i].ka, en: spots[i].en })) };
  },
  validateAnswer(raw, s) {
    const a = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
    return s.mode === 'match' ? matchAnswer(a, s) : recallAnswer(a, s);
  },
  score(s, answer, _place, round) {
    if (round !== 0) throw new HttpError(400, 'bad_round');
    if (s.mode === 'match') {
      const right = (answer.pairs as (number | null)[]).filter((v, i) => v !== null && s.names[v] === i).length;
      return { round: 0, distance: null, score: Math.round((100 * right) / s.spots.length) };
    }
    const sum = (answer.items as Item[]).reduce((a, i) => a + (i.named ? 50 : 0) + 50 * i.place, 0);
    return { round: 0, distance: null, score: Math.round(sum / s.count) };
  },
  feedback(s, row) {
    if (!s.show) return { stored: true };
    if (s.mode === 'match') return { score: row.score, right: s.spots.map((_, i) => s.names.indexOf(i)) };
    const items = row.answer ? (JSON.parse(row.answer) as { items: Item[] }).items : [];
    const named = new Set(items.map((i) => i.peak?.id));
    const others = inRegion(s.region).filter((p) => p.level === 1 && !named.has(p.id)).map(spot);
    return { score: row.score, items, others };
  },
  restoreSettings(raw) {
    if (typeof raw !== 'object' || raw === null) bad();
    const r = raw as Record<string, unknown>;
    return r.mode === 'match' ? restoredMatch(r) : r.mode === 'recall' ? recallSettings(r) : bad();
  },
};

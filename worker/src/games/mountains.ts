import glacierNames from '../../../assets/features/ge_glacier_names.json';
import glacierData from '../../../assets/features/ge_glaciers.json';
import data from '../../../assets/features/ge_peaks.json';
import rangeData from '../../../assets/features/ge_ranges.json';
import drawnRanges from '../../../assets/features/ge_ranges_drawn.json';
import { distanceM, HttpError } from '../validate';
import { isInt, record } from './contest';
import { nameKey, romanised, sameButOneLetter } from './feature_names';
import { drawnShare, metresFrom, type Ring } from './glacier_shape';
import { lineShare, metresToLines, type Line } from './range_shape';
import type { GameModule } from './types';

/**
 * Mountains of Georgia (tool/features/build_peaks.py) its glaciers (build_glaciers.py) and ranges
 * (build_ranges.py). Two games in one module:
 *   match   names in a mixed order are put to places on the map. The session keeps its own copy of the summits, so
 *           a later change of the data doesn't touch it.
 *   recall  the student shows summits on an empty map and writes their names from memory. Any summit of the
 *           region counts, not only the well-known ones.
 * Either way the whole answer is sent once, and the first one counts. With more than one try each is a round of its own
 * and the last one counts: before it the student learns only what was wrong, never what is right. So nothing is gained
 * by a phone that sends the last one first.
 * The time limit and the number of hints are kept by the phone; the server passes them on.
 * A glacier is an area with the year it was mapped. A touch inside it or by its edge is a hit; if the teacher asks for
 * it, half of the points for the place of a big one are for its outline, drawn by the student.
 * A range is a line. A touch anywhere along it is a hit; of a long one the line may be asked for in the same way.
 */

const MAX_PEAKS = 20;
const MIN_MATCH = 3;
const MAX_NAME = 60;
const MAPS = ['plain', 'osm', 'topo'];

/** Metres from the summit: all the points up to the first number, none from the second. */
const LEVELS: Record<string, [number, number]> = { easy: [5000, 30000], normal: [2000, 15000], hard: [1000, 8000] };

/** Metres from a glacier's edge that still count as on it. */
const EDGE = 500;
/** Square kilometres from which a glacier is big enough to be drawn with a finger. */
const BIG = 5;
/** Kilometres from which a range is long enough to be drawn. */
const LONG = 20;
/** Points of a drawn outline, and of all of them in one answer, which has to fit into a submission. */
const MAX_RING = 30, MAX_POINTS = 200;
const WHAT = ['peaks', 'glaciers', 'ranges'];
const MAX_TRIES = 3, MAX_HINTS = 10, MAX_MINUTES = 60;

/** A summit, or with [rings] a glacier, or with [lines] a range. */
type Peak = {
  id: string; name: { ka: string; en?: string }; also?: string[]; at: number[]; regions: string[]; level: number; elevationM?: number;
  rings?: number[][][]; areaKm2?: number; observed?: string;
  lines?: number[][][]; lengthKm?: number;
};
type Kind = 'peak' | 'glacier' | 'range';
type Spot = { id: string; ka: string; en: string; at: [number, number]; year?: string; rings?: Ring[]; kind?: 'range'; lines?: Line[]; hint?: Hint };
/** Where a named place is and how high, big or long. */
type Hint = { regions: string[]; metres?: number; km2?: number; km?: number };
type Common = { map: string; show: boolean; tries?: number; hints?: number; minutes?: number };
type Match = Common & { mode: 'match'; drag: boolean; spots: Spot[]; names: number[] };
type Recall = Common & { mode: 'recall'; region: string | null; count: number; level: string; typos: boolean; what?: string[]; draw?: boolean };
type MountainSettings = Match | Recall;
type Item = {
  lat: number; lon: number; name: string; kind?: 'glacier' | 'range'; outline?: Ring;
  named: boolean; place: number; m?: number; drawn?: number; peak?: Spot; why?: 'unknown' | 'repeat';
};

// Outlines and names are two files, since they are from two sources under two licences; so are the ranges.
const called = glacierNames.names as Record<string, { ka: string; en?: string; also?: string[] }>;
const glaciers = (glacierData.features as Omit<Peak, 'name'>[]).map((g): Peak => ({ ...g, name: called[g.id], also: called[g.id].also }));
const peaks: Peak[] = [...(data.features as Peak[]), ...glaciers, ...(rangeData.features as Peak[]), ...(drawnRanges.features as Peak[])];
const kindOf = (p: Peak): Kind => (p.rings ? 'glacier' : p.lines ? 'range' : 'peak');
const byId = new Map(peaks.map((p) => [p.id, p]));
const regions = new Set(peaks.flatMap((p) => p.regions));
const spot = (p: Peak): Spot => ({
  id: p.id, ka: p.name.ka, en: p.name.en ?? p.name.ka, at: [p.at[0], p.at[1]], ...(p.observed ? { year: p.observed } : {}),
  ...(p.lines ? { kind: 'range' } : {}),
});

function bad(code = 'bad_mountains'): never {
  throw new HttpError(400, code);
}

/** What may be shown in a session from memory. */
const inScope = (s: { region: string | null; what?: string[] }) =>
  peaks.filter(
    (p) => (s.region === null || p.regions.includes(s.region)) && (s.what ?? ['peaks']).includes(`${kindOf(p)}s`),
  );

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

const shareWithin = (metres: number, near: number, far: number) => Math.min(1, Math.max(0, (far - metres) / (far - near)));
export const placeShare = (metres: number, level: string) => shareWithin(metres, ...LEVELS[level]);

function common(r: Record<string, unknown>): Common {
  if (!MAPS.includes(r.map as string) || typeof r.show !== 'boolean') bad();
  const { tries = 1, hints = 0, minutes = null } = r;
  if (!isInt(tries, 1, MAX_TRIES) || !isInt(hints, 0, MAX_HINTS) || (minutes !== null && !isInt(minutes, 1, MAX_MINUTES))) bad();
  // Without a word about what was wrong another try would be a guess.
  if ((tries as number) > 1 && !r.show) bad();
  return {
    map: r.map as string, show: r.show as boolean,
    ...((tries as number) > 1 ? { tries: tries as number } : {}),
    ...((hints as number) > 0 ? { hints: hints as number } : {}),
    ...(minutes !== null ? { minutes: minutes as number } : {}),
  };
}

const hintOf = (p: Peak): Hint => ({
  regions: p.regions,
  ...(p.elevationM ? { metres: Math.round(p.elevationM) } : {}),
  ...(p.areaKm2 ? { km2: p.areaKm2 } : {}),
  ...(p.lengthKm ? { km: p.lengthKm } : {}),
});

/** How many hints the student says they used: nothing if none. */
function hintsOf(raw: Record<string, unknown>, s: Common): { hints?: number } {
  if (raw.hints === undefined || raw.hints === 0) return {};
  if (!isInt(raw.hints, 1, s.hints ?? 0)) bad('bad_answer');
  return { hints: raw.hints as number };
}

function recallSettings(r: Record<string, unknown>): Recall {
  if (r.region !== null && !regions.has(r.region as string)) bad();
  if (!isInt(r.count, 1, MAX_PEAKS) || !Object.hasOwn(LEVELS, r.level as string) || typeof r.typos !== 'boolean') bad();
  // Sessions made before there were glaciers say neither.
  const { what = ['peaks'], draw = false } = r;
  if (!Array.isArray(what) || what.length === 0 || new Set(what).size !== what.length || !what.every((w) => WHAT.includes(w))) bad();
  const kinds = WHAT.filter((w) => (what as string[]).includes(w)), peaksOnly = kinds.join() === 'peaks';
  if (typeof draw !== 'boolean' || (draw && peaksOnly)) bad();
  const s: Recall = {
    mode: 'recall', ...common(r), region: r.region as string | null, count: r.count as number, level: r.level as string,
    typos: r.typos as boolean, ...(peaksOnly ? {} : { what: kinds, draw: draw as boolean }),
  };
  if (inScope(s).length < s.count) bad();
  return s;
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
  const rules = common(r);
  // From west to east, so that the order of the places says nothing of the teacher's list.
  const spots = chosen.map((p): Spot => ({ ...spot(p), ...(p.rings ? { rings: p.rings as Ring[] } : {}), ...(p.lines ? { lines: p.lines as Line[] } : {}), ...(rules.hints ? { hint: hintOf(p) } : {}) })).sort((a, b) => a.at[0] - b.at[0]);
  return { mode: 'match', ...rules, drag: r.drag as boolean, spots, names: shuffled(spots.length) };
}

/** A ring or line of [least] to [most] points on the globe, or null. */
function ringOf(raw: unknown, most: number, least = 3): Ring | null {
  if (!Array.isArray(raw) || raw.length < least || raw.length > most) return null;
  const fine = (v: unknown, limit: number) => typeof v === 'number' && Math.abs(v) <= limit;
  if (!raw.every((p) => Array.isArray(p) && p.length === 2 && fine(p[0], 180) && fine(p[1], 90))) return null;
  return raw.map(([lon, lat]) => [lon, lat] as [number, number]);
}

function restoredHint(raw: unknown): Hint {
  const h = record(raw);
  if (!Array.isArray(h.regions) || h.regions.length > 20 || !h.regions.every((x) => typeof x === 'string' && x.length <= 60)) bad();
  const out: Hint = { regions: h.regions as string[] };
  for (const k of ['metres', 'km2', 'km'] as const) {
    if (h[k] === undefined) continue;
    if (typeof h[k] !== 'number' || !((h[k] as number) >= 0 && (h[k] as number) < 1e5)) bad();
    out[k] = h[k] as number;
  }
  return out;
}

function restoredMatch(r: Record<string, unknown>): Match {
  if (!Array.isArray(r.spots) || r.spots.length < MIN_MATCH || r.spots.length > MAX_PEAKS || typeof r.drag !== 'boolean') bad();
  const text = (v: unknown) => (typeof v === 'string' && v.length > 0 && v.length <= 80 ? v : bad());
  const degrees = (v: unknown, most: number) => (typeof v === 'number' && Math.abs(v) <= most ? v : bad());
  const spots = (r.spots as unknown[]).map(record).map((p): Spot => {
    const at = Array.isArray(p.at) ? p.at : bad();
    const base: Spot = {
      id: text(p.id), ka: text(p.ka), en: text(p.en), at: [degrees(at[0], 180), degrees(at[1], 90)],
      ...(p.hint === undefined ? {} : { hint: restoredHint(p.hint) }),
    };
    if (p.lines !== undefined) {
      if (!Array.isArray(p.lines) || p.lines.length === 0 || p.lines.length > 20) bad();
      return { ...base, kind: 'range', lines: (p.lines as unknown[]).map((line) => ringOf(line, 2000, 2) ?? bad()) };
    }
    if (p.rings === undefined) return base;
    if (!Array.isArray(p.rings) || p.rings.length === 0 || p.rings.length > 20) bad();
    return { ...base, year: text(p.year), rings: (p.rings as unknown[]).map((ring) => ringOf(ring, 500) ?? bad()) };
  });
  const names = r.names as number[];
  if (!Array.isArray(names) || names.length !== spots.length || new Set(names).size !== names.length) bad();
  if (!names.every((n) => isInt(n, 0, spots.length - 1))) bad();
  return { mode: 'match', ...common(r), drag: r.drag as boolean, spots, names: [...names] };
}

/** Metres from a point to a summit, to the edge of a glacier or to the line of a range. */
const awayFrom = (p: Peak, lat: number, lon: number) =>
  p.lines ? metresToLines(p.lines as Line[], lat, lon) : p.rings ? metresFrom(p.rings as Ring[], lat, lon) : distanceM(lat, lon, p.at[1], p.at[0]);

const round2 = (v: number) => Math.round(v * 100) / 100;

/** What an item earns at p: the share of the points for the place, the metres, and how well a big glacier or a long range is drawn. */
function placed(s: Recall, item: { lat: number; lon: number; outline?: Ring }, p: Peak): { place: number; m: number; drawn?: number } {
  const m = Math.round(awayFrom(p, item.lat, item.lon));
  const touch = p.rings ? shareWithin(m, EDGE, LEVELS[s.level][1]) : placeShare(m, s.level);
  if (!s.draw || ((p.areaKm2 ?? 0) < BIG && (p.lengthKm ?? 0) < LONG)) return { place: round2(touch), m };
  const drawn = !item.outline ? 0 : p.lines ? lineShare(p.lines as Line[], item.outline) : drawnShare(p.rings as Ring[], item.outline);
  return { place: round2((touch + drawn) / 2), m, drawn: round2(drawn) };
}

/** Which summit, glacier or range a written name means: the unused one nearest to the point, 'repeat' if all are used. */
function find(s: Recall, kind: Kind, given: string, lat: number, lon: number, used: Set<string>): Peak | 'repeat' | null {
  const scope = inScope(s).filter((p) => kindOf(p) === kind);
  let found = scope.filter((p) => keysOf(p).has(given));
  if (found.length === 0 && s.typos) {
    found = scope.filter((p) => [...keysOf(p)].some((k) => sameButOneLetter(k, given)));
    // Near to two different names: no telling which was meant.
    if (new Set(found.map((p) => p.name.ka)).size > 1) return null;
  }
  if (found.length === 0) return null;
  const free = found.filter((p) => !used.has(p.id));
  if (free.length === 0) return 'repeat';
  const away = (p: Peak) => awayFrom(p, lat, lon);
  return free.reduce((a, b) => (away(b) < away(a) ? b : a));
}

function recallAnswer(raw: Record<string, unknown>, s: Recall): { items: Item[]; hints?: number } {
  if (!Array.isArray(raw.items) || raw.items.length === 0 || raw.items.length > s.count) bad('bad_answer');
  const used = new Set<string>(), what = s.what ?? ['peaks'];
  let points = 0;
  const items = (raw.items as unknown[]).map((v): Item => {
    const { lat, lon, name, kind, outline } = (typeof v === 'object' && v !== null ? v : {}) as Record<string, unknown>;
    if (typeof lat !== 'number' || typeof lon !== 'number' || !(Math.abs(lat) <= 90) || !(Math.abs(lon) <= 180)) bad('bad_answer');
    if (typeof name !== 'string' || !name.trim() || name.length > MAX_NAME) bad('bad_answer');
    // With one kind in the session there is nothing to say; otherwise a mark without a word is a mountain.
    const own = what.length === 1 ? (what[0].slice(0, -1) as Kind) : what.includes(`${kind}s`) ? (kind as Kind) : 'peak';
    let ring: Ring | undefined;
    if (s.draw && own !== 'peak' && outline !== undefined) {
      ring = ringOf(outline, MAX_RING, own === 'range' ? 2 : 3) ?? bad('bad_answer');
      if ((points += ring.length) > MAX_POINTS) bad('bad_answer');
    }
    const said = {
      lat: lat as number, lon: lon as number, name: (name as string).trim(),
      ...(own === 'peak' ? {} : { kind: own }), ...(ring ? { outline: ring } : {}),
    };
    const key = nameKey(said.name);
    const p = key ? find(s, own, key, said.lat, said.lon, used) : null;
    if (p === null) return { ...said, named: false, place: 0, why: 'unknown' };
    if (p === 'repeat') return { ...said, named: false, place: 0, why: 'repeat' };
    used.add(p.id);
    return { ...said, named: true, ...placed(s, said, p), peak: spot(p) };
  });
  // A wrong name still leaves the points of the place, but only at a well-known summit: with all 900 of them any
  // click in the mountains would be near one. After the names, so that these keep their summits.
  for (const item of items) {
    if (item.why !== 'unknown') continue;
    const away = (p: Peak) => awayFrom(p, item.lat, item.lon);
    const free = inScope(s).filter((p) => p.level === 1 && kindOf(p) === (item.kind ?? 'peak') && !used.has(p.id));
    if (free.length === 0) continue;
    const p = free.reduce((a, b) => (away(b) < away(a) ? b : a));
    const found = placed(s, item, p);
    if (found.place === 0) continue;
    used.add(p.id);
    Object.assign(item, { ...found, peak: spot(p) });
  }
  return { items, ...hintsOf(raw, s) };
}

function matchAnswer(raw: Record<string, unknown>, s: Match): { pairs: (number | null)[]; hints?: number } {
  const n = s.spots.length;
  if (!Array.isArray(raw.pairs) || raw.pairs.length !== n) bad('bad_answer');
  const pairs = raw.pairs as (number | null)[];
  const given = pairs.filter((v) => v !== null);
  if (given.length === 0 || !given.every((v) => isInt(v, 0, n - 1)) || new Set(given).size !== given.length) bad('bad_answer');
  return { pairs: [...pairs], ...hintsOf(raw, s) };
}

/**
 * A template (templates.ts): what the setup page sends for a session, and what its list was chosen from, so that the
 * page opens as it was left. Checked as a session is, since one is made from it.
 */
export function readTemplateData(raw: unknown): Record<string, unknown> {
  const r = record(raw);
  if (r.mode === 'recall') return recallSettings(r);
  if (r.mode !== 'match') bad();
  matchSettings(r);
  const { region = null, what = ['peaks'], pool = 1 } = r;
  if (region !== null && !regions.has(region as string)) bad();
  if (!Array.isArray(what) || what.length === 0 || !what.every((w) => WHAT.includes(w)) || !isInt(pool, 1, 3)) bad();
  return { mode: 'match', ...common(r), drag: r.drag, peaks: r.peaks, region, what: WHAT.filter((w) => (what as string[]).includes(w)), pool };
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
    // The outlines by the number of their place, each with its year.
    const areas = spots.flatMap((p, i) => (p.rings ? [{ i, year: p.year, rings: p.rings }] : []));
    const ridges = spots.flatMap((p, i) => (p.lines ? [{ i, lines: p.lines }] : []));
    return { ...rest, ...(areas.length ? { areas } : {}), ...(ridges.length ? { ridges } : {}), spots: spots.map((p) => p.at), names: names.map((i) => ({ ka: spots[i].ka, en: spots[i].en, ...(spots[i].hint ? { hint: spots[i].hint } : {}) })) };
  },
  validateAnswer(raw, s) {
    const a = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
    return s.mode === 'match' ? matchAnswer(a, s) : recallAnswer(a, s);
  },
  score(s, answer, _place, round) {
    if (!isInt(round, 0, (s.tries ?? 1) - 1)) throw new HttpError(400, 'bad_round');
    const n = round as number;
    if (s.mode === 'match') {
      const right = (answer.pairs as (number | null)[]).filter((v, i) => v !== null && s.names[v] === i).length;
      return { round: n, distance: null, score: Math.round((100 * right) / s.spots.length) };
    }
    const sum = (answer.items as Item[]).reduce((a, i) => a + (i.named ? 50 : 0) + 50 * i.place, 0);
    return { round: n, distance: null, score: Math.round(sum / s.count) };
  },
  feedback(s, row) {
    if (!s.show) return { stored: true };
    const answer = (row.answer ? JSON.parse(row.answer) : {}) as { pairs?: (number | null)[]; items?: Item[] };
    const more = row.round < (s.tries ?? 1) - 1 && (row.score ?? 0) < 100;
    if (s.mode === 'match') {
      if (more) return { score: row.score, more, marks: (answer.pairs ?? []).map((v, i) => (v === null ? null : s.names[v] === i)) };
      return { score: row.score, right: s.spots.map((_, i) => s.names.indexOf(i)) };
    }
    const items = answer.items ?? [];
    // Not which one it was near, nor how far: that would be the answer.
    if (more) return { score: row.score, more, items: items.map(({ peak: _, m, ...i }) => (i.named ? { ...i, m } : i)) };
    const named = new Set(items.map((i) => i.peak?.id));
    const others = inScope(s).filter((p) => p.level === 1 && !named.has(p.id)).map(spot);
    return { score: row.score, items, others };
  },
  restoreSettings(raw) {
    if (typeof raw !== 'object' || raw === null) bad();
    const r = raw as Record<string, unknown>;
    return r.mode === 'match' ? restoredMatch(r) : r.mode === 'recall' ? recallSettings(r) : bad();
  },
};

import { HttpError } from '../validate';
import type { GameModule, StoredAnswer } from './types';

// The two turned games as a contest: everyone gets the same mixed map, and a student sends the turns, not the
// result. The turns are done again here from the start, so a score can't be made up.

const MAX_ROUNDS = 5;
/** Undone turns are not sent, so no one needs more; the answer must also fit into one request. */
export const MAX_MOVES = 500;
const ID = /^[a-z0-9_-]{1,60}$/;
/** What the app's TurningLevel says (lib/turning/turning.dart). */
const LEVELS: Record<string, { rings: number; steps: number; linked: boolean }> = {
  easy: { rings: 3, steps: 8, linked: false },
  medium: { rings: 4, steps: 12, linked: false },
  hard: { rings: 4, steps: 12, linked: true },
};
const KINDS = ['regions', 'centres', 'municipalities'];
/** The points of a round map: for putting it together, and for knowing the place. */
const WHOLE = 80;
const KNOWN = 20;

type Clock = { startedAt?: number; endsAt?: number; resetAt?: number };
type NamesSettings = Clock & {
  level: string;
  kind: string;
  region?: string;
  places: string[];
  triples: number[][];
  rounds: { at: number[] }[];
};
type RingsSettings = Clock & { level: string; rounds: { place: string; choices: string[]; at: number[] }[] };

const bad = (code = 'bad_turning'): never => {
  throw new HttpError(400, code);
};
const isInt = (v: unknown, min: number, max: number): v is number =>
  typeof v === 'number' && Number.isInteger(v) && v >= min && v <= max;
const isId = (v: unknown): v is string => typeof v === 'string' && ID.test(v);

function record(raw: unknown): Record<string, unknown> {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) bad();
  return raw as Record<string, unknown>;
}

function rounds(raw: unknown): Record<string, unknown>[] {
  if (!Array.isArray(raw) || raw.length === 0 || raw.length > MAX_ROUNDS) bad();
  return (raw as unknown[]).map(record);
}

/** The clock the server itself keeps in the settings, so that a restored session still shows its times. */
function clock(r: Record<string, unknown>): Clock {
  const out: Clock = {};
  for (const k of ['startedAt', 'endsAt', 'resetAt'] as const) {
    if (isInt(r[k], 0, 1e11)) out[k] = r[k] as number;
  }
  return out;
}

function namesSettings(raw: unknown): NamesSettings {
  const r = record(raw);
  if (typeof r.level !== 'string' || !Object.hasOwn(LEVELS, r.level) || !KINDS.includes(r.kind as string)) bad();
  if ((r.kind === 'municipalities') !== isId(r.region)) bad();
  const places = r.places as unknown[];
  if (!Array.isArray(places) || places.length < 3 || places.length > 30 || !places.every(isId)) bad();
  if (new Set(places).size !== places.length) bad();
  const count = places.length;
  const triples = r.triples as unknown[];
  if (!Array.isArray(triples) || triples.length === 0 || triples.length > 60) bad();
  const turned = triples.map((t) => {
    if (!Array.isArray(t) || t.length !== 3 || !t.every((i) => isInt(i, 0, count - 1)) || new Set(t).size !== 3) bad();
    return [...(t as number[])];
  });
  const list = rounds(r.rounds).map(({ at }) => {
    if (!Array.isArray(at) || at.length !== count || !at.every((i) => isInt(i, 0, count - 1))) bad();
    const names = at as number[];
    if (new Set(names).size !== count || names.every((n, i) => n === i)) bad();
    return { at: [...names] };
  });
  return {
    level: r.level as string,
    kind: r.kind as string,
    ...(r.kind === 'municipalities' ? { region: r.region as string } : {}),
    places: [...(places as string[])],
    triples: turned,
    rounds: list,
  };
}

function ringsSettings(raw: unknown): RingsSettings {
  const r = record(raw);
  if (typeof r.level !== 'string' || !Object.hasOwn(LEVELS, r.level)) bad();
  const level = LEVELS[r.level as string];
  return {
    level: r.level as string,
    rounds: rounds(r.rounds).map(({ place, choices, at }) => {
      if (!isId(place) || !Array.isArray(choices) || choices.length !== 4 || !choices.every(isId)) bad();
      const ids = choices as string[];
      if (new Set(ids).size !== ids.length || !ids.includes(place as string)) bad();
      if (!Array.isArray(at) || at.length !== level.rings || !at.every((x) => isInt(x, 1, level.steps - 1))) bad();
      return { place: place as string, choices: [...ids], at: [...(at as number[])] };
    }),
  };
}

/** What a student gets: the mixed maps only once the clock has started, so that nobody begins before the others. */
function shown<S extends NamesSettings | RingsSettings>(s: S): Record<string, unknown> {
  return { ...s, count: s.rounds.length, rounds: s.startedAt === undefined ? [] : s.rounds };
}

function movesOf(raw: unknown, ok: (a: unknown, b: unknown) => boolean): number[][] {
  const moves = record(raw).moves;
  if (!Array.isArray(moves) || moves.length > MAX_MOVES) bad('bad_answer');
  return (moves as unknown[]).map((m) => {
    if (!Array.isArray(m) || m.length !== 2 || !ok(m[0], m[1])) bad('bad_answer');
    return [...(m as number[])];
  });
}

function roundOf<R>(list: R[], round: unknown): R {
  if (!isInt(round, 0, list.length - 1)) throw new HttpError(400, 'bad_round');
  return list[round];
}

const feedback = (_s: unknown, row: StoredAnswer) => ({ score: row.score });

/** The names after the turns: which name stands on each place. The same as NamesGame.turn in the app. */
export function turnNames(start: number[], triples: number[][], moves: number[][]): number[] {
  const at = [...start];
  for (const [point, clockwise] of moves) {
    const [a, b, c] = triples[point];
    const [x, y, z] = [at[a], at[b], at[c]];
    [at[a], at[b], at[c]] = clockwise ? [z, x, y] : [y, z, x];
  }
  return at;
}

/** Name carousel: 100 for every name in its place, else the share of the misplaced names that were put right. */
export const turning: GameModule<NamesSettings> = {
  id: 'turning',
  timed: true,
  answers: 'first',
  settings: (body) => namesSettings(body.turning),
  studentView: shown,
  validateAnswer: (raw, s) => ({ moves: movesOf(raw, (p, c) => isInt(p, 0, s.triples.length - 1) && isInt(c, 0, 1)) }),
  score(s, answer, _place, round) {
    const { at } = roundOf(s.rounds, round);
    const right = (names: number[]) => names.filter((n, i) => n === i).length;
    const before = right(at);
    const after = right(turnNames(at, s.triples, answer.moves as number[][]));
    const score = Math.max(0, Math.floor((100 * (after - before)) / (at.length - before)));
    return { round: round as number, distance: null, score };
  },
  feedback,
  restoreSettings: (raw) => ({ ...namesSettings(raw), ...clock(record(raw)) }),
};

/** Round map: 80 for the whole map, or a share for each ring that stands right; 20 more for knowing the place. */
export const rings: GameModule<RingsSettings> = {
  id: 'rings',
  timed: true,
  answers: 'first',
  settings: (body) => ringsSettings(body.rings),
  studentView: shown,
  validateAnswer(raw, s) {
    const { rings: count, steps } = LEVELS[s.level];
    const moves = movesOf(raw, (r, by) => isInt(r, 0, count - 1) && isInt(by, 1 - steps, steps - 1) && by !== 0);
    const pick = (raw as Record<string, unknown>).pick ?? null;
    if (pick !== null && !isId(pick)) bad('bad_answer');
    return { moves, pick };
  },
  score(s, answer, _place, round) {
    const { at: start, place } = roundOf(s.rounds, round);
    const { steps, linked } = LEVELS[s.level];
    const at = [...start];
    for (const [ring, by] of answer.moves as number[][]) {
      at[ring] += by;
      if (linked && ring + 1 < at.length) at[ring + 1] += by;
    }
    const right = at.filter((x) => x % steps === 0).length;
    const whole = right === at.length;
    // The place is asked only when the map is whole.
    const score = Math.floor((WHOLE * right) / at.length) + (whole && answer.pick === place ? KNOWN : 0);
    return { round: round as number, distance: null, score };
  },
  feedback,
  restoreSettings: (raw) => ({ ...ringsSettings(raw), ...clock(record(raw)) }),
};

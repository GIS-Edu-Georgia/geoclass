import { HttpError } from '../validate';
import type { GameModule } from './types';

const MAPS = ['world', 'Europe', 'Asia', 'Africa', 'North America', 'South America', 'Oceania', 'ge_regions', 'ge_municipalities'];
const DIRECTIONS = ['ns', 'sn', 'we', 'ew'];
const MIN_ITEMS = 4;
const MAX_ITEMS = 6;
const MAX_QUESTIONS = 10;
const MAX_NAME = 80;
const ID = /^[A-Za-z0-9_.-]{1,40}$/;

type Item = { id: string; ka: string; en: string };
type Question = { items: Item[]; order: string[] };
type OrderSettings = { map: string; direction: string; questions: Question[] };

const bad = (code = 'bad_order'): never => {
  throw new HttpError(400, code);
};

/** Whether [ids] holds each id of [items] exactly once. */
function isOrderOf(ids: unknown, items: Item[]): ids is string[] {
  if (!Array.isArray(ids) || ids.length !== items.length) return false;
  const want = new Set(items.map((i) => i.id));
  const seen = new Set<string>();
  for (const id of ids) {
    if (typeof id !== 'string' || !want.has(id) || seen.has(id)) return false;
    seen.add(id);
  }
  return true;
}

function checked(raw: unknown): OrderSettings {
  if (typeof raw !== 'object' || raw === null) bad();
  const r = raw as Record<string, unknown>;
  if (!MAPS.includes(r.map as string) || !DIRECTIONS.includes(r.direction as string)) bad();
  const qs = r.questions;
  if (!Array.isArray(qs) || qs.length === 0 || qs.length > MAX_QUESTIONS) bad();
  const questions = (qs as unknown[]).map((q): Question => {
    if (typeof q !== 'object' || q === null) bad();
    const { items, order } = q as Record<string, unknown>;
    if (!Array.isArray(items) || items.length < MIN_ITEMS || items.length > MAX_ITEMS) bad();
    const clean = (items as unknown[]).map((i): Item => {
      const { id, ka, en } = (typeof i === 'object' && i !== null ? i : {}) as Record<string, unknown>;
      const name = (v: unknown) => typeof v === 'string' && v.trim().length > 0 && v.length <= MAX_NAME;
      if (typeof id !== 'string' || !ID.test(id) || !name(ka) || !name(en)) bad();
      return { id: id as string, ka: ka as string, en: en as string };
    });
    if (new Set(clean.map((i) => i.id)).size !== clean.length || !isOrderOf(order, clean)) bad();
    return { items: clean, order: [...(order as string[])] };
  });
  return { map: r.map as string, direction: r.direction as string, questions };
}

/** A shuffle that is the same for the same seed, so a student who reloads sees the same list. */
/** The question's places shuffled, never already in the right order, or the class could score by sending it as it
 * came. Seeded, so every device of a session sees the same list. */
function playOrder(q: Question, seed: string) {
  for (let n = 0; ; n++) {
    const s = shuffled(q.items, n === 0 ? seed : `${seed}:${n}`);
    if (s.some((it, i) => it.id !== q.order[i])) return s;
  }
}

function shuffled<T>(list: T[], seed: string): T[] {
  let h = 2166136261;
  for (let i = 0; i < seed.length; i++) h = Math.imul(h ^ seed.charCodeAt(i), 16777619);
  const next = () => {
    h = (h + 0x6d2b79f5) | 0;
    let t = Math.imul(h ^ (h >>> 15), 1 | h);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(next() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** The share of pairs the answer puts in the same order as [right], 0 to 100. */
export function pairScore(answer: string[], right: string[]): number {
  const at = new Map(answer.map((id, i) => [id, i]));
  let good = 0;
  let all = 0;
  for (let i = 0; i < right.length; i++) {
    for (let j = i + 1; j < right.length; j++) {
      all++;
      if (at.get(right[i])! < at.get(right[j])!) good++;
    }
  }
  return all === 0 ? 0 : Math.round((100 * good) / all);
}

/**
 * Put in order: a few places, sorted north to south, south to north, west to east or east to west. The teacher's
 * app works out the right order from the maps and sends it; it stays here. A student gets only the score.
 */
export const order: GameModule<OrderSettings> = {
  id: 'order',
  timed: false,
  answers: 'first',
  settings: (body) => checked(body.order),
  studentView: (s, sessionId) => ({
    map: s.map,
    direction: s.direction,
    questions: s.questions.map((q, i) => ({ items: playOrder(q, `${sessionId}:${i}`) })),
  }),
  validateAnswer(raw) {
    if (typeof raw !== 'object' || raw === null) bad('bad_answer');
    const ids = (raw as Record<string, unknown>).order;
    if (!Array.isArray(ids) || ids.length > MAX_ITEMS || !ids.every((id) => typeof id === 'string')) bad('bad_answer');
    return { order: [...(ids as string[])] };
  },
  score(s, answer, _place, round) {
    const q = typeof round === 'number' && Number.isInteger(round) ? s.questions[round] : undefined;
    if (!q) throw new HttpError(400, 'bad_round');
    if (!isOrderOf(answer.order, q.items)) bad('bad_answer');
    return { round: round as number, distance: null, score: pairScore(answer.order as string[], q.order) };
  },
  feedback: (_s, row) => ({ score: row.score }),
  restoreSettings: checked,
};

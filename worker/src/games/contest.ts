import { HttpError } from '../validate';
import type { StoredAnswer } from './types';

// What the contests on phones have in common (turning.ts, zones.ts): rounds that everyone gets when the teacher starts
// the clock, and the first answer to each counts.

const ID = /^[a-z0-9_-]{1,60}$/;

export type Clock = { startedAt?: number; endsAt?: number; resetAt?: number };

export const bad = (code = 'bad_turning'): never => {
  throw new HttpError(400, code);
};
export const isInt = (v: unknown, min: number, max: number): v is number =>
  typeof v === 'number' && Number.isInteger(v) && v >= min && v <= max;
export const isId = (v: unknown): v is string => typeof v === 'string' && ID.test(v);

export function record(raw: unknown): Record<string, unknown> {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) bad();
  return raw as Record<string, unknown>;
}

export function rounds(raw: unknown, most: number): Record<string, unknown>[] {
  if (!Array.isArray(raw) || raw.length === 0 || raw.length > most) bad();
  return (raw as unknown[]).map(record);
}

/** The clock the server itself keeps in the settings, so that a restored session still shows its times. */
export function clock(r: Record<string, unknown>): Clock {
  const out: Clock = {};
  for (const k of ['startedAt', 'endsAt', 'resetAt'] as const) {
    if (isInt(r[k], 0, 1e11)) out[k] = r[k] as number;
  }
  return out;
}

/** What a student gets: the maps only once the clock has started, so that nobody begins before the others. */
export function shown(s: Clock & { rounds: unknown[] }): Record<string, unknown> {
  return { ...s, count: s.rounds.length, rounds: s.startedAt === undefined ? [] : s.rounds };
}

export function roundOf<R>(list: R[], round: unknown): R {
  if (!isInt(round, 0, list.length - 1)) throw new HttpError(400, 'bad_round');
  return list[round];
}

export const feedback = (_s: unknown, row: StoredAnswer) => ({ score: row.score });

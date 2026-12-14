import { HttpError } from '../validate';
import type { GameModule } from './types';

const TRANSPORT = ['plane', 'train', 'car', 'bus', 'ship', 'bike', 'foot'];
const COMPANY = ['alone', 'family', 'friends', 'class'];

function text(value: unknown, max: number, required: boolean): string {
  const s = typeof value === 'string' ? value.trim() : '';
  if ((required && !s) || s.length > max) throw new HttpError(400, 'bad_answer');
  return s;
}

function oneOf(value: unknown, allowed: string[]): string {
  if (typeof value !== 'string' || !allowed.includes(value)) throw new HttpError(400, 'bad_answer');
  return value;
}

// What the teacher can ask for in the presentation, in this order. The app has the texts (lib/travel/assignment.dart).
const ASSIGNMENT_QUESTIONS = ['why', 'where', 'differs', 'cost', 'route', 'nature', 'culture', 'sights', 'safety', 'responsible', 'class'];
const MAX_SLIDES = 30;
const MAX_MINUTES = 60;
const MAX_NOTE = 1000;

/** The presentation the teacher asks for after the answers: each student about the place they picked. */
export type Assignment = { questions: string[]; slides: number; minutes: number; due: string | null; note: string };
type TravelSettings = { assignment?: Assignment };

/** Only the known fields, so nothing else a client sends gets stored. Throws HttpError 400 if bad. */
export function validateAssignment(raw: unknown): Assignment {
  const bad = new HttpError(400, 'bad_assignment');
  if (typeof raw !== 'object' || raw === null) throw bad;
  const a = raw as Record<string, unknown>;
  const asked = a.questions;
  if (!Array.isArray(asked) || asked.length === 0 || !asked.every((q) => ASSIGNMENT_QUESTIONS.includes(q))) throw bad;
  const whole = (v: unknown, max: number) => {
    if (typeof v !== 'number' || !Number.isInteger(v) || v < 1 || v > max) throw bad;
    return v;
  };
  const due = a.due ?? null;
  if (due !== null) {
    // A real calendar day: 2026-02-30 would come back as another date.
    const day = typeof due === 'string' && /^20\d{2}-\d{2}-\d{2}$/.test(due) ? new Date(`${due}T00:00:00Z`) : null;
    if (!day || Number.isNaN(day.getTime()) || day.toISOString().slice(0, 10) !== due) throw bad;
  }
  if (a.note !== undefined && typeof a.note !== 'string') throw bad;
  const note = ((a.note as string | undefined) ?? '').trim();
  if (note.length > MAX_NOTE) throw bad;
  return {
    questions: ASSIGNMENT_QUESTIONS.filter((q) => asked.includes(q)),
    slides: whole(a.slides, MAX_SLIDES),
    minutes: whole(a.minutes, MAX_MINUTES),
    due: due as string | null,
    note,
  };
}

/** Travel: each student pins a place they'd like to go and says why, how and with whom. Nothing is scored. */
export const travel: GameModule<TravelSettings> = {
  id: 'travel',
  timed: false,
  answers: 'replace',
  settings: () => ({}),
  studentView: (settings) => settings,
  validateAnswer(raw) {
    if (typeof raw !== 'object' || raw === null) throw new HttpError(400, 'bad_answer');
    const a = raw as Record<string, unknown>;
    const country = text(a.country, 2, false).toUpperCase();
    if (country && !/^[A-Z]{2}$/.test(country)) throw new HttpError(400, 'bad_answer');
    return {
      place: text(a.place, 120, true),
      country,
      reason: text(a.reason, 500, false),
      transport: oneOf(a.transport, TRANSPORT),
      company: oneOf(a.company, COMPANY),
    };
  },
  score: () => ({ round: 0, distance: null, score: null }),
  feedback: () => ({}),
  restoreSettings(raw) {
    const { assignment } = raw as { assignment?: unknown };
    return assignment === undefined || assignment === null ? {} : { assignment: validateAssignment(assignment) };
  },
};

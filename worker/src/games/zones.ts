import { bad, type Clock, clock, feedback, isId, record, roundOf, rounds, shown } from './contest';
import type { GameModule } from './types';
import { GEORGIA_ZONES, TOUCH_ZONES, touches } from './zone_touch';

/** Each of the twelve zones at most once. */
const MAX_QUESTIONS = 12;
/** On the map of Georgia the levels have names of their own: an app that does not know it asks to update at once. */
const GEORGIA_LEVELS = ['ge_easy', 'ge_hard'];
const LEVELS = ['easy', 'hard', ...GEORGIA_LEVELS];

type Question = { zone: string; choices: string[] };
/** Without a mode, as from apps before it: a zone in colour and four names. */
/** relief: the map shows heights under the zones, as a hint; absent for the plain map. The app draws it. */
type ZonesSettings = Clock & { level: string; relief?: true } & ({ mode?: undefined; rounds: Question[] } | { mode: 'find'; rounds: { zone: string }[] });

function checked(raw: unknown): ZonesSettings {
  const r = record(raw);
  if (!LEVELS.includes(r.level as string)) bad();
  const georgia = GEORGIA_LEVELS.includes(r.level as string);
  const once = <Q extends { zone: string }>(list: Q[]): Q[] => {
    if (new Set(list.map((q) => q.zone)).size !== list.length) bad();
    return list;
  };
  if (r.relief !== undefined && typeof r.relief !== 'boolean') bad();
  const common = { level: r.level as string, ...(r.relief ? { relief: true as const } : {}) };
  const asked = rounds(r.rounds, MAX_QUESTIONS);
  if (r.mode !== undefined) {
    if (r.mode !== 'find' || !asked.every((q) => (georgia ? GEORGIA_ZONES : TOUCH_ZONES).includes(q.zone as string))) bad();
    return { ...common, mode: 'find', rounds: once(asked.map((q) => ({ zone: q.zone as string }))) };
  }
  const list = asked.map(({ zone, choices }) => {
    if (!isId(zone) || !Array.isArray(choices) || choices.length !== 4 || !choices.every(isId)) bad();
    const ids = choices as string[];
    if (new Set(ids).size !== ids.length || !ids.includes(zone as string)) bad();
    if (georgia && !ids.every((id) => GEORGIA_ZONES.includes(id))) bad();
    return { zone: zone as string, choices: [...ids] };
  });
  return { ...common, rounds: once(list) };
}

const within = (v: unknown, max: number): v is number => typeof v === 'number' && v >= 0 && v <= max;

/**
 * Which zone is it: a natural zone in colour on the map of the world or of Georgia, and its name among four. The device is told the
 * zone, because it draws it; the points are given here all the same, for the first answer to each question.
 * With the mode "find" the student gets the name and touches the map; near is how far the finger may have missed.
 */
export const zones: GameModule<ZonesSettings> = {
  id: 'zones',
  timed: true,
  answers: 'first',
  settings: (body) => checked(body.zones),
  studentView: shown,
  validateAnswer(raw, s) {
    const { pick, x, y, near } = record(raw);
    if (s.mode === 'find') {
      if (!within(x, 1) || !within(y, 1) || !within(near, 1)) bad('bad_answer');
      return { x, y, near };
    }
    if (!isId(pick)) bad('bad_answer');
    return { pick };
  },
  async score(s, answer, _place, round) {
    if (s.mode === 'find') {
      const { zone } = roundOf(s.rounds, round);
      const { x, y, near } = answer as { x: number; y: number; near: number };
      return { round: round as number, distance: null, score: (await touches(zone, x, y, near)) ? 100 : 0 };
    }
    const { zone, choices } = roundOf(s.rounds, round);
    if (!choices.includes(answer.pick as string)) bad('bad_answer');
    return { round: round as number, distance: null, score: answer.pick === zone ? 100 : 0 };
  },
  feedback,
  restoreSettings: (raw) => ({ ...checked(raw), ...clock(record(raw)) }),
};

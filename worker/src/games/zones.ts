import { bad, type Clock, clock, feedback, isId, record, roundOf, rounds, shown } from './contest';
import type { GameModule } from './types';

/** Each of the twelve zones at most once. */
const MAX_QUESTIONS = 12;
const LEVELS = ['easy', 'hard'];

type ZonesSettings = Clock & { level: string; rounds: { zone: string; choices: string[] }[] };

function checked(raw: unknown): ZonesSettings {
  const r = record(raw);
  if (!LEVELS.includes(r.level as string)) bad();
  const list = rounds(r.rounds, MAX_QUESTIONS).map(({ zone, choices }) => {
    if (!isId(zone) || !Array.isArray(choices) || choices.length !== 4 || !choices.every(isId)) bad();
    const ids = choices as string[];
    if (new Set(ids).size !== ids.length || !ids.includes(zone as string)) bad();
    return { zone: zone as string, choices: [...ids] };
  });
  if (new Set(list.map((q) => q.zone)).size !== list.length) bad();
  return { level: r.level as string, rounds: list };
}

/**
 * Which zone is it: a natural zone in colour on the map of the world, and its name among four. The device is told the
 * zone, because it draws it; the points are given here all the same, for the first answer to each question.
 */
export const zones: GameModule<ZonesSettings> = {
  id: 'zones',
  timed: true,
  answers: 'first',
  settings: (body) => checked(body.zones),
  studentView: shown,
  validateAnswer(raw) {
    const { pick } = record(raw);
    if (!isId(pick)) bad('bad_answer');
    return { pick };
  },
  score(s, answer, _place, round) {
    const { zone, choices } = roundOf(s.rounds, round);
    if (!choices.includes(answer.pick as string)) bad('bad_answer');
    return { round: round as number, distance: null, score: answer.pick === zone ? 100 : 0 };
  },
  feedback,
  restoreSettings: (raw) => ({ ...checked(raw), ...clock(record(raw)) }),
};

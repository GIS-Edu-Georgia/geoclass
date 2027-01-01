import countryData from '../../../assets/mystery/countries.json';
import heritageData from '../../../assets/mystery/heritage.json';
import { HttpError } from '../validate';
import type { GameModule } from './types';

// Mystery Country. The rules are those of lib/mystery/mystery.dart, and test/fixtures/mystery_rules.json holds both
// to them. The whole game is in the session's settings: a move is taken by playMove (index.ts), not as an answer.

const MIN_TEAMS = 2;
const MAX_TEAMS = 8;
const MAX_ROUNDS = 20;
const MAX_TEAM_NAME = 30;
const MAX_CAPITAL = 100;
// The ids of the last moves, so one sent again after a lost reply isn't counted twice.
const KEPT_MOVES = 40;
const MOVE_ID = /^[A-Za-z0-9_-]{8,64}$/;

const CONTINENTS = ['Europe', 'Asia', 'Africa', 'North America', 'South America', 'Oceania'];
const HEMISPHERES = ['N', 'S', 'E', 'W'];
const PHASES = ['play', 'capital', 'shown', 'over'] as const;
const KINDS = ['question', 'card', 'guess'] as const;

/** A country that can be the secret one. Capitals by their English names. */
export type Country = { continents: string[]; hemispheres: string[]; capitals: string[]; cards: Map<string, boolean> };

const sites = new Map<string, { cultural: boolean; natural: boolean }>(Object.entries(heritageData.sites));

export const COUNTRIES: ReadonlyMap<string, Country> = new Map(
  countryData.countries.map((c) => [
    c.id,
    {
      continents: c.continents,
      hemispheres: c.hemispheres,
      capitals: c.capitals.map((x) => x.en),
      cards: new Map([
        ...Object.entries(c).filter((e): e is [string, boolean] => typeof e[1] === 'boolean'),
        ['cultural', sites.get(c.id)!.cultural],
        ['natural', sites.get(c.id)!.natural],
      ]),
    },
  ]),
);

/** The answer of a card (`sea`, `continent:Asia`); undefined if there is no such card. */
export function answerOf(country: Country, card: string): boolean | undefined {
  const [name, choice, ...rest] = card.split(':');
  if (choice === undefined) return country.cards.get(name);
  if (rest.length > 0) return undefined;
  if (name === 'continent' && CONTINENTS.includes(choice)) return country.continents.includes(choice);
  if (name === 'hemisphere' && HEMISPHERES.includes(choice)) return country.hemispheres.includes(choice);
  return undefined;
}

/** One move of a round. Of a spoken question only the answer is kept, never its words. */
type Step = { team: number; kind: (typeof KINDS)[number]; what: string | null; yes: boolean };

/** play: the teams ask, open cards and guess. capital: the country is found, its capital is asked once. */
export type Game = {
  teams: string[];
  secrets: string[];
  /** The countries were drawn by chance, so a restart draws others. */
  random: boolean;
  scores: number[];
  round: number;
  turn: number;
  /** The team whose turn it is has asked or opened a card. */
  acted: boolean;
  /** On the server it is the session's own status, and isn't stored here. */
  paused: boolean;
  phase: (typeof PHASES)[number];
  steps: Step[];
  foundBy: number | null;
  capitalFound: boolean;
};

export type Move =
  | { do: 'pause' | 'resume' | 'fix' | 'pass' | 'end' | 'next' }
  | { do: 'question'; yes: boolean }
  | { do: 'card'; card: string }
  | { do: 'guess'; country: string }
  | { do: 'capital'; capital: string | null };

/** What a team does on its own phone. The rest is the teacher's. */
export const TEAM_MOVES: readonly string[] = ['card', 'guess', 'capital', 'pass'];

export const newGame = (teams: string[], secrets: string[], random: boolean): Game => ({
  teams,
  secrets,
  random,
  scores: teams.map(() => 0),
  round: 0,
  turn: 0,
  acted: false,
  paused: false,
  phase: 'play',
  steps: [],
  foundBy: null,
  capitalFound: false,
});

/** What the right country brings now: 5 points, one less for each clue opened, but at least 2. */
export const worth = (g: Pick<Game, 'steps'>) => Math.max(2, 5 - g.steps.filter((s) => s.kind === 'card').length);

/** The game after a move, or null if the rules refuse it. The game given stays as it was. */
export function act(game: Game, move: Move, countries: ReadonlyMap<string, Country> = COUNTRIES): Game | null {
  const g = structuredClone(game);
  if (move.do === 'pause' || move.do === 'resume') {
    if (g.paused === (move.do === 'pause') || g.phase === 'over') return null;
    g.paused = !g.paused;
    return g;
  }
  if (g.paused) return null;
  const secret = countries.get(g.secrets[g.round])!;
  const turnTo = (team: number) => {
    g.turn = team % g.teams.length;
    g.acted = false;
  };
  const done = (kind: Step['kind'], what: string) => g.steps.some((s) => s.kind === kind && s.what === what);
  const at = `${g.phase} ${move.do}`;

  if (at === 'play question' && move.do === 'question' && !g.acted) {
    g.steps.push({ team: g.turn, kind: 'question', what: null, yes: move.yes });
    g.acted = true;
  } else if (at === 'play fix') {
    const last = g.steps.filter((s) => s.kind === 'question').at(-1);
    if (!last) return null;
    last.yes = !last.yes;
  } else if (at === 'play card' && move.do === 'card' && !g.acted && !done('card', move.card)) {
    const yes = answerOf(secret, move.card);
    if (yes === undefined) return null;
    g.steps.push({ team: g.turn, kind: 'card', what: move.card, yes });
    g.acted = true;
  } else if (at === 'play guess' && move.do === 'guess' && g.acted && countries.has(move.country) && !done('guess', move.country)) {
    const yes = move.country === g.secrets[g.round];
    g.steps.push({ team: g.turn, kind: 'guess', what: move.country, yes });
    if (yes) {
      g.scores[g.turn] += worth(g);
      g.foundBy = g.turn;
      g.phase = 'capital';
    } else {
      turnTo(g.turn + 1);
    }
  } else if (at === 'play pass') {
    turnTo(g.turn + 1);
  } else if (at === 'capital capital' && move.do === 'capital') {
    g.capitalFound = move.capital !== null && secret.capitals.includes(move.capital);
    if (g.capitalFound) g.scores[g.turn]++;
    g.phase = 'shown';
  } else if (at === 'play end' || at === 'capital end') {
    g.phase = 'shown';
  } else if (at === 'shown next') {
    if (g.round === g.secrets.length - 1) {
      g.phase = 'over';
      return g;
    }
    g.round++;
    g.steps = [];
    g.foundBy = null;
    g.capitalFound = false;
    turnTo(g.round);
    g.phase = 'play';
  } else {
    return null;
  }
  return g;
}

/** As stored in the session: the game, how many moves were taken, and the ids of the last ones. */
export type MysterySettings = Omit<Game, 'paused'> & { n: number; done: string[]; resetAt?: number };

const toStore = ({ paused: _, ...game }: Game, n: number, done: string[]): MysterySettings => ({ ...game, n, done });

/** The settings after a move, and whether the session is now paused; null if the rules refuse the move. */
export function playSettings(s: MysterySettings, paused: boolean, move: Move, moveId: string): { settings: MysterySettings; paused: boolean } | null {
  const { n, done, resetAt, ...game } = s;
  const next = act({ ...game, paused }, move);
  if (!next) return null;
  // A pause changes nothing the teams have seen, so a phone's next move is still good after it.
  const count = move.do === 'pause' || move.do === 'resume' ? n : n + 1;
  const settings = toStore(next, count, [...done, moveId].slice(-KEPT_MOVES));
  return { settings: resetAt === undefined ? settings : { ...settings, resetAt }, paused: next.paused };
}

/** Only the known fields of a move. Throws HttpError 400 if bad. */
export function cleanMove(raw: unknown): Move {
  const m = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
  switch (m.do) {
    case 'pause':
    case 'resume':
    case 'fix':
    case 'pass':
    case 'end':
    case 'next':
      return { do: m.do };
    case 'question':
      if (typeof m.yes === 'boolean') return { do: 'question', yes: m.yes };
      break;
    case 'card':
      // Whether a card exists doesn't depend on the country.
      if (typeof m.card === 'string' && answerOf(COUNTRIES.get('GEO')!, m.card) !== undefined) return { do: 'card', card: m.card };
      break;
    case 'guess':
      if (typeof m.country === 'string' && COUNTRIES.has(m.country)) return { do: 'guess', country: m.country };
      break;
    case 'capital':
      if (m.capital === null || (typeof m.capital === 'string' && m.capital.length <= MAX_CAPITAL)) return { do: 'capital', capital: m.capital };
  }
  throw new HttpError(400, 'bad_move');
}

const bad = (): never => {
  throw new HttpError(400, 'bad_mystery');
};
const isInt = (v: unknown, from: number, to: number): v is number => Number.isInteger(v) && (v as number) >= from && (v as number) <= to;

/** That many countries by chance, none twice. */
function draw(rounds: number): string[] {
  const ids = [...COUNTRIES.keys()];
  const random = crypto.getRandomValues(new Uint32Array(rounds));
  for (let i = 0; i < rounds; i++) {
    const j = i + (random[i] % (ids.length - i));
    [ids[i], ids[j]] = [ids[j], ids[i]];
  }
  return ids.slice(0, rounds);
}

function checkedTeams(raw: unknown): string[] {
  if (!Array.isArray(raw) || raw.length < MIN_TEAMS || raw.length > MAX_TEAMS) bad();
  return (raw as unknown[]).map((t) => {
    const name = typeof t === 'string' ? t.trim() : '';
    if (!name || name.length > MAX_TEAM_NAME) bad();
    return name;
  });
}

function checkedSecrets(raw: unknown): string[] {
  if (!Array.isArray(raw) || raw.length === 0 || raw.length > MAX_ROUNDS || new Set(raw).size !== raw.length) bad();
  if (!(raw as unknown[]).every((c) => typeof c === 'string' && COUNTRIES.has(c))) bad();
  return [...(raw as string[])];
}

/** A game from a backup, in the middle or not. The answers of the cards must be the true ones and the points possible. */
function restored(raw: unknown): MysterySettings {
  const r = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
  const teams = checkedTeams(r.teams);
  const secrets = checkedSecrets(r.secrets);
  const isTeam = (v: unknown): v is number => isInt(v, 0, teams.length - 1);
  const { round, turn, n, scores, phase, foundBy, steps, done } = r;
  if (!isInt(round, 0, secrets.length - 1) || !isTeam(turn) || !isInt(n, 0, Number.MAX_SAFE_INTEGER - 1)) return bad();
  if (!(PHASES as readonly unknown[]).includes(phase) || !(foundBy === null || isTeam(foundBy))) return bad();
  if (typeof r.acted !== 'boolean' || typeof r.capitalFound !== 'boolean' || typeof r.random !== 'boolean') return bad();
  // A round brings 5 points for the country and one for the capital, all to one team.
  const most = 6 * (round + 1);
  if (!Array.isArray(scores) || scores.length !== teams.length || !scores.every((x) => isInt(x, 0, most))) return bad();
  if (scores.reduce((a: number, b: number) => a + b, 0) > most) return bad();
  if (!Array.isArray(done) || done.length > KEPT_MOVES || !done.every((x) => typeof x === 'string' && MOVE_ID.test(x))) return bad();
  if (!Array.isArray(steps)) return bad();
  const secret = COUNTRIES.get(secrets[round])!;
  const cleanSteps = steps.map((x): Step => {
    const { team, kind, what, yes } = (typeof x === 'object' && x !== null ? x : {}) as Record<string, unknown>;
    if (!isTeam(team) || typeof yes !== 'boolean') return bad();
    if (kind === 'question' && what === null) return { team, kind, what, yes };
    if (kind === 'card' && typeof what === 'string' && answerOf(secret, what) === yes) return { team, kind, what, yes };
    if (kind === 'guess' && typeof what === 'string' && COUNTRIES.has(what) && (what === secrets[round]) === yes) return { team, kind, what, yes };
    return bad();
  });
  return {
    teams,
    secrets,
    random: r.random,
    scores: [...scores],
    round,
    turn,
    acted: r.acted,
    phase: phase as Game['phase'],
    steps: cleanSteps,
    foundBy,
    capitalFound: r.capitalFound,
    n,
    done: [...done],
  };
}

export const mystery: GameModule<MysterySettings> = {
  id: 'mystery',
  timed: false,
  answers: 'first',
  /** The teams' names, and either the countries or the number of rounds, for which the server draws them. */
  settings(body) {
    const m = (typeof body.mystery === 'object' && body.mystery !== null ? body.mystery : {}) as Record<string, unknown>;
    const teams = checkedTeams(m.teams);
    if (m.secrets !== undefined) return toStore(newGame(teams, checkedSecrets(m.secrets), false), 0, []);
    if (!isInt(m.rounds, 1, MAX_ROUNDS)) return bad();
    return toStore(newGame(teams, draw(m.rounds), true), 0, []);
  },
  // Named one by one, so nothing new in the settings reaches a phone by itself. The country only once it is found or shown.
  studentView: (s) => ({
    n: s.n,
    teams: s.teams,
    rounds: s.secrets.length,
    round: s.round,
    turn: s.turn,
    acted: s.acted,
    phase: s.phase,
    scores: s.scores,
    steps: s.steps,
    foundBy: s.foundBy,
    capitalFound: s.capitalFound,
    ...(s.phase === 'play' ? {} : { country: s.secrets[s.round] }),
  }),
  // Nothing comes as an answer: the moves have an address of their own.
  validateAnswer: () => {
    throw new HttpError(400, 'bad_game');
  },
  score: () => {
    throw new HttpError(400, 'bad_game');
  },
  feedback: () => ({}),
  restoreSettings: restored,
  // The count of moves goes on, so a phone that hasn't heard of the new game can't move in it.
  reset: (s) => toStore(newGame(s.teams, s.random ? draw(s.secrets.length) : s.secrets, s.random), s.n + 1, []),
};

import { describe, expect, it } from 'vitest';
import rules from '../../test/fixtures/mystery_rules.json';
import { COUNTRIES, act, answerOf, newGame, worth, type Country, type Move } from '../src/games/mystery';

// The same games as test/mystery_test.dart plays: the app on one screen and the server must come to the same result.
const some = new Map<string, Country>(
  rules.countries.map((c) => [c.id, { continents: c.continents, hemispheres: c.hemispheres, capitals: c.capitals.map((x) => x.en), cards: new Map(Object.entries(c.cards)) }]),
);

describe('the shared games', () => {
  for (const game of rules.games) {
    it(game.name, () => {
      let g = newGame(Array.from({ length: game.teams }, (_, i) => `T${i}`), game.secrets, false);
      game.moves.forEach((move, i) => {
        const before = JSON.stringify(g);
        const next = act(g, move.do as Move, some);
        if (next === null) expect(JSON.stringify(g)).toBe(before);
        else g = next;
        const now: Record<string, unknown> = {
          ok: next !== null,
          phase: g.phase,
          round: g.round,
          turn: g.turn,
          acted: g.acted,
          paused: g.paused,
          hints: g.steps.filter((s) => s.kind === 'card').length,
          worth: worth(g),
          scores: g.scores,
          answer: g.steps.at(-1)?.yes ?? null,
        };
        for (const [key, value] of Object.entries(move.then)) {
          expect(Object.keys(now)).toContain(key);
          expect(now[key], `move ${i + 1} ${JSON.stringify(move.do)}: ${key}`).toEqual(value);
        }
      });
    });
  }

  it('a move leaves the game it was made from as it was', () => {
    const g = newGame(['A', 'B'], ['FRA'], false);
    const before = JSON.stringify(g);
    expect(act(g, { do: 'card', card: 'sea' }, some)).not.toBeNull();
    expect(JSON.stringify(g)).toBe(before);
  });
});

describe('the real countries', () => {
  it('each has an answer to every card', () => {
    expect(COUNTRIES.size).toBe(132);
    const cards = ['sea', 'ocean', 'equator', 'mountains', 'desert', 'river', 'tropics', 'georgia', 'neighbours', 'island', 'people', 'seaside', 'million', 'cultural', 'natural'];
    for (const [id, c] of COUNTRIES) {
      expect(c.capitals.length, id).toBeGreaterThan(0);
      for (const card of cards) expect(typeof answerOf(c, card), `${id} ${card}`).toBe('boolean');
      expect(c.cards.size, id).toBe(cards.length);
    }
  });
  it('Georgia is in Europe and in Asia', () => {
    const georgia = COUNTRIES.get('GEO')!;
    expect(['continent:Europe', 'continent:Asia', 'continent:Africa', 'hemisphere:N', 'hemisphere:S', 'cultural'].map((c) => answerOf(georgia, c))).toEqual([true, true, false, true, false, true]);
  });
  it('a card that does not exist has no answer', () => {
    for (const card of ['', 'constructor', 'toString', 'continent', 'continent:Mars', 'hemisphere:X', 'continent:Asia:x', 'sea:N', 'capitals', 'iso']) {
      expect(answerOf(COUNTRIES.get('GEO')!, card), card).toBeUndefined();
    }
  });
});

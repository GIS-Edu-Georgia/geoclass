import { env, exports } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { COUNTRIES } from '../src/games/mystery';
import worker from '../src/index';

const auth = { Authorization: 'Bearer test-teacher-key' };
let moves = 0;
const moveId = () => `move-${String(++moves).padStart(6, '0')}`;

async function call(method: string, path: string, body?: unknown, headers: Record<string, string> = auth) {
  const r = await exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: r.status, body: (await r.json()) as any };
}

const create = (mystery: unknown) => call('POST', 'sessions', { name: 'Test', game: 'mystery', mystery });
let id: string, token: string;
/** What a phone sees. */
const join = async () => (await call('POST', 'join', { token }, {})).body;
const view = async () => (await join()).settings;
/** What is stored, as the teacher gets it. */
const stored = async () => (await call('GET', `sessions/${id}/responses`)).body.session;
const seen = async () => (await stored()).settings.n as number;
/** A phone's move, and the teacher's, as of the newest state unless said otherwise. */
const student = async (team: number, move: unknown, extra: Record<string, unknown> = {}) =>
  call('POST', 'play', { token, team, moveId: moveId(), n: await seen(), move, ...extra }, {});
const teacher = async (move: unknown, extra: Record<string, unknown> = {}) =>
  call('POST', `sessions/${id}/play`, { moveId: moveId(), n: await seen(), move, ...extra });
const status = (to: string) => call('PATCH', `sessions/${id}`, { status: to });

beforeEach(async () => {
  const r = await create({ teams: ['A', 'B', 'C'], secrets: ['FRA', 'PER'] });
  expect(r.status).toBe(201);
  id = r.body.session.id;
  token = r.body.token;
});

describe('making a game', () => {
  it('draws the countries itself, none twice', async () => {
    const r = await create({ teams: ['A', 'B'], rounds: 20 });
    const { secrets } = r.body.session.settings;
    expect(secrets).toHaveLength(20);
    expect(new Set(secrets).size).toBe(20);
    expect(secrets.every((c: string) => COUNTRIES.has(c))).toBe(true);
    const again = (await create({ teams: ['A', 'B'], rounds: 20 })).body.session.settings.secrets;
    expect(again).not.toEqual(secrets);
  });

  it('refuses what the app would not send', async () => {
    const teams = ['A', 'B'];
    for (const bad of [
      undefined,
      null,
      { teams },
      { teams, rounds: 0 },
      { teams, rounds: 21 },
      { teams, rounds: 1.5 },
      { teams, rounds: '3' },
      { teams, secrets: [] },
      { teams, secrets: ['FRA', 'FRA'] },
      { teams, secrets: ['XXX'] },
      { teams, secrets: [1] },
      { teams, secrets: [...COUNTRIES.keys()].slice(0, 21) },
      { teams: ['A'], rounds: 1 },
      { teams: Array(9).fill('A'), rounds: 1 },
      { teams: ['A', ' '], rounds: 1 },
      { teams: ['A', 'x'.repeat(31)], rounds: 1 },
      { teams: ['A', 5], rounds: 1 },
    ]) {
      const r = await create(bad);
      expect([r.status, r.body.error], JSON.stringify(bad)).toEqual([400, 'bad_mystery']);
    }
  });
});

describe('the secret', () => {
  const leaks = (x: unknown) => /FRA|PER|Paris|Lima|secret/.test(JSON.stringify(x));

  it('is never on a phone before the round ends: not in join, not in play, not in a refusal', async () => {
    expect(leaks(await join())).toBe(false);
    const all = [
      await student(0, { do: 'card', card: 'sea' }),
      await student(0, { do: 'card', card: 'ocean' }), // a second card in one turn
      await student(1, { do: 'pass' }), // not its turn
      await student(0, { do: 'guess', country: 'XXX' }),
      await student(0, { do: 'guess', country: 'GEO' }),
      await student(0, { do: 'x' }),
      await student(1, { do: 'pass' }, { n: 0 }),
    ];
    expect(all.map((r) => r.status)).toEqual([200, 409, 409, 400, 200, 400, 409]);
    for (const r of all) expect(leaks(r.body), JSON.stringify(r.body)).toBe(false);
    expect(leaks(await join())).toBe(false);
  });

  it('a phone learns only the answers of the cards opened', async () => {
    const v = await view();
    expect(v.steps).toEqual([]);
    expect(v.rounds).toBe(2);
    await student(0, { do: 'card', card: 'hemisphere:S' });
    expect((await view()).steps).toEqual([{ team: 0, kind: 'card', what: 'hemisphere:S', yes: false }]);
  });

  it('comes out when the round ends, and the next one stays hidden', async () => {
    await teacher({ do: 'end' });
    expect(await view()).toMatchObject({ phase: 'shown', country: 'FRA' });
    expect(JSON.stringify(await join())).not.toContain('PER');
    await teacher({ do: 'next' });
    const v = await view();
    expect(v).toMatchObject({ phase: 'play', round: 1, turn: 1 });
    expect(v.country).toBeUndefined();
    expect(leaks(v)).toBe(false);
  });
});

describe('whose move it is', () => {
  it('only the team whose turn it is', async () => {
    for (const team of [1, 2]) {
      const r = await student(team, { do: 'card', card: 'sea' });
      expect([r.status, r.body.error]).toEqual([409, 'not_your_turn']);
    }
    for (const team of [-1, 3, 0.5, '0', null, undefined]) expect((await student(team as number, { do: 'pass' })).status).toBe(400);
    expect((await view()).n).toBe(0);
    expect((await student(0, { do: 'card', card: 'sea' })).status).toBe(200);
  });

  it('the teacher answers questions and ends rounds, a phone does not', async () => {
    for (const move of [{ do: 'question', yes: true }, { do: 'fix' }, { do: 'end' }, { do: 'next' }, { do: 'pause' }, { do: 'resume' }]) {
      const r = await student(0, move);
      expect([r.status, r.body.error], move.do).toEqual([403, 'forbidden']);
    }
    expect((await teacher({ do: 'question', yes: true })).status).toBe(200);
    expect((await teacher({ do: 'fix' })).body.session.settings.steps).toEqual([{ team: 0, kind: 'question', what: null, yes: false }]);
  });

  it('the teacher can move for the team, and another teacher cannot', async () => {
    expect((await teacher({ do: 'card', card: 'sea' })).status).toBe(200);
    await env.DB.prepare('UPDATE sessions SET teacher_id = ? WHERE id = ?').bind('someone', id).run();
    const other = await call('POST', 'teachers', { name: 'T', amount: 1, unit: 'day' });
    const r = await call('POST', `sessions/${id}/play`, { moveId: moveId(), n: 1, move: { do: 'pass' } }, { Authorization: `Bearer ${other.body.key}` });
    expect(r.status).toBe(404);
  });

  it('a whole round: a clue, a wrong guess, the right one and its capital', async () => {
    await student(0, { do: 'card', card: 'sea' });
    await student(0, { do: 'guess', country: 'GEO' });
    await teacher({ do: 'question', yes: true });
    const right = await student(1, { do: 'guess', country: 'FRA' });
    expect(right.body.settings).toMatchObject({ phase: 'capital', turn: 1, scores: [0, 4, 0], foundBy: 1, country: 'FRA' });
    expect(JSON.stringify(right.body)).not.toContain('Paris');
    expect((await student(1, { do: 'capital', capital: 'Paris' })).body.settings).toMatchObject({ phase: 'shown', scores: [0, 5, 0], capitalFound: true });
  });

  it('refuses nonsense, and changes nothing', async () => {
    for (const move of [null, 'pass', [], {}, { do: 'card' }, { do: 'card', card: 'constructor' }, { do: 'guess', country: 7 }, { do: 'capital' }, { do: 'capital', capital: 'x'.repeat(101) }]) {
      const r = await student(0, move);
      expect([r.status, r.body.error], JSON.stringify(move)).toEqual([400, 'bad_move']);
    }
    expect((await teacher({ do: 'question', yes: 'yes' })).status).toBe(400);
    for (const extra of [{ moveId: 'x' }, { moveId: undefined }]) expect((await student(0, { do: 'pass' }, extra)).body.error).toBe('bad_id');
    for (const n of [undefined, '0', -1, 0.5]) expect((await student(0, { do: 'pass' }, { n })).status).toBe(400);
    expect((await view()).n).toBe(0);
  });

  it('is only for this game, and a wrong code finds nothing', async () => {
    const other = await call('POST', 'sessions', { name: 'T', game: 'travel' });
    const body = { team: 0, moveId: moveId(), n: 0, move: { do: 'pass' } };
    expect((await call('POST', 'play', { ...body, token: other.body.token }, {})).body.error).toBe('bad_game');
    expect((await call('POST', `sessions/${other.body.session.id}/play`, body)).body.error).toBe('bad_game');
    expect((await call('POST', 'play', { ...body, token: 'nope' }, {})).status).toBe(404);
    expect((await call('POST', `sessions/${id}/play`, body, {})).status).toBe(401);
    const answer = { token, submissionId: 'submission-1', participantId: 'participant-1', answer: {}, lat: 0, lon: 0 };
    expect((await call('POST', 'submit', answer, {})).status).toBe(400);
  });
});

describe('moves at the same time and moves sent again', () => {
  it('of many at once only one counts, and the others get the new state', async () => {
    const cards = ['sea', 'ocean', 'island', 'desert', 'people', 'million'];
    const all = await Promise.all(cards.map((card) => call('POST', 'play', { token, team: 0, moveId: moveId(), n: 0, move: { do: 'card', card } }, {})));
    expect(all.filter((r) => r.status === 200)).toHaveLength(1);
    for (const r of all.filter((x) => x.status !== 200)) {
      expect([r.status, r.body.error]).toEqual([409, 'moved_on']);
      expect(r.body.settings).toMatchObject({ n: 1, acted: true });
    }
    expect((await view()).steps).toHaveLength(1);
  });

  it('a pass by the teacher and by the phone at once passes one turn, not two', async () => {
    const pass = { n: 0, move: { do: 'pass' } };
    await Promise.all([
      call('POST', 'play', { token, team: 0, moveId: moveId(), ...pass }, {}),
      call('POST', `sessions/${id}/play`, { moveId: moveId(), ...pass }),
    ]);
    expect(await view()).toMatchObject({ turn: 1, n: 1 });
  });

  it('a change of something else at the same time does not lose the move', async () => {
    const [move] = await Promise.all([student(0, { do: 'card', card: 'sea' }, { n: 0 }), call('PATCH', `sessions/${id}`, { name: 'New' }), call('PATCH', `sessions/${id}`, { name: 'Newer' })]);
    expect(move.status).toBe(200);
  });

  it('a move sent again counts once, also when the game has gone on', async () => {
    await teacher({ do: 'question', yes: true });
    const guess = { token, team: 0, moveId: moveId(), n: 1, move: { do: 'guess', country: 'FRA' } };
    const both = await Promise.all([call('POST', 'play', guess, {}), call('POST', 'play', guess, {})]);
    expect(both.map((r) => r.status)).toEqual([200, 200]);
    expect(both.filter((r) => r.body.duplicate)).toHaveLength(1);
    await student(0, { do: 'capital', capital: null });
    await teacher({ do: 'next' });
    const late = await call('POST', 'play', guess, {});
    expect([late.status, late.body.duplicate]).toEqual([200, true]);
    expect(late.body.settings).toMatchObject({ round: 1, scores: [5, 0, 0] });
  });

  it('keeps the ids of the last moves only, and shows them to no phone', async () => {
    for (let i = 0; i < 45; i++) await teacher({ do: 'pass' });
    expect((await stored()).settings.done).toHaveLength(40);
    expect(JSON.stringify(await join())).not.toContain('move-');
  });
});

describe('a change between the reading and the writing of a move', () => {
  /** A card opened by the first team, with [meanwhile] happening just before each time it is written. */
  async function cardWhile(meanwhile: () => Promise<unknown>) {
    let writes = 0;
    const DB = {
      prepare(sql: string) {
        if (!sql.startsWith('UPDATE sessions SET settings = ?, status')) return env.DB.prepare(sql);
        const run = async (args: unknown[]) => {
          writes++;
          await meanwhile();
          return env.DB.prepare(sql).bind(...args).run();
        };
        return { bind: (...args: unknown[]) => ({ run: () => run(args) }) };
      },
    };
    const body = JSON.stringify({ token, team: 0, moveId: moveId(), n: 0, move: { do: 'card', card: 'sea' } });
    const r = await worker.fetch(new Request('https://geoclass.test/api/play', { method: 'POST', body }), { ...env, DB } as unknown as Env);
    return { status: r.status, body: (await r.json()) as any, writes: () => writes };
  }

  it('another move: that one stays, this one is refused', async () => {
    const r = await cardWhile(() => teacher({ do: 'card', card: 'ocean' }));
    expect([r.status, r.body.error, r.writes()]).toEqual([409, 'moved_on', 1]);
    expect((await view()).steps.map((s: any) => s.what)).toEqual(['ocean']);
  });

  it('a pause: the move is refused and the pause stays', async () => {
    const r = await cardWhile(() => status('paused'));
    expect([r.status, r.body.error]).toEqual([409, 'session_paused']);
    expect((await join()).status).toBe('paused');
  });

  it('something that is not the game: the move is taken at the second try', async () => {
    let first = true;
    const r = await cardWhile(async () => {
      if (first) await call('PATCH', `sessions/${id}`, { name: 'Renamed' });
      first = false;
    });
    expect([r.status, r.writes()]).toEqual([200, 2]);
    expect(await join()).toMatchObject({ name: 'Renamed', settings: { n: 1 } });
  });

  it('gives up if that goes on, and nothing is taken', async () => {
    const r = await cardWhile(() => call('PATCH', `sessions/${id}`, { name: 'Again' }));
    expect([r.status, r.body.error]).toEqual([503, 'busy']);
    expect((await view()).n).toBe(0);
  });
});

describe('pause, close, reset', () => {
  it('a pause is the session\'s own: nobody moves, and then the game goes on', async () => {
    expect((await teacher({ do: 'pause' })).body.session.status).toBe('paused');
    expect((await join()).status).toBe('paused');
    for (const r of [await student(0, { do: 'pass' }), await teacher({ do: 'end' })]) expect([r.status, r.body.error]).toEqual([409, 'session_paused']);
    expect((await teacher({ do: 'resume' })).body.session.status).toBe('open');
    await status('paused');
    expect((await student(0, { do: 'pass' })).status).toBe(409);
    await status('open');
    expect((await student(0, { do: 'pass' }, { n: 0 })).status).toBe(200);
  });

  it('the teacher can pause without having seen the last move', async () => {
    await student(0, { do: 'card', card: 'sea' });
    expect((await teacher({ do: 'pause' }, { n: 0 })).status).toBe(200);
  });

  it('a closed session takes nothing, but still says a stored move is stored', async () => {
    const sent = { token, team: 0, moveId: moveId(), n: 0, move: { do: 'card', card: 'sea' } };
    await call('POST', 'play', sent, {});
    await status('closed');
    expect((await call('POST', 'play', sent, {})).body.duplicate).toBe(true);
    for (const r of [await student(0, { do: 'pass' }), await teacher({ do: 'pass' }), await teacher({ do: 'resume' })]) expect([r.status, r.body.error]).toEqual([409, 'session_closed']);
  });

  it('clearing the answers starts the game again, and old moves are refused', async () => {
    await student(0, { do: 'card', card: 'sea' });
    await student(0, { do: 'pass' });
    expect((await call('DELETE', `sessions/${id}/responses`)).status).toBe(200);
    const v = await view();
    expect(v).toMatchObject({ round: 0, turn: 0, scores: [0, 0, 0], steps: [], phase: 'play' });
    expect(v.resetAt).toBeTypeOf('number');
    expect((await student(0, { do: 'pass' }, { n: 2 })).body.error).toBe('moved_on');
    expect((await stored()).settings.secrets).toEqual(['FRA', 'PER']); // chosen by the teacher, so they stay
  });

  it('with countries drawn by chance, clearing draws others', async () => {
    const r = await create({ teams: ['A', 'B'], rounds: 20 });
    await call('DELETE', `sessions/${r.body.session.id}/responses`);
    const after = (await call('GET', `sessions/${r.body.session.id}/responses`)).body.session.settings.secrets;
    expect(after).toHaveLength(20);
    expect(after).not.toEqual(r.body.session.settings.secrets);
  });
});

describe('backup', () => {
  const saved = async () => (await call('GET', `backup?session=${id}`)).body;
  const restoreAs = async (file: any) => {
    await call('DELETE', `sessions/${id}`);
    return call('POST', 'restore', file);
  };

  it('brings a game back in the middle, and it goes on', async () => {
    await student(0, { do: 'card', card: 'sea' });
    await student(0, { do: 'guess', country: 'GEO' });
    await teacher({ do: 'question', yes: true });
    const before = (await stored()).settings;
    expect((await restoreAs(await saved())).status).toBe(200);
    const after = await stored();
    expect(after.status).toBe('closed');
    expect(after.settings).toEqual(before);
    await status('open');
    expect((await teacher({ do: 'guess', country: 'FRA' })).body.session.settings.scores).toEqual([0, 4, 0]);
  });

  it('refuses a file with an impossible game', async () => {
    await student(0, { do: 'card', card: 'sea' });
    const good = await saved();
    const changes: ((s: any) => void)[] = [
      (s) => (s.scores = [99, 0, 0]),
      (s) => (s.scores = [0, 0]),
      (s) => (s.scores = [-1, 0, 0]),
      (s) => (s.turn = 3),
      (s) => (s.round = 2),
      (s) => (s.phase = 'x'),
      (s) => (s.secrets = ['FRA', 'XXX']),
      (s) => (s.steps = 'x'),
      (s) => (s.steps[0].yes = false), // France has a sea
      (s) => (s.steps[0].what = 'constructor'),
      (s) => (s.steps[0].team = 8),
      (s) => (s.foundBy = 7),
      (s) => (s.n = -1),
      (s) => (s.done = [1]),
      (s) => (s.teams = ['A']),
    ];
    for (const change of changes) {
      const file = structuredClone(good);
      change(file.sessions[0].settings);
      expect((await restoreAs(file)).body.error, String(change)).toBe('bad_backup');
    }
    expect((await restoreAs(good)).status).toBe(200);
  });
});

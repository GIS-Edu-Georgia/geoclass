import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import data from '../../assets/features/ge_peaks.json';
import { mountains as game } from '../src/games/mountains';
import type { GameModule } from '../src/games/types';
import { HttpError } from '../src/validate';

// Stage 5 of the mountains game: more than one try, hints, a time limit, and the teacher's templates.

const mountains = game as unknown as GameModule;
const auth = { Authorization: 'Bearer test-teacher-key' };
const call = (method: string, path: string, body?: unknown, headers: Record<string, string> = auth) =>
  exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

const env = {} as Env;
const nowhere = { lat: 0, lon: 0 };
const peak = (ka: string) => data.features.find((p) => p.name.ka === ka && p.level === 1)!;
const four = ['შხარა', 'მყინვარწვერი', 'დიდი აბული', 'აგეფსთა'].map((n) => peak(n).id);
const match = (more = {}) => ({ mode: 'match', map: 'plain', show: true, drag: true, peaks: four, ...more });
const recall = (more = {}) => ({ mode: 'recall', map: 'plain', show: true, region: null, count: 2, level: 'normal', typos: false, ...more });
const make = (m: unknown) => mountains.settings({ mountains: m }, env) as Record<string, any>;
const at = (ka: string) => ({ lon: peak(ka).at[0], lat: peak(ka).at[1] });
const refused = (fn: () => unknown) => expect(fn).toThrow(HttpError);
const told = async (s: Record<string, any>, raw: unknown, round: number) => {
  const answer = mountains.validateAnswer(raw, s);
  const scored = await mountains.score(s, answer, nowhere, round, env);
  return mountains.feedback(s, { round, score: scored.score, distance_m: null, answer: JSON.stringify(answer) }) as Record<string, any>;
};

describe('rules', () => {
  it('a session without them is as it always was', () => {
    for (const m of [match(), recall()]) {
      const s = make(m);
      for (const k of ['tries', 'hints', 'minutes']) expect(s).not.toHaveProperty(k);
      expect(make({ ...m, tries: 1, hints: 0, minutes: null })).not.toHaveProperty('tries');
    }
  });

  it('the student is told them, and a backup keeps them', () => {
    const rules = { tries: 3, hints: 5, minutes: 10 };
    for (const m of [match(rules), recall(rules)]) {
      const s = make(m);
      expect(mountains.studentView(s, 'x')).toMatchObject(rules);
      expect(mountains.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    }
  });

  it('refuses what makes no sense', () => {
    for (const m of [match, recall]) {
      for (const r of [{ tries: 0 }, { tries: 4 }, { tries: '2' }, { hints: -1 }, { hints: 11 }, { hints: 1.5 }, { minutes: 0 }, { minutes: 61 }, { minutes: 'x' }]) {
        refused(() => make(m(r)));
      }
      // Trying again without knowing what was wrong is guessing.
      refused(() => make(m({ tries: 2, show: false })));
    }
  });
});

describe('more than one try', () => {
  it('names to places: before the last try only which are right, not what is right', async () => {
    const s = make(match({ tries: 3 }));
    const right = s.spots.map((_: unknown, i: number) => s.names.indexOf(i));
    const half = [right[1], right[0], right[2], null];
    expect(await told(s, { pairs: half }, 0)).toEqual({ score: 25, more: true, marks: [false, false, true, null] });
    expect(await told(s, { pairs: half }, 1)).toMatchObject({ more: true });
    expect(await told(s, { pairs: half }, 2)).toEqual({ score: 25, right });
    // Nothing is left to find.
    expect(await told(s, { pairs: right }, 0)).toEqual({ score: 100, right });
    await expect(told(s, { pairs: half }, 3)).rejects.toThrow();
  });

  it('from memory: no name of a summit the student did not write', async () => {
    const s = make(recall({ tries: 2 }));
    const items = [{ ...at('შხარა'), name: 'შხარა' }, { ...at('მყინვარწვერი'), name: 'ევერესტი' }];
    const first = await told(s, { items }, 0);
    expect(first).toMatchObject({ score: 75, more: true });
    expect(first).not.toHaveProperty('others');
    expect(first.items.map((i: any) => [i.name, i.named, i.place])).toEqual([['შხარა', true, 1], ['ევერესტი', false, 1]]);
    expect(JSON.stringify(first)).not.toContain('მყინვარწვერი');
    expect(first.items[1]).not.toHaveProperty('peak');
    const last = await told(s, { items }, 1);
    expect(last.items[1].peak.ka).toBe('მყინვარწვერი');
    expect(last).toHaveProperty('others');
  });

  it('every try is stored under its number, and sent again it stays the first', async () => {
    const created = await call('POST', 'sessions', { name: 'ცდები', game: 'mountains', mountains: match({ tries: 2 }) });
    expect(created.status).toBe(201);
    const { session, token } = (await created.json()) as { session: { settings: Record<string, any> }; token: string };
    const right = session.settings.spots.map((_: unknown, i: number) => session.settings.names.indexOf(i));
    const send = async (id: string, round: number, pairs: unknown) =>
      (await (await call('POST', 'submit', { token, submissionId: id.padEnd(24, 'x'), participantId: 'student-one-aaaaaaaaaaaa', round, answer: { pairs }, lat: 0, lon: 0 }, {})).json()) as Record<string, any>;
    expect(await send('a', 0, [right[0], null, null, null])).toMatchObject({ score: 25, more: true });
    expect(await send('b', 0, right)).toMatchObject({ score: 25, duplicate: true });
    expect(await send('c', 1, right)).toMatchObject({ score: 100, right });
    expect(await send('a', 0, right)).toMatchObject({ score: 25, more: true, duplicate: true });
  });
});

describe('hints', () => {
  it('where each named place is and how high, only when there are hints', () => {
    const view = mountains.studentView(make(match({ hints: 2 })), 'x') as Record<string, any>;
    const shkhara = view.names.find((n: { ka: string }) => n.ka === 'შხარა');
    expect(shkhara.hint).toEqual({ regions: peak('შხარა').regions, metres: Math.round(peak('შხარა').elevationM) });
    expect((mountains.studentView(make(match()), 'x') as any).names[0]).not.toHaveProperty('hint');
  });

  it('how many were used is kept, never more than allowed', () => {
    const s = make(match({ hints: 2 }));
    expect(mountains.validateAnswer({ pairs: [0, 1, 2, 3], hints: 2 }, s)).toEqual({ pairs: [0, 1, 2, 3], hints: 2 });
    expect(mountains.validateAnswer({ pairs: [0, 1, 2, 3], hints: 0 }, s)).toEqual({ pairs: [0, 1, 2, 3] });
    for (const hints of [3, -1, 'x', 1.5]) refused(() => mountains.validateAnswer({ pairs: [0, 1, 2, 3], hints }, s));
    refused(() => mountains.validateAnswer({ pairs: [0, 1, 2, 3], hints: 1 }, make(match())));
    const r = make(recall({ hints: 1 }));
    expect(mountains.validateAnswer({ items: [{ ...at('შხარა'), name: 'შხარა' }], hints: 1 }, r)).toMatchObject({ hints: 1 });
  });
});

describe('templates', () => {
  const save = (m: unknown, name = 'სვანეთი') => call('POST', 'templates', { game: 'mountains', name, data: m });

  it('kept with the rules and with what the list was chosen from, changed, and deleted', async () => {
    const m = match({ tries: 2, hints: 3, minutes: 15, region: null, what: ['peaks'], pool: 2 });
    const res = await save(m);
    expect(res.status).toBe(201);
    const { template } = (await res.json()) as { template: { id: string; data: Record<string, any> } };
    expect(template.data).toEqual(m);
    // A template is what a session is made from.
    expect((await call('POST', 'sessions', { name: 'შაბლონიდან', game: 'mountains', mountains: template.data })).status).toBe(201);
    const memory = recall({ what: ['glaciers', 'ranges'], draw: true, level: 'hard' });
    const changed = await call('PATCH', `templates/${template.id}`, { name: 'ახალი', data: memory });
    expect(((await changed.json()) as any).template).toMatchObject({ name: 'ახალი', data: memory });
    const list = (await (await call('GET', 'templates?game=mountains')).json()) as { templates: { id: string; name: string }[] };
    expect(list.templates.filter((t) => t.id === template.id)).toMatchObject([{ name: 'ახალი' }]);
    expect((await call('DELETE', `templates/${template.id}`)).status).toBe(200);
    expect((await call('GET', `templates/${template.id}`)).status).toBe(404);
  });

  it('refuses what no session could be made from', async () => {
    for (const m of [undefined, {}, match({ peaks: ['osm-1', 'x', 'y'] }), recall({ level: 'known' }), match({ region: 'atlantis' }), match({ pool: 9 }), match({ what: ['rivers'] })]) {
      expect((await save(m)).status, JSON.stringify(m)).toBe(400);
    }
  });
});

import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import data from '../../assets/features/ge_peaks.json';
import { mountains as game, placeShare } from '../src/games/mountains';
import type { GameModule } from '../src/games/types';
import { nameKey, romanised, sameButOneLetter } from '../src/games/feature_names';
import { distanceM, HttpError } from '../src/validate';

const mountains = game as unknown as GameModule;
const auth = { Authorization: 'Bearer test-teacher-key' };
function call(method: string, path: string, body?: unknown, headers: Record<string, string> = auth) {
  return exports.default.fetch(`https://geoclass.test/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

const env = {} as Env;
const nowhere = { lat: 0, lon: 0 };
const peak = (ka: string) => data.features.find((p) => p.name.ka === ka && p.level === 1)!;
const four = ['შხარა', 'მყინვარწვერი', 'დიდი აბული', 'აგეფსთა'].map((n) => peak(n).id);
const match = (more = {}) => ({ mode: 'match', map: 'plain', show: true, drag: true, peaks: four, ...more });
const recall = (more = {}) => ({ mode: 'recall', map: 'plain', show: true, region: null, count: 2, level: 'normal', typos: false, ...more });
const make = (m: unknown) => mountains.settings({ mountains: m }, env) as Record<string, any>;
const grade = async (s: Record<string, any>, raw: unknown) => {
  const answer = mountains.validateAnswer(raw, s) as Record<string, any>;
  return { answer, ...(await mountains.score(s, answer, nowhere, 0, env)) };
};
const at = (ka: string, north = 0) => ({ lon: peak(ka).at[0], lat: peak(ka).at[1] + north / 111.2 });

function refused(fn: () => unknown) {
  try {
    fn();
  } catch (e) {
    expect(e).toBeInstanceOf(HttpError);
    expect((e as HttpError).status).toBe(400);
    return;
  }
  throw new Error('not refused');
}

describe('names of mountains', () => {
  it('case, spaces, signs and the word "mount" do not matter', () => {
    for (const n of ['თეთნულდი', ' თეთნულდი ', 'მთა თეთნულდი', 'თეთნულდის მთა'.replace('ს მთა', ' მთა'), 'მ. თეთნულდი', '„თეთნულდი“']) {
      expect(nameKey(n)).toBe('თეთნულდი');
    }
    expect(nameKey('Mount TETNULDI')).toBe('tetnuldi');
    expect(nameKey('მთა')).toBe('მთა');
    expect(nameKey(' ... ')).toBe('');
  });
  it('Georgian in Latin letters follows the national system, without the apostrophes', () => {
    expect(romanised('მყინვარწვერი')).toBe('mqinvartsveri');
    expect(romanised('ჭაუხი')).toBe('chaukhi');
    expect(romanised('ღაჟი')).toBe('ghazhi');
  });
  it('one letter wrong, missing or too many, in names of five letters or more', () => {
    expect(sameButOneLetter('აილამა', 'აილმა')).toBe(true);
    expect(sameButOneLetter('აილამა', 'აილამმა')).toBe(true);
    expect(sameButOneLetter('აილამა', 'აელამა')).toBe(true);
    expect(sameButOneLetter('აილამა', 'ელამა')).toBe(false);
    expect(sameButOneLetter('ცივი', 'ცევი')).toBe(false);
  });
});

describe('how near is near', () => {
  it('full up to the near limit, nothing from the far one, evenly between', () => {
    expect(placeShare(0, 'normal')).toBe(1);
    expect(placeShare(2000, 'normal')).toBe(1);
    expect(placeShare(8500, 'normal')).toBeCloseTo(0.5);
    expect(placeShare(15000, 'normal')).toBe(0);
    expect(placeShare(4000, 'easy')).toBe(1);
    expect(placeShare(9000, 'hard')).toBe(0);
  });
});

describe('match: names to places', () => {
  it('the student gets places from west to east and the names, not which is which', () => {
    const s = make(match());
    const view = mountains.studentView(s, 'x') as Record<string, any>;
    expect(view.spots).toHaveLength(4);
    expect(view.spots.map((p: number[]) => p[0])).toEqual([...view.spots.map((p: number[]) => p[0])].sort((a, b) => a - b));
    expect(view.names.map((n: { ka: string }) => n.ka).sort()).toEqual(['აგეფსთა', 'დიდი აბული', 'მყინვარწვერი', 'შხარა']);
    expect(Object.keys(view).sort()).toEqual(['drag', 'map', 'mode', 'names', 'show', 'spots']);
    expect(JSON.stringify(view)).not.toContain('osm-');
    expect(Object.keys(view.names[0]).sort()).toEqual(['en', 'ka']);
  });

  it('a share of the points for each right name; the right ones come back only when the teacher lets them', async () => {
    const s = make(match());
    const right = s.spots.map((_: unknown, i: number) => s.names.indexOf(i));
    expect((await grade(s, { pairs: right })).score).toBe(100);
    const one = [right[0], null, null, null];
    expect((await grade(s, { pairs: one })).score).toBe(25);
    const swapped = [right[1], right[0], right[2], right[3]];
    expect((await grade(s, { pairs: swapped })).score).toBe(50);
    expect(mountains.feedback(s, { round: 0, score: 50, distance_m: null })).toEqual({ score: 50, right });
    expect(mountains.feedback({ ...s, show: false }, { round: 0, score: 50, distance_m: null })).toEqual({ stored: true });
  });

  it('refuses bad settings and answers', async () => {
    for (const bad of [{ peaks: four.slice(0, 2) }, { peaks: [...four, four[0]] }, { peaks: [...four, 'osm-1'] }, { map: 'google' }, { mode: 'draw' }, { show: 1 }, { drag: 'yes' }, { peaks: 'all' }]) {
      refused(() => make(match(bad)));
    }
    refused(() => make(undefined));
    const s = make(match());
    for (const pairs of [[0, 1, 2], [0, 0, 1, 2], [0, 1, 2, 4], [null, null, null, null], 'x', [0, 1, 2, 0.5]]) {
      refused(() => mountains.validateAnswer({ pairs }, s));
    }
    await expect(async () => mountains.score(s, { pairs: [0, 1, 2, 3] }, nowhere, 1, env)).rejects.toThrow();
  });
});

describe('recall: show and name', () => {
  it('half for the name, half for the place', async () => {
    const s = make(recall());
    const best = await grade(s, { items: [{ ...at('შხარა'), name: 'შხარა' }, { ...at('მყინვარწვერი'), name: 'Kazbegi' }] });
    expect(best.score).toBe(100);
    const far = await grade(s, { items: [{ ...at('შხარა', 40), name: 'შხარა' }] });
    expect(far.score).toBe(25);
    expect(far.answer.items[0]).toMatchObject({ named: true, place: 0, peak: { ka: 'შხარა' } });
    const near = await grade(s, { items: [{ ...at('შხარა', 8.5), name: 'შხარა' }] });
    expect(near.answer.items[0].place).toBeCloseTo(0.5, 1);
  });

  it('a wrong name keeps the points of the place, if a well-known summit is there', async () => {
    const s = make(recall());
    const r = await grade(s, { items: [{ ...at('შხარა'), name: 'ევერესტი' }] });
    expect(r.score).toBe(25);
    expect(r.answer.items[0]).toMatchObject({ named: false, place: 1, why: 'unknown', peak: { ka: 'შხარა' } });
    // Not at a summit few know: there are so many that any click would be near one.
    const away = (p: { at: number[] }) => Math.min(...data.features.filter((q) => q.level === 1).map((q) => distanceM(p.at[1], p.at[0], q.at[1], q.at[0])));
    const lone = data.features.find((p) => p.level === 3 && away(p) > 20000)!;
    const none = await grade(s, { items: [{ lat: lone.at[1], lon: lone.at[0], name: 'ევერესტი' }] });
    expect(none.score).toBe(0);
    expect(none.answer.items[0].peak).toBeUndefined();
    // The summit named later is not taken by a wrong name before it, nor counted twice.
    const both = await grade(s, { items: [{ ...at('შხარა'), name: 'ევერესტი' }, { ...at('შხარა'), name: 'შხარა' }] });
    expect(both.answer.items[1]).toMatchObject({ named: true, place: 1 });
    expect(both.answer.items[0].peak?.ka).not.toBe('შხარა');
  });

  it('the same summit counts once, under any of its names', async () => {
    const r = await grade(make(recall()), { items: [{ ...at('მყინვარწვერი'), name: 'მყინვარწვერი' }, { ...at('მყინვარწვერი'), name: 'ყაზბეგი' }] });
    expect(r.score).toBe(50);
    expect(r.answer.items[1].why).toBe('repeat');
  });

  it('of two summits with one name, the nearer to the point', async () => {
    const all = data.features.filter((p) => p.name.ka === 'ჭანჭახი');
    expect(all.length).toBeGreaterThan(1);
    for (const p of all) {
      const r = await grade(make(recall()), { items: [{ lat: p.at[1], lon: p.at[0], name: 'ჭანჭახი' }] });
      expect(r.answer.items[0].peak.id).toBe(p.id);
    }
  });

  it('a wrong letter passes only when the teacher allows it', async () => {
    const items = [{ ...at('თეთნულდი'), name: 'თეტნულდი' }];
    expect((await grade(make(recall()), { items })).score).toBe(25);
    expect((await grade(make(recall({ typos: true })), { items })).score).toBe(50);
  });

  it('only the chosen region counts', async () => {
    const s = make(recall({ region: 'ge_abkhazia' }));
    expect((await grade(s, { items: [{ ...at('აგეფსთა'), name: 'აგეფსთა' }] })).score).toBe(50);
    expect((await grade(s, { items: [{ ...at('შხარა'), name: 'შხარა' }] })).score).toBe(0);
    refused(() => make(recall({ region: 'ge_abkhazia', count: 20 })));
  });

  it('what the phone says about its own answer is not kept', () => {
    const s = make(recall());
    const a = mountains.validateAnswer({ items: [{ lat: 42.2, lon: 41.8, name: 'არა', named: true, place: 1, peak: { ka: 'შხარა' } }] }, s) as any;
    expect(a.items[0].named).toBe(false);
    expect(a.items[0].peak).toBeUndefined();
  });

  it('the result: each answer, and well-known summits left out; nothing when the teacher keeps it', async () => {
    const s = make(recall());
    const { answer, score } = await grade(s, { items: [{ ...at('შხარა'), name: 'შხარა' }] });
    const row = { round: 0, score, distance_m: null, answer: JSON.stringify(answer) };
    const back = mountains.feedback(s, row) as any;
    expect(back.score).toBe(50);
    expect(back.items).toHaveLength(1);
    expect(back.others.map((p: any) => p.ka)).not.toContain('შხარა');
    expect(back.others.length).toBeGreaterThan(5);
    expect(mountains.feedback({ ...s, show: false }, row)).toEqual({ stored: true });
  });

  it('refuses bad settings and answers', () => {
    for (const bad of [{ region: 'ge_x' }, { count: 0 }, { count: 21 }, { level: 'x' }, { typos: 1 }]) refused(() => make(recall(bad)));
    const s = make(recall());
    const ok = { lat: 42, lon: 43, name: 'x' };
    for (const items of [[], [ok, ok, ok], [{ ...ok, lat: 91 }], [{ ...ok, name: '' }], [{ ...ok, name: 'x'.repeat(61) }], [null], 'x']) {
      refused(() => mountains.validateAnswer({ items }, s));
    }
  });
});

describe('through the server', () => {
  it('create, join, answer once, restore from a backup', async () => {
    const made = await call('POST', 'sessions', { name: 'მთები', game: 'mountains', mountains: recall() });
    expect(made.status).toBe(201);
    const { session, token } = (await made.json()) as any;
    const joined = (await (await call('POST', 'join', { token }, {})).json()) as any;
    expect(joined.settings).toMatchObject({ mode: 'recall', count: 2 });
    const send = (id: string, name: string) =>
      call('POST', 'submit', { token, submissionId: id, participantId: 'student-0001-0001', round: 0, lat: 0, lon: 0, answer: { items: [{ ...at('შხარა'), name }] } }, {});
    const first = (await (await send('sub-0001-0001-0001', 'შხარა')).json()) as any;
    expect(first).toMatchObject({ score: 50, items: [{ named: true }] });
    // The same one again, and a second try: both get the first one's result.
    for (const again of [await send('sub-0001-0001-0001', 'შხარა'), await send('sub-0001-0001-0002', 'უშბა')]) {
      const back = (await again.json()) as any;
      expect(back.score).toBe(50);
      expect(back.items[0].name).toBe('შხარა');
    }
    const backup = (await (await call('GET', `backup?session=${session.id}`)).json()) as any;
    await call('DELETE', `sessions/${session.id}`);
    const restored = await call('POST', 'restore', backup);
    expect(restored.status).toBe(200);
    const rows = (await (await call('GET', `sessions/${session.id}/responses`)).json()) as any;
    expect(rows.responses[0]).toMatchObject({ score: 50 });
    expect(rows.session.settings).toMatchObject({ mode: 'recall', count: 2 });
  });

  it('a matching session survives a backup too', () => {
    const s = make(match());
    expect(mountains.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    refused(() => mountains.restoreSettings({ ...s, names: [0, 0, 1, 2] }));
    refused(() => mountains.restoreSettings({ ...s, spots: [{ id: 'x' }] }));
  });
});

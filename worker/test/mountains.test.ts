import { exports } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import glacierNames from '../../assets/features/ge_glacier_names.json';
import glacierData from '../../assets/features/ge_glaciers.json';
import data from '../../assets/features/ge_peaks.json';
import rangeData from '../../assets/features/ge_ranges.json';
import drawnRanges from '../../assets/features/ge_ranges_drawn.json';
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
    expect(nameKey('რაჭის ქედი')).toBe(nameKey('რაჭის'));
    expect(nameKey('Racha Range')).toBe('racha');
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

describe('glaciers', () => {
  const names = glacierNames.names as Record<string, { ka: string; en?: string }>;
  const glacier = (ka: string) => glacierData.features.find((g) => names[g.id].ka === ka)!;
  const on = (ka: string) => ({ lon: glacier(ka).at[0], lat: glacier(ka).at[1] });
  const ring = (ka: string, w = 1) => {
    // The biggest part, squeezed towards its west side.
    const r = glacier(ka).rings[0] as [number, number][], west = Math.min(...r.map((p) => p[0]));
    const all = r.map(([x, y]) => [west + (x - west) * w, y] as [number, number]);
    return all.filter((_, i) => i % Math.ceil(all.length / 30) === 0);
  };
  const ice = (more = {}) => recall({ what: ['glaciers'], draw: false, ...more });
  const big = 'ადიშის მყინვარი', small = 'უშბის მყინვარი';

  it('the test glaciers are one big and one small', () => {
    expect(glacier(big).areaKm2).toBeGreaterThan(5);
    expect(glacier(small).areaKm2).toBeLessThan(5);
  });

  it('names to places: the outlines go with their year and number, without a name', async () => {
    const s = make(match({ peaks: [...four, glacier(big).id, glacier(small).id] }));
    const view = mountains.studentView(s, 'x') as Record<string, any>;
    expect(view.areas).toHaveLength(2);
    for (const a of view.areas) {
      expect(Object.keys(a).sort()).toEqual(['i', 'rings', 'year']);
      expect(['2020', '2019–2020']).toContain(a.year);
      expect([glacier(big), glacier(small)].map((g) => g.at)).toContainEqual(view.spots[a.i]);
    }
    expect(JSON.stringify(view)).not.toContain('gl-');
    const right = s.spots.map((_: unknown, i: number) => s.names.indexOf(i));
    expect((await grade(s, { pairs: right })).score).toBe(100);
    expect(mountains.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    // An outline without its year is not restored.
    const bare = s.spots.map(({ year, ...rest }: Record<string, unknown>) => rest);
    refused(() => mountains.restoreSettings({ ...s, spots: bare }));
  });

  it('a session made before there were glaciers stays as it was', () => {
    const s = make(recall());
    expect(s).not.toHaveProperty('what');
    expect(mountains.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    expect(mountains.studentView(make(match()), 'x')).not.toHaveProperty('areas');
  });

  it('anywhere on the glacier is right, under any of its names', async () => {
    const s = make(ice());
    const edge = { lon: glacier(big).rings[0][0][0], lat: glacier(big).rings[0][0][1] };
    for (const name of ['ადიშის მყინვარი', 'ადიში', 'მყინვარი ადიში', 'Adishi Glacier', 'adishi']) {
      const r = await grade(s, { items: [{ ...edge, name }] });
      expect(r.answer.items[0]).toMatchObject({ named: true, place: 1, kind: 'glacier', peak: { ka: big, year: '2020' } });
      expect(r.score).toBe(50);
    }
    const far = await grade(s, { items: [{ ...on(big), lat: on(big).lat - 1, name: 'ადიში' }] });
    expect(far.answer.items[0]).toMatchObject({ named: true, place: 0 });
  });

  it('a glacier is not a mountain of the same name', async () => {
    const both = make(ice({ what: ['glaciers', 'peaks'] }));
    const r = await grade(both, { items: [{ ...on('უშბის მყინვარი'), name: 'უშბა', kind: 'glacier' }, { ...at('სამხრეთ უშბა'), name: 'უშბა' }] });
    expect(r.score).toBe(100);
    expect(r.answer.items.map((i: any) => i.peak.ka)).toEqual(['უშბის მყინვარი', 'სამხრეთ უშბა']);
    const asPeak = await grade(both, { items: [{ ...on('დევდარაკის მყინვარი'), name: 'დევდარაკი' }] });
    expect(asPeak.answer.items[0].named).toBe(false);
    // In a session of mountains only, the phone can't bring glaciers in.
    const peaksOnly = await grade(make(recall()), { items: [{ ...on('დევდარაკის მყინვარი'), name: 'დევდარაკი', kind: 'glacier' }] });
    expect(peaksOnly.answer.items[0].named).toBe(false);
    expect(peaksOnly.answer.items[0]).not.toHaveProperty('kind');
  });

  it('a big one is drawn too, for half of the points for the place', async () => {
    const s = make(ice({ count: 1, draw: true }));
    const item = { ...on(big), name: big };
    expect((await grade(s, { items: [item] })).score).toBe(75);
    const good = await grade(s, { items: [{ ...item, outline: ring(big) }] });
    expect(good.score).toBe(100);
    expect(good.answer.items[0].drawn).toBe(1);
    const thin = await grade(s, { items: [{ ...item, outline: ring(big, 0.6) }] });
    expect(thin.score).toBeGreaterThan(75);
    expect(thin.score).toBeLessThan(100);
  });

  it('a small one needs no outline, and without the teacher\'s wish nothing is drawn', async () => {
    const drawn = await grade(make(ice({ count: 1, draw: true })), { items: [{ ...on(small), name: small }] });
    expect(drawn.score).toBe(100);
    expect(drawn.answer.items[0]).not.toHaveProperty('drawn');
    const off = await grade(make(ice({ count: 1 })), { items: [{ ...on(big), name: big, outline: ring(big) }] });
    expect(off.score).toBe(100);
    expect(off.answer.items[0]).not.toHaveProperty('outline');
  });

  it('refuses bad settings, outlines and more points than a message holds', () => {
    for (const bad of [{ what: 'glaciers' }, { what: [] }, { what: ['rivers'] }, { what: ['peaks', 'peaks'] }, { draw: 1 }, { what: ['peaks'], draw: true }, { region: 'ge_adjara', count: 1 }]) refused(() => make(ice(bad)));
    const s = make(ice({ count: 10, draw: true }));
    const item = { ...on(big), name: big };
    const long = Array.from({ length: 31 }, (_, i) => [43 + i / 100, 43]);
    for (const outline of [[], [[43, 43], [43, 44]], long, 'x', [[43, 43], [43, 44], [43]], [[43, 43], [43, 44], [43, 91]]]) {
      refused(() => mountains.validateAnswer({ items: [{ ...item, outline }] }, s));
    }
    refused(() => mountains.validateAnswer({ items: Array(8).fill({ ...item, outline: long.slice(0, 30) }) }, s));
  });

  it('the fullest answer fits into a submission', () => {
    const outline = Array.from({ length: 20 }, () => [43.12345, 43.12345]);
    const items = Array(10).fill({ lat: 43.123456789012345, lon: 43.123456789012345, name: 'ა'.repeat(60), kind: 'glacier', outline });
    const body = { token: 'x'.repeat(40), submissionId: 'x'.repeat(40), participantId: 'x'.repeat(40), round: 0, lat: 0, lon: 0, answer: { items } };
    expect(JSON.stringify(body).length).toBeLessThan(8 * 1024);
  });
});

describe('ranges', () => {
  const range = (ka: string) => rangeData.features.find((r) => r.name.ka === ka)!;
  const on = (ka: string) => ({ lon: range(ka).at[0], lat: range(ka).at[1] });
  const lines = (more = {}) => recall({ what: ['ranges'], draw: false, count: 1, ...more });
  const main = 'კავკასიონის მთავარი ქედი', racha = 'რაჭის ქედი', small = 'ზურულდი ქედი';
  /** [most] points along the longest part, as a careful student would tap them. */
  const traced = (ka: string, most = 30) => {
    const part = [...range(ka).lines].sort((a, b) => b.length - a.length)[0];
    return Array.from({ length: most }, (_, i) => part[Math.round((i * (part.length - 1)) / (most - 1))]);
  };

  it('names to places: the phone gets the lines by number, without the names', async () => {
    const s = make(match({ peaks: [four[0], range(main).id, range(racha).id, range(small).id] }));
    const view = mountains.studentView(s, 'x') as Record<string, any>;
    expect(view.ridges).toHaveLength(3);
    for (const r of view.ridges) {
      expect(Object.keys(r).sort()).toEqual(['i', 'lines']);
      expect(rangeData.features.map((f) => f.at)).toContainEqual(view.spots[r.i]);
    }
    expect(view).not.toHaveProperty('areas');
    expect(JSON.stringify(view)).not.toContain('rg-');
    const right = await grade(s, { pairs: s.spots.map((_: unknown, i: number) => s.names.indexOf(i)) });
    expect(right.score).toBe(100);
    expect(mountains.restoreSettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
    refused(() => mountains.restoreSettings({ ...s, spots: s.spots.map((p: object) => ({ ...p, lines: [[[43, 42]]] })) }));
  });
  it('anywhere along the range is right, under any of its names', async () => {
    const s = make(lines());
    const end = { lon: range(main).lines[0][0][0], lat: range(main).lines[0][0][1] };
    for (const name of [main, 'კავკასიონის მთავარი', 'კავკასიონი', 'Main Caucasus Range']) {
      const r = await grade(s, { items: [{ ...end, name }] });
      expect(r.score, name).toBe(100);
      expect(r.answer.items[0]).toMatchObject({ kind: 'range', peak: { ka: main, kind: 'range' } });
    }
    expect((await grade(s, { items: [{ ...on(racha), name: 'სვანეთის ქედი' }] })).score).toBeLessThan(51);
  });
  it('those drawn for GeoClass too, wherever the line runs and in either language', async () => {
    const s = make(lines({ draw: true }));
    for (const r of drawnRanges.features) {
      const [line] = r.lines;
      const outline = Array.from({ length: 30 }, (_, i) => line[Math.round((i * (line.length - 1)) / 29)]);
      for (const name of [r.name.ka, r.name.en, ...r.also]) {
        const done = await grade(s, { items: [{ lon: line[0][0], lat: line[0][1], name, outline }] });
        expect(done.score, name).toBeGreaterThanOrEqual(95);
        expect(done.answer.items[0].peak.ka, name).toBe(r.name.ka);
      }
    }
  });
  it('all three kinds together are told apart', async () => {
    const s = make(lines({ what: ['ranges', 'glaciers', 'peaks'], count: 2 }));
    expect(s.what).toEqual(['peaks', 'glaciers', 'ranges']);
    const r = await grade(s, { items: [{ ...on(racha), name: 'რაჭის ქედი', kind: 'range' }, { ...at('შხარა'), name: 'შხარა' }] });
    expect(r.score).toBe(100);
    const asPeak = await grade(s, { items: [{ ...on(racha), name: 'რაჭის ქედი' }] });
    expect(asPeak.answer.items[0]).toMatchObject({ named: false });
  });
  it('a long one is drawn too, for half of the points for the place', async () => {
    const s = make(lines({ draw: true }));
    for (const ka of ['სვანეთის ქედი', 'ლეჩხუმის ქედი', main]) {
      const good = await grade(s, { items: [{ ...on(ka), name: ka, outline: traced(ka) }] });
      expect(good.score, ka).toBeGreaterThanOrEqual(90);
      expect(good.answer.items[0].drawn).toBeGreaterThan(0.6);
    }
    expect((await grade(s, { items: [{ ...on(main), name: main }] })).score).toBe(75);
    // A short one needs no line.
    const short = await grade(s, { items: [{ ...on(small), name: small }] });
    expect(short.score).toBe(100);
    expect(short.answer.items[0]).not.toHaveProperty('drawn');
    // Two points are a line, one is not.
    await grade(s, { items: [{ ...on(racha), name: racha, outline: traced(racha, 2) }] });
    refused(() => mountains.validateAnswer({ items: [{ ...on(racha), name: racha, outline: [[43, 42]] }] }, s));
  });
});

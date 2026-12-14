// Builds the presentation files of the travel assignment, in Georgian and English:
//   assets/presentation/template_<ka|en>.pptx      the fillable template; the app puts the questions in
//                                                  (lib/travel/template.dart) where {{…}} stands here
//   web/presentation/GeoClass_Example_<KA|EN>.pptx the filled example about Lisbon
//
//   node build.js <inputs>      <inputs> holds maps/ (from maps.py) and crop/ (photos, see README.md)
//
// Needs pptxgenjs, which is not part of the app: NODE_PATH=<somewhere>/node_modules
const fs = require('fs');
const path = require('path');
const PptxGenJS = require('pptxgenjs');
const JSZip = require('jszip');
const text = require('./text.js');

const root = path.join(__dirname, '..', '..');
const inputs = process.argv[2];
const img = (p) => path.join(inputs, p);

const COLORS = {
  dk1: '12312D', lt1: 'FFFFFF', dk2: '0B3B36', lt2: 'EDF5F3', accent1: '00796B', accent2: 'D9481F',
  accent3: '8CCBBF', accent4: 'F2B134', accent5: '3F7D88', accent6: '4A5F5B', hlink: '00796B', folHlink: '4A5F5B',
};
// Georgian: Google Slides has Noto Sans Georgian; a computer without it shows its own Georgian font (Sylfaen).
const FONT = { ka: 'Noto Sans Georgian', en: 'Arial' };
// Some copies of Noto Sans Georgian have Georgian letters only, so digits and Latin letters name Noto Sans.
const LATIN = 'Noto Sans';

/** Splits each run of text into Georgian and other parts, each with its own font. lib/travel/template.dart does the same. */
function splitFonts(xml) {
  return xml.replace(/<a:r>(<a:rPr[^>]*?(?:\/>|>[\s\S]*?<\/a:rPr>))<a:t>([^<]*)<\/a:t><\/a:r>/g, (run, pr, words) => {
    if (words.includes('{{')) return run; // the app fills and splits these
    const parts = words.match(/[\u10A0-\u10FF](?:[\u10A0-\u10FF]|[ ,.:;!?()„“–-]+(?=[\u10A0-\u10FF]))*|(?:(?![\u10A0-\u10FF])(?:&[^;]+;|.))+/gsu) || [];
    return parts.map((p) => {
      if (/[\u10A0-\u10FF]/.test(p)) return `<a:r>${pr}<a:t>${p}</a:t></a:r>`;
      const font = `<a:latin typeface="${LATIN}"/>`;
      // <a:latin> goes before <a:ea>, <a:cs> and the links, after the fill.
      const own = pr.endsWith('/>') && !pr.includes('</a:rPr>') ? pr.slice(0, -2) + `>${font}</a:rPr>`
        : /<a:latin[^>]*\/>/.test(pr) ? pr.replace(/<a:latin[^>]*\/>/, font)
        : pr.replace(/(?=<a:ea |<a:cs |<a:hlinkClick|<\/a:rPr>)/, font);
      return `<a:r>${own}<a:t>${p}</a:t></a:r>`;
    }).join('');
  });
}

async function finish(pres, file, lang) {
  const zip = await JSZip.loadAsync(await pres.write({ outputType: 'nodebuffer' }));
  const scheme = Object.entries(COLORS).map(([k, v]) => `<a:${k}><a:srgbClr val="${v}"/></a:${k}>`).join('');
  for (const name of Object.keys(zip.files).filter((n) => /theme\/theme\d+\.xml$/.test(n))) {
    let xml = await zip.file(name).async('string');
    xml = xml.replace(/<a:clrScheme name="[^"]*">[\s\S]*?<\/a:clrScheme>/, `<a:clrScheme name="GeoClass">${scheme}</a:clrScheme>`);
    xml = xml.replace(/<a:font script="Geor"[^>]*\/>/g, '');
    xml = xml.replace(/<\/a:(major|minor)Font>/g, '<a:font script="Geor" typeface="Sylfaen"/></a:$1Font>');
    zip.file(name, xml);
  }
  // The language of the text, so the spelling check doesn't underline every Georgian word.
  for (const name of Object.keys(zip.files).filter((n) => /^ppt\/(slides|slideLayouts|notesSlides)\/[^/]+\.xml$/.test(n))) {
    const xml = (await zip.file(name).async('string')).replace(/lang="en-US"/g, `lang="${lang === 'ka' ? 'ka-GE' : 'en-GB'}"`);
    zip.file(name, lang === 'ka' ? splitFonts(xml) : xml);
  }
  // The list of slide titles in the properties: the app changes the slides, and PowerPoint writes its own list.
  const app = await zip.file('docProps/app.xml').async('string');
  zip.file('docProps/app.xml', app.replace(/<(HeadingPairs|TitlesOfParts)>[\s\S]*?<\/\1>|<(Slides|Notes)>\d+<\/\2>/g, ''));
  for (const name of Object.keys(zip.files)) if (zip.files[name].dir) delete zip.files[name]; // some cloud services refuse them
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, await zip.generateAsync({ type: 'nodebuffer', compression: 'DEFLATE', compressionOptions: { level: 9 } }));
  console.log(path.relative(root, file), Math.round(fs.statSync(file).size / 1024), 'KB');
}

function deck(lang, title, filled) {
  const pres = new PptxGenJS();
  pres.layout = 'LAYOUT_WIDE';
  pres.title = title;
  pres.author = 'GeoClass';
  pres.company = 'GeoClass';
  pres.theme = { headFontFace: FONT[lang], bodyFontFace: FONT[lang] };
  const C = pres.SchemeColor;
  const t = text[lang];
  const number = { fontFace: lang === 'ka' ? LATIN : FONT.en, x: 12.13, y: 6.98, w: 0.5, h: 0.3, fontSize: 11, color: C.accent6, align: 'right' };
  const ph = (name, type, o, words = '') => ({ placeholder: { options: { name, type, margin: 0, ...o }, text: words } });
  const title24 = { x: 1.55, y: 0.45, w: 11.08, h: 1.15, fontSize: 24, bold: true, color: C.text2, align: 'left', valign: 'middle', fit: 'shrink' };
  const footer = { text: { text: t.footer, options: { x: 0.7, y: 6.98, w: 8, h: 0.3, margin: 0, fontSize: 11, color: C.accent6 } } };

  const dark = (name, globe, title, sub) => pres.defineSlideMaster({
    title: name, background: { color: COLORS.dk2 },
    objects: [
      ...(globe ? [{ image: { path: img('maps/globe.png'), ...globe } }] : []),
      ph('title', 'title', { bold: true, color: C.background1, align: 'left', valign: 'middle', fit: 'shrink', ...title }),
      ph('sub', 'body', { color: C.accent3, align: 'left', valign: 'top', ...sub }),
    ],
  });
  dark('GeoClass title', { x: 7.9, y: 0.75, w: 6.6, h: 6.6 }, { x: 0.7, y: 2.0, w: 7.0, h: 1.9, fontSize: 38 }, { x: 0.7, y: 4.05, w: 7.0, h: 0.9, fontSize: 18 });
  if (filled) {
    dark('GeoClass photo title', null, { x: 0.7, y: 2.0, w: 4.8, h: 1.9, fontSize: 30 }, { x: 0.7, y: 4.05, w: 4.8, h: 0.9, fontSize: 18 });
    dark('GeoClass conclusion', { x: 8.2, y: 0.75, w: 6.6, h: 6.6 }, { x: 0.7, y: 0.6, w: 7.3, h: 1.0, fontSize: 32 }, { x: 0.7, y: 5.75, w: 7.2, h: 1.1, fontSize: 17, bold: true });
  }
  pres.defineSlideMaster({
    title: 'GeoClass title only', background: { color: COLORS.lt1 }, slideNumber: { ...number },
    objects: [ph('title', 'title', { ...title24 }), footer],
  });
  if (!filled) pres.defineSlideMaster({
    title: 'GeoClass question', background: { color: COLORS.lt1 }, slideNumber: { ...number },
    objects: [
      { text: { text: '', options: { shape: pres.ShapeType.roundRect, x: 0.7, y: 1.95, w: 6.35, h: 4.75, fill: { color: C.background2 }, rectRadius: 0.12 } } },
      { text: { text: t.answerHere, options: { x: 1.0, y: 2.12, w: 5.75, h: 0.4, margin: 0, fontSize: 14, bold: true, color: C.accent1 } } },
      { text: { text: '', options: { shape: pres.ShapeType.roundRect, x: 7.35, y: 1.95, w: 5.28, h: 3.85, fill: { color: C.background1 }, line: { color: C.accent1, width: 1.75, dashType: 'dash' }, rectRadius: 0.12 } } },
      { text: { text: t.pictureHere, options: { x: 7.65, y: 4.35, w: 4.68, h: 0.95, margin: 0, fontSize: 14, color: C.accent1, align: 'center', valign: 'top' } } },
      ph('title', 'title', { ...title24 }),
      ph('answer', 'body', { x: 1.0, y: 2.6, w: 5.75, h: 3.9, fontSize: 16, color: C.text1, align: 'left', valign: 'top', fit: 'shrink' }),
      ph('picture', 'pic', { x: 7.35, y: 1.95, w: 5.28, h: 3.85, fontSize: 12, color: C.accent1 }),
      footer,
    ],
  });
  return { pres, C, t, badge: (slide, words) => slide.addText(words, { shape: pres.ShapeType.roundRect, rectRadius: 0.12, x: 0.7, y: 0.7, w: 0.65, h: 0.65, margin: 0, fill: { color: C.accent1 }, color: C.background1, bold: true, fontSize: 20, align: 'center', valign: 'middle', objectName: 'Number' }) };
}

async function template(lang) {
  const { pres, C, t, badge } = deck(lang, t0(lang).title);
  const w = t.template;
  const write = (slide, words, o) => slide.addText(words, { isTextBox: true, margin: 0, color: C.text1, fontSize: 16, valign: 'top', ...o });
  const card = (slide, o) => slide.addShape(pres.ShapeType.roundRect, { rectRadius: 0.12, fill: { color: C.background2 }, ...o });

  // 1. Title
  let s = pres.addSlide({ masterName: 'GeoClass title' });
  write(s, w.game, { x: 0.7, y: 1.2, w: 8, h: 0.4, fontSize: 16, bold: true, color: C.accent4, objectName: 'Assignment' });
  s.addText('{{PLACE}}', { placeholder: 'title' });
  s.addText('{{COUNTRY}}', { placeholder: 'sub' });
  s.addShape(pres.ShapeType.roundRect, { rectRadius: 0.1, x: 0.7, y: 5.1, w: 6.2, h: 0.6, line: { color: C.accent3, width: 1.25, dashType: 'dash' }, objectName: 'Student frame' });
  write(s, w.student, { x: 0.95, y: 5.1, w: 5.7, h: 0.6, color: C.background1, valign: 'middle', objectName: 'Student' });
  write(s, '{{FACTS}}', { x: 0.7, y: 5.95, w: 7.2, h: 0.6, fontSize: 14, color: C.accent3, objectName: 'Assignment facts' });
  s.addNotes('{{NOTES}}');

  // 2. Introduction
  s = pres.addSlide({ masterName: 'GeoClass title only' });
  badge(s, '●');
  s.addText(w.intro, { placeholder: 'title' });
  card(s, { x: 0.7, y: 1.95, w: 7.1, h: 4.75, objectName: 'Aim card' });
  write(s, w.aim, { x: 1.0, y: 2.12, w: 6.5, h: 0.4, fontSize: 14, bold: true, color: C.accent1 });
  write(s, w.aimHint, { x: 1.0, y: 2.6, w: 6.5, h: 3.9, color: C.accent6, objectName: 'Aim' });
  card(s, { x: 8.1, y: 1.95, w: 4.53, h: 4.75, fill: { color: C.text2 }, objectName: 'Plan card' });
  write(s, w.plan, { x: 8.4, y: 2.12, w: 3.93, h: 0.4, fontSize: 14, bold: true, color: C.accent4 });
  write(s, w.planText, { x: 8.4, y: 2.6, w: 3.93, h: 3.9, color: C.background1, fontSize: 15, objectName: 'Plan' });
  s.addNotes(w.introNotes);

  // 3. One question; the app repeats this slide for each question the teacher picked
  s = pres.addSlide({ masterName: 'GeoClass question' });
  badge(s, '{{N}}');
  s.addText('{{QUESTION}}', { placeholder: 'title' });
  s.addText([{ text: '{{HINT}}', options: { color: C.accent6 } }], { placeholder: 'answer' });
  write(s, '{{VISUAL}}', { x: 7.35, y: 5.95, w: 5.28, h: 0.75, fontSize: 12, color: C.accent6, objectName: 'Caption' });
  s.addNotes(w.questionNotes);

  // 4. Conclusion
  s = pres.addSlide({ masterName: 'GeoClass title only' });
  badge(s, '✓');
  s.addText(w.conclusion, { placeholder: 'title' });
  w.results.forEach((r, i) => {
    const x = 0.7 + i * 4.11;
    card(s, { x, y: 1.95, w: 3.71, h: 2.85, objectName: `Result card ${i + 1}` });
    write(s, r, { x: x + 0.3, y: 2.12, w: 3.11, h: 0.4, fontSize: 14, bold: true, color: C.accent1 });
    write(s, w.resultHint[i], { x: x + 0.3, y: 2.6, w: 3.11, h: 2.0, color: C.accent6, objectName: `Result ${i + 1}` });
  });
  card(s, { x: 0.7, y: 5.1, w: 11.93, h: 1.6, fill: { color: C.text2 }, objectName: 'Main point card' });
  write(s, w.mainPoint, { x: 1.0, y: 5.27, w: 11.3, h: 0.4, fontSize: 14, bold: true, color: C.accent4 });
  write(s, w.mainPointHint, { x: 1.0, y: 5.72, w: 11.3, h: 0.8, color: C.background1, objectName: 'Main point' });
  s.addNotes(w.conclusionNotes);

  // 5. Sources
  s = pres.addSlide({ masterName: 'GeoClass title only' });
  badge(s, '≡');
  s.addText(w.sources, { placeholder: 'title' });
  const head = (words) => ({ text: words, options: { bold: true, color: C.background1, fill: { color: C.accent1 } } });
  const cell = (words) => ({ text: words, options: { color: C.accent6, fill: { color: C.background2 } } });
  s.addTable([w.sourceHead.map(head), ...[1, 2, 3, 4, 5].map((n) => [String(n), ...(n === 1 ? w.sourceHint : ['', '', ''])].map(cell))], {
    x: 0.7, y: 1.95, w: 11.93, colW: [0.6, 4.4, 4.63, 2.3], rowH: [0.45, 0.62, 0.62, 0.62, 0.62, 0.62], fontSize: 14, valign: 'middle',
    border: { type: 'solid', pt: 1.5, color: 'FFFFFF' }, margin: [0.04, 0.12, 0.04, 0.12], objectName: 'Sources',
  });
  write(s, w.ai, { x: 0.7, y: 5.75, w: 11.93, h: 1.05, fontSize: 13, color: C.text1, objectName: 'AI advice' });
  s.addNotes(w.sourcesNotes);

  await finish(pres, path.join(root, `assets/presentation/template_${lang}.pptx`), lang);
}
const t0 = (lang) => text[lang].template;

async function example(lang) {
  const e = text[lang].example;
  const { pres, C, badge } = deck(lang, e.title, true);
  const write = (slide, words, o) => slide.addText(words, { isTextBox: true, margin: 0, color: C.text1, fontSize: 15, valign: 'top', ...o });
  const card = (slide, o) => slide.addShape(pres.ShapeType.roundRect, { rectRadius: 0.1, fill: { color: C.background2 }, ...o });
  /** A source line; [name] makes it a link to that photo's page. */
  const credit = (slide, words, o, name) => write(slide, name ? [{ text: words, options: { hyperlink: { url: text.photos[name] }, color: o.color || C.accent6 } }] : words, { fontSize: 10, color: C.accent6, h: 0.25, ...o });
  const photo = (slide, name, o, alt) => slide.addImage({ path: img(`crop/${name}.jpg`), altText: alt, objectName: `Photo ${name}`, ...o });
  /** A heading with its sentence under it. */
  const fact = (slide, [head, body], o, dark) => write(slide, [
    { text: head, options: { bold: true, color: dark ? C.accent4 : C.accent1, fontSize: 16, breakLine: true } },
    { text: body, options: { color: dark ? C.background1 : C.text1, fontSize: 14 } },
  ], { paraSpaceAfter: 3, ...o });
  const content = (n, words, notes) => {
    const s = pres.addSlide({ masterName: 'GeoClass title only' });
    badge(s, String(n));
    s.addText(words, { placeholder: 'title' });
    s.addNotes(notes);
    return s;
  };

  // 1. Title
  let s = pres.addSlide({ masterName: 'GeoClass photo title' });
  photo(s, 'title', { x: 5.8, y: 0, w: 7.53, h: 7.5 }, e.alt.title);
  write(s, e.kicker, { x: 0.7, y: 1.2, w: 4.8, h: 0.6, fontSize: 14, bold: true, color: C.accent4 });
  s.addText(e.title, { placeholder: 'title' });
  s.addText(e.subtitle, { placeholder: 'sub' });
  s.addText(e.coordinates, { shape: pres.ShapeType.roundRect, rectRadius: 0.1, x: 0.7, y: 5.15, w: 4.0, h: 0.55, margin: 0, fontSize: 15, bold: true, color: C.text2, fill: { color: C.accent3 }, align: 'center', valign: 'middle', objectName: 'Coordinates' });
  credit(s, e.credit, { x: 0.7, y: 6.85, w: 4.8, color: C.accent3 }, 'title');
  s.addNotes(e.notes[0]);

  // 2. Where it is
  s = content(1, e.where.title, e.notes[1]);
  s.addImage({ path: img(`maps/europe_${lang}.png`), x: 5.35, y: 1.95, w: 7.28, h: 4.48, altText: e.alt.europe, objectName: 'Map of Europe' });
  credit(s, e.where.credit, { x: 5.35, y: 6.5, w: 7.28 });
  e.where.facts.forEach((f, i) => {
    card(s, { x: 0.7, y: 1.95 + i * 1.6, w: 4.35, h: 1.4 });
    fact(s, f, { x: 0.95, y: 2.07 + i * 1.6, w: 3.9, h: 1.2 });
  });

  // 3. Relief, river, ocean
  s = content(2, e.relief.title, e.notes[2]);
  s.addImage({ path: img(`maps/relief_${lang}.png`), x: 0.7, y: 1.95, w: 6.68, h: 4.48, altText: e.alt.relief, objectName: 'Relief map' });
  credit(s, e.relief.credit, { x: 0.7, y: 6.5, w: 6.68 });
  e.relief.facts.forEach((f, i) => fact(s, f, { x: 7.75, y: 1.95 + i * 1.62, w: 4.88, h: 1.5 }));

  // 4. Climate
  s = content(3, e.climate.title, e.notes[3]);
  const digits = lang === 'ka' ? LATIN : '+mn-lt';
  const axis = { catAxisLabelFontSize: 11, catAxisLabelColor: C.accent6, catAxisLabelFontFace: '+mn-lt', valAxisLabelFontSize: 11, valAxisLabelColor: C.accent6, valAxisLabelFontFace: digits };
  s.addChart([
    { type: pres.charts.BAR, data: [{ name: e.climate.rain, labels: e.climate.months, values: [95.9, 71.2, 66.7, 63.4, 50.7, 13.4, 2.9, 5.0, 35.9, 102.9, 114.6, 100.0] }], options: { chartColors: [C.accent3], barGapWidthPct: 45 } },
    { type: pres.charts.LINE, data: [{ name: e.climate.temp, labels: e.climate.months, values: [11.1, 12.1, 14.3, 15.8, 18.4, 21.3, 23.1, 23.8, 22.1, 18.7, 14.4, 11.8] }], options: { chartColors: [C.accent2], lineSize: 3, lineDataSymbolSize: 7, secondaryValAxis: true, secondaryCatAxis: true } },
  ], {
    x: 0.6, y: 1.85, w: 7.6, h: 4.6, showLegend: true, legendPos: 't', legendFontSize: 12, legendColor: C.text1, legendFontFace: '+mn-lt', altText: e.alt.climate, objectName: 'Climate chart',
    ...axis,
    valAxes: [
      { showValAxisTitle: true, valAxisTitle: e.climate.mm, valAxisTitleFontSize: 11, valAxisTitleColor: C.accent6, valAxisTitleFontFace: '+mn-lt', valAxisMinVal: 0, valAxisMaxVal: 120, valAxisMajorUnit: 30, valGridLine: { color: 'DCE7E4', size: 0.75 }, ...axis },
      { showValAxisTitle: true, valAxisTitle: '°C', valAxisTitleFontSize: 11, valAxisTitleColor: C.accent6, valAxisTitleFontFace: '+mn-lt', valAxisMinVal: 0, valAxisMaxVal: 28, valAxisMajorUnit: 7, valGridLine: { style: 'none' }, ...axis },
    ],
    catAxes: [{ ...axis }, { catAxisHidden: true }],
  });
  credit(s, e.climate.credit, { x: 0.7, y: 6.5, w: 7.5 });
  photo(s, 'roca', { x: 8.5, y: 1.95, w: 4.13, h: 2.35, sizing: undefined }, e.alt.roca);
  credit(s, e.climate.photo, { x: 8.5, y: 4.34, w: 4.13 }, 'roca');
  e.climate.facts.forEach((f, i) => fact(s, f, { x: 8.5, y: 4.72 + i * 1.05, w: 4.13, h: 1.0 }));

  // 5. People and culture
  s = content(4, e.people.title, e.notes[4]);
  photo(s, 'alfama', { x: 0.7, y: 1.95, w: 4.9, h: 4.48 }, e.alt.alfama);
  credit(s, e.people.credit, { x: 0.7, y: 6.5, w: 4.9 }, 'alfama');
  e.people.stats.forEach(([big, small], i) => {
    const x = 5.95 + i * 3.44;
    card(s, { x, y: 1.95, w: 3.24, h: 1.65, fill: { color: i ? C.background2 : C.text2 } });
    write(s, big, { x: x + 0.2, y: 2.08, w: 2.84, h: 0.75, fontSize: 26, bold: true, color: i ? C.accent1 : C.background1, valign: 'middle' });
    write(s, small, { x: x + 0.2, y: 2.86, w: 2.84, h: 0.65, fontSize: 12, color: i ? C.text1 : C.accent3 });
  });
  e.people.facts.forEach((f, i) => fact(s, f, { x: 5.95, y: 3.85 + i * 0.96, w: 6.68, h: 0.9 }));

  // 6. Three sights
  s = content(5, e.sights.title, e.notes[5]);
  ['castle', 'jeronimos', 'belem'].forEach((name, i) => {
    const x = 0.7 + i * 4.09;
    card(s, { x, y: 1.95, w: 3.75, h: 4.48 });
    photo(s, name, { x, y: 1.95, w: 3.75, h: 2.5 }, e.sights.facts[i][0]);
    fact(s, e.sights.facts[i], { x: x + 0.2, y: 4.58, w: 3.35, h: 1.75 });
  });
  credit(s, e.sights.credit, { x: 0.7, y: 6.5, w: 11.93 });

  // 7. The way there
  s = content(6, e.way.title, e.notes[6]);
  photo(s, 'bridge', { x: 0.7, y: 1.95, w: 11.93, h: 1.75 }, e.alt.bridge);
  credit(s, e.way.credit, { x: 0.7, y: 3.74, w: 11.93 }, 'bridge');
  e.way.steps.forEach((f, i) => {
    const x = 0.7 + i * 4.11;
    s.addShape(pres.ShapeType.homePlate, { x, y: 4.15, w: 3.71, h: 0.5, fill: { color: [C.text2, C.accent1, C.accent5][i] }, objectName: `Step ${i + 1}` });
    write(s, f[0], { x: x + 0.2, y: 4.15, w: 3.2, h: 0.5, bold: true, color: C.background1, valign: 'middle', fontSize: 14 });
    write(s, f[1], { x: x + 0.05, y: 4.77, w: 3.65, h: 0.95, fontSize: 14 });
  });
  card(s, { x: 0.7, y: 5.8, w: 11.93, h: 0.95 });
  write(s, e.way.papers, { x: 0.95, y: 5.86, w: 11.43, h: 0.83, fontSize: 14, valign: 'middle' });

  // 8. Budget
  s = content(7, e.budget.title, e.notes[7]);
  s.addChart(pres.charts.BAR, [{ name: e.budget.unit, labels: e.budget.labels.slice().reverse(), values: [1100, 383, 334, 92, 81].slice().reverse() }], {
    x: 0.6, y: 1.9, w: 7.4, h: 4.5, barDir: 'bar', barGapWidthPct: 40, chartColors: [C.accent1], showLegend: false, showValue: true, dataLabelPosition: 'outEnd', dataLabelFontSize: 14, dataLabelFontBold: true, dataLabelColor: C.text1, dataLabelFontFace: digits, dataLabelFormatCode: lang === 'ka' ? '# ##0" ₾"' : '#,##0" GEL"',
    ...axis, catAxisLabelFontSize: 13, catAxisLabelColor: C.text1, valAxisHidden: true, valAxisMinVal: 0, valAxisMaxVal: 1280, valGridLine: { style: 'none' }, altText: e.alt.budget, objectName: 'Budget chart',
  });
  card(s, { x: 8.3, y: 1.95, w: 4.33, h: 1.75, fill: { color: C.text2 } });
  write(s, e.budget.total, { x: 8.55, y: 2.08, w: 3.85, h: 0.85, fontSize: 34, bold: true, color: C.background1, valign: 'middle' });
  write(s, e.budget.totalNote, { x: 8.55, y: 2.95, w: 3.85, h: 0.65, fontSize: 12, color: C.accent3 });
  write(s, e.budget.how.map((words, i) => ({ text: words, options: { bullet: { indent: 12 }, breakLine: i < e.budget.how.length - 1 } })), { x: 8.3, y: 3.9, w: 4.33, h: 2.0, fontSize: 13, paraSpaceAfter: 4 });
  write(s, e.budget.date, { x: 8.3, y: 5.95, w: 4.33, h: 0.75, fontSize: 12, bold: true, color: C.accent2 });
  credit(s, e.budget.credit, { x: 0.7, y: 6.5, w: 7.3 });

  // 9. Responsible travel
  s = content(8, e.responsible.title, e.notes[8]);
  e.responsible.tips.forEach((f, i) => {
    const [x, y] = [0.7 + (i % 2) * 3.75, 1.95 + Math.floor(i / 2) * 2.34];
    card(s, { x, y, w: 3.55, h: 2.14 });
    fact(s, f, { x: x + 0.22, y: y + 0.18, w: 3.11, h: 1.85 });
  });
  photo(s, 'hero', { x: 8.23, y: 1.95, w: 4.4, h: 4.48 }, e.alt.hero);
  credit(s, e.responsible.credit, { x: 8.23, y: 6.5, w: 4.4 }, 'hero');

  // 10. Conclusion
  s = pres.addSlide({ masterName: 'GeoClass conclusion' });
  s.addText(e.end.title, { placeholder: 'title' });
  e.end.points.forEach((f, i) => {
    s.addText(String(i + 1), { shape: pres.ShapeType.ellipse, x: 0.7, y: 1.98 + i * 1.22, w: 0.5, h: 0.5, margin: 0, fill: { color: C.accent4 }, color: C.text2, bold: true, fontSize: 16, align: 'center', valign: 'middle' });
    fact(s, f, { x: 1.45, y: 1.95 + i * 1.22, w: 6.3, h: 1.12 }, true);
  });
  s.addText(e.end.last, { placeholder: 'sub' });
  s.addNotes(e.notes[9]);

  // 11. Sources
  s = content('≡', e.sources.title, [e.notes[10], ...Object.values(text.photos)].join('\n'));
  const list = (rows, o) => write(s, rows.map(([words, url], i) => [
    { text: words + ' ', options: { color: C.text1 } },
    { text: new URL(url).host.replace(/^www\./, ''), options: { hyperlink: { url }, color: C.accent1, breakLine: i < rows.length - 1 } },
  ]).flat(), { fontSize: 13, paraSpaceAfter: 7, ...o });
  list(e.sources.left, { x: 0.7, y: 1.95, w: 5.8, h: 4.3 });
  list(e.sources.right, { x: 6.83, y: 1.95, w: 5.8, h: 4.3 });
  write(s, e.sources.note, { x: 0.7, y: 6.3, w: 11.93, h: 0.5, fontSize: 12, color: C.accent6 });

  await finish(pres, path.join(root, `web/presentation/GeoClass_Example_${lang.toUpperCase()}.pptx`), lang);
}

(async () => {
  for (const lang of ['ka', 'en']) {
    await template(lang);
    await example(lang);
  }
})();

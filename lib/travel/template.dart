import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import 'assignment.dart';

const pptxMime = 'application/vnd.openxmlformats-officedocument.presentationml.presentation';

/// The file's name without its ending.
String templateName(S s) => 'GeoClass_Presentation_${s.lang == 'en' ? 'EN' : 'KA'}';

/// The question slide in assets/presentation/template_*.pptx, made by tool/presentation/build.js.
const _questionSlide = 3;

/// The fillable presentation for this assignment: title, introduction, the question slides in the teacher's
/// order, conclusion, sources. Made on the device, so nothing about the student leaves it.
Future<Uint8List> presentationTemplate(Assignment a, S s, {required String place, String country = ''}) async {
  final english = s.lang == 'en';
  final asset = await rootBundle.load('assets/presentation/template_${english ? 'en' : 'ka'}.pptx');
  final files = {
    for (final f in ZipDecoder().decodeBytes(asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes)))
      f.name: f.content,
  };
  String read(String name) => utf8.decode(files[name]!);
  void write(String name, String xml) => files[name] = utf8.encode(xml);

  final facts = [
    s.f(a.minutes == 1 ? 'assignment_minute' : 'assignment_minutes', [a.minutes]),
    if (a.due != null) s.f('assignment_due_is', [dayLabel(a.due!, s)]),
  ].join(' · ');
  final title = {
    'PLACE': place,
    'COUNTRY': country,
    'FACTS': facts,
    'NOTES': [
      s['template_tip'],
      if (a.note.isNotEmpty) ...['', '${s['assignment_note']}:', a.note],
    ].join('\n'),
  };
  for (final name in ['ppt/slides/slide1.xml', 'ppt/notesSlides/notesSlide1.xml']) {
    write(name, _fill(read(name), title, english));
  }

  // The first question takes the slide that is there; the others get copies of it, with new numbers.
  const slide = 'ppt/slides/slide$_questionSlide.xml';
  const slideRels = 'ppt/slides/_rels/slide$_questionSlide.xml.rels';
  const notes = 'ppt/notesSlides/notesSlide$_questionSlide.xml';
  const notesRels = 'ppt/notesSlides/_rels/notesSlide$_questionSlide.xml.rels';
  final originals = {
    for (final n in [slide, slideRels, notes, notesRels]) n: read(n),
  };
  var types = read('[Content_Types].xml');
  var rels = read('ppt/_rels/presentation.xml.rels');
  var deck = read('ppt/presentation.xml');
  final ownRel = RegExp('<Relationship [^>]*slides/slide$_questionSlide\\.xml[^>]*/>').firstMatch(rels)!.group(0)!;
  final ownRelId = RegExp(r'\bId="([^"]+)"').firstMatch(ownRel)!.group(1)!;
  var after = RegExp('<p:sldId [^>]*r:id="$ownRelId"[^>]*/>').firstMatch(deck)!.group(0)!;
  int highest(RegExp id, String xml) =>
      id.allMatches(xml).map((m) => int.parse(m.group(1)!)).reduce((a, b) => a > b ? a : b);
  final lastSlide = highest(RegExp(r'ppt/slides/slide(\d+)\.xml'), types);
  final lastRel = highest(RegExp(r'\bId="rId(\d+)"'), rels);
  final lastId = highest(RegExp(r'<p:sldId id="(\d+)"'), deck);

  // A question with more than one slide has them one after another, all with its own words.
  final questionSlides = [
    for (final (i, q) in a.questions.indexed)
      for (var part = 0; part < a.slidesOf(i); part++) (number: i + 1, question: q, first: part == 0),
  ];
  for (final (i, (:number, question: q, :first)) in questionSlides.indexed) {
    final n = i == 0 ? _questionSlide : lastSlide + i;
    String own(String text) => text
        .replaceAll('slide$_questionSlide.xml', 'slide$n.xml')
        .replaceAll('notesSlide$_questionSlide.xml', 'notesSlide$n.xml');
    write(
      own(slide),
      _fill(originals[slide]!, {
        'N': '$number',
        'QUESTION': s['assignment_q_$q'],
        'HINT': s[first ? 'template_hint_$q' : 'template_continue'],
        'VISUAL': s.f('template_visual_source', [s['template_visual_$q']]),
      }, english),
    );
    write(own(notes), originals[notes]!);
    write(own(slideRels), own(originals[slideRels]!));
    write(own(notesRels), own(originals[notesRels]!));
    if (i == 0) continue;
    for (final part in ['slides/slide', 'notesSlides/notesSlide']) {
      final entry = RegExp('<Override [^>]*/ppt/$part$_questionSlide\\.xml[^>]*/>').firstMatch(types)!.group(0)!;
      types = types.replaceFirst('</Types>', '${own(entry)}</Types>');
    }
    final relId = 'rId${lastRel + i}';
    rels = rels.replaceFirst(
      '</Relationships>',
      '${own(ownRel).replaceFirst('Id="$ownRelId"', 'Id="$relId"')}</Relationships>',
    );
    final entry = '<p:sldId id="${lastId + i}" r:id="$relId"/>';
    deck = deck.replaceFirst(after, '$after$entry');
    after = entry;
  }
  write('[Content_Types].xml', types);
  write('ppt/_rels/presentation.xml.rels', rels);
  write('ppt/presentation.xml', deck);

  final zip = Archive();
  for (final MapEntry(:key, :value) in files.entries) {
    zip.addFile(ArchiveFile.bytes(key, value));
  }
  return ZipEncoder().encodeBytes(zip);
}

/// Puts [values] where the template has {{NAME}}, each in the look of the text it replaces.
String _fill(String xml, Map<String, String> values, bool english) => xml.replaceAllMapped(
  RegExp(r'<a:r>((?:(?!</a:r>).)*?)<a:t>\{\{([A-Z]+)\}\}</a:t></a:r>', dotAll: true),
  (m) => values[m.group(2)!]!.split('\n').map((line) => _runs(line, m.group(1)!, english)).join('<a:br/>'),
);

final _letters = RegExp('[\u10A0-\u10FF\u1C90-\u1CBF]');
// Georgian words with what stands between them, or anything else. build.js splits the fixed text the same way.
final _parts = RegExp(
  '[\u10A0-\u10FF\u1C90-\u1CBF](?:[\u10A0-\u10FF\u1C90-\u1CBF]|[ ,.:;!?()„“–-]+(?=[\u10A0-\u10FF\u1C90-\u1CBF]))*'
  '|[^\u10A0-\u10FF\u1C90-\u1CBF]+',
);

/// A line as text runs. Letters the template's own font may not have name a font that does: Georgian in the
/// English file (Arial), digits and Latin or Cyrillic letters in the Georgian one.
String _runs(String line, String look, bool english) => _parts.allMatches(line).map((m) {
  final part = m.group(0)!;
  final georgian = _letters.hasMatch(part);
  final own = georgian != english ? look : _withFont(look, georgian ? 'Noto Sans Georgian' : 'Noto Sans');
  return '<a:r>$own<a:t>${_escape(part)}</a:t></a:r>';
}).join();

String _withFont(String look, String name) {
  final font = '<a:latin typeface="$name"/>';
  if (look.isEmpty) return '<a:rPr>$font</a:rPr>';
  if (!look.contains('</a:rPr>')) return look.replaceFirst(RegExp(r'/>$'), '>$font</a:rPr>');
  final named = RegExp(r'<a:latin [^>]*/>');
  return named.hasMatch(look)
      ? look.replaceFirst(named, font)
      : look.replaceFirst(RegExp(r'(?=<a:ea |<a:cs |<a:hlinkClick|</a:rPr>)'), font);
}

/// Text for XML. Control characters aren't allowed there at all, and a typed or pasted note can have them.
String _escape(String text) => text
    .replaceAll(RegExp(r'[\x00-\x08\x0B-\x1F\uFFFE\uFFFF]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

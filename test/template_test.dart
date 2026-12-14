import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/travel/assignment.dart';
import 'package:geoclass/travel/assignment_card.dart';
import 'package:geoclass/travel/example_page.dart';
import 'package:geoclass/travel/template.dart';
import 'package:xml/xml.dart';

const _en = S('en'), _ka = S('ka');

Future<Map<String, String>> _open(Assignment a, S s, {String place = 'Lisbon', String country = 'Portugal'}) async {
  final bytes = await presentationTemplate(a, s, place: place, country: country);
  // TEMPLATE_OUT=<folder> flutter test test/template_test.dart keeps the files, to look at them in PowerPoint.
  final out = Platform.environment['TEMPLATE_OUT'];
  if (out != null) {
    File('$out/${s.lang}_${a.questions.length}_${place.length}.pptx').writeAsBytesSync(bytes);
  }
  final files = ZipDecoder().decodeBytes(bytes);
  expect(files.map((f) => f.name).toSet(), hasLength(files.length), reason: 'no file twice');
  return {
    for (final f in files)
      if (f.name.endsWith('.xml') || f.name.endsWith('.rels')) f.name: utf8.decode(f.content),
  };
}

/// The slides in the order the presentation shows them.
List<String> _slides(Map<String, String> files) {
  final rels = {
    for (final r in XmlDocument.parse(files['ppt/_rels/presentation.xml.rels']!).findAllElements('Relationship'))
      r.getAttribute('Id')!: r.getAttribute('Target')!,
  };
  return [
    for (final id in XmlDocument.parse(files['ppt/presentation.xml']!).findAllElements('p:sldId'))
      'ppt/${rels[id.getAttribute('r:id')]!}',
  ];
}

String _text(String xml, [String? shape]) => XmlDocument.parse(xml)
    .findAllElements('p:sp')
    .where((sp) => shape == null || sp.findAllElements('p:ph').any((p) => p.getAttribute('type') == shape))
    .expand((sp) => sp.findAllElements('a:p'))
    .map((p) => p.findAllElements('a:t').map((t) => t.innerText).join())
    .join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final s in [_ka, _en]) {
    for (final questions in [
      ['sights'],
      assignmentBasics,
      ['where', 'cost', 'class'],
      assignmentQuestions,
    ]) {
      test('${s.lang}: ${questions.length} questions, each on its own slide, in order and unchanged', () async {
        final files = await _open(
          Assignment(questions: questions, slides: questions.length, due: DateTime(2026, 12, 18)),
          s,
        );
        files.values.forEach(XmlDocument.parse);
        final slides = _slides(files);
        expect(slides, hasLength(questions.length + 4));
        expect(slides.toSet(), hasLength(slides.length));
        for (final (i, q) in questions.indexed) {
          final xml = files[slides[i + 2]]!;
          expect(_text(xml, 'title'), s['assignment_q_$q']);
          expect(_text(xml).split('\n').first == '${i + 1}' || _text(xml).split('\n').contains('${i + 1}'), isTrue);
          expect(_text(xml), contains(s['template_visual_$q']));
        }
        expect(files.values.any((x) => x.contains('{{')), isFalse);

        // Every slide is declared, and everything a slide points to is in the file.
        final types = files['[Content_Types].xml']!;
        final all = ZipDecoder()
            .decodeBytes(
              await presentationTemplate(
                Assignment(questions: questions, slides: questions.length),
                s,
                place: 'x',
              ),
            )
            .map((f) => f.name)
            .toSet();
        for (final rels in files.keys.where((n) => n.endsWith('.rels'))) {
          final from = Uri.parse(rels.replaceFirst('_rels/', '').replaceFirst(RegExp(r'\.rels$'), ''));
          for (final r in XmlDocument.parse(files[rels]!).findAllElements('Relationship')) {
            if (r.getAttribute('TargetMode') == 'External') continue;
            final target = from.resolve(r.getAttribute('Target')!).path;
            expect(all, contains(target.startsWith('/') ? target.substring(1) : target), reason: rels);
          }
        }
        for (final slide in slides) {
          expect('PartName="/$slide"'.allMatches(types), hasLength(1));
          final rels = files['${slide.replaceFirst('slides/', 'slides/_rels/')}.rels']!;
          final notes = RegExp(r'notesSlide\d+\.xml').firstMatch(rels)!.group(0)!;
          expect('/ppt/notesSlides/$notes"'.allMatches(types), hasLength(1));
          expect(files['ppt/notesSlides/_rels/$notes.rels'], contains(slide.split('/').last));
        }
      });
    }
  }

  test('more slides than questions: a question goes on over the next slide, and the total is the one shown', () async {
    const a = Assignment(questions: ['why', 'cost', 'sights'], slides: 5);
    for (final s in [_ka, _en]) {
      final files = await _open(a, s, place: 'Five slides');
      final slides = _slides(files);
      expect(slides, hasLength(a.totalSlides));
      expect(
        [for (final slide in slides.sublist(2, 7)) _text(files[slide]!, 'title')],
        [
          for (final q in ['why', 'why', 'cost', 'cost', 'sights']) s['assignment_q_$q'],
        ],
      );
      expect(_text(files[slides[3]]!), contains(s['template_continue']));
      expect(_text(files[slides[2]]!), isNot(contains(s['template_continue'])));
    }
  });

  test('what the student and the teacher typed goes in as text, whatever it is', () async {
    const place = r'Rock & <Roll> "Москва" ბათუმი $1 {{N}}';
    const note = 'First line\nსტრიქონი & <b>\u0001';
    final files = await _open(
      const Assignment(note: note),
      _ka,
      place: place,
      country: '',
    );
    files.values.forEach(XmlDocument.parse);
    final first = _slides(files).first;
    expect(_text(files[first]!, 'title'), place);
    final notes = files['ppt/notesSlides/notesSlide1.xml']!;
    expect(XmlDocument.parse(notes).findAllElements('a:t').map((t) => t.innerText).join(' '), contains('First line'));
    expect(notes, contains('&amp; &lt;b&gt;'));
  });

  test('the file is named after the language', () {
    expect(templateName(_ka), 'GeoClass_Presentation_KA');
    expect(templateName(_en), 'GeoClass_Presentation_EN');
  });

  test('both languages have the example and a picture of each slide', () {
    for (final lang in ['ka', 'en']) {
      expect(File('web/presentation/GeoClass_Example_${lang.toUpperCase()}.pptx').existsSync(), isTrue);
      for (var n = 1; n <= ExamplePage.slides; n++) {
        expect(File('web/presentation/$lang/$n.jpg').existsSync(), isTrue, reason: '$lang $n');
      }
    }
  });

  for (final s in [_ka, _en]) {
    testWidgets('${s.lang}: the card offers the template and opens the example, on a narrow phone', (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AssignmentCard(s: s, assignment: const Assignment(), place: 'Lisbon'),
            ),
          ),
        ),
      );
      expect(find.text(s['template_button']), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('assignment_example')));
      await tester.tap(find.byKey(const Key('assignment_example')));
      await tester.pumpAndSettle();
      expect(find.text(s['example_title']), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

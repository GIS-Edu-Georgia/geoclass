import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../l10n.dart';

/// What a presentation can be about, in this order. The server keeps the same list (worker/src/games/travel.ts).
const assignmentBasics = ['why', 'where', 'differs', 'cost', 'route'];
const assignmentExtras = ['nature', 'culture', 'sights', 'safety', 'responsible', 'class'];
const assignmentQuestions = [...assignmentBasics, ...assignmentExtras];
const maxAssignmentNote = 1000;

/// The presentation the teacher asks for after the travel answers: each student about the place they picked.
/// Kept in the session's settings, so students get it with join.
class Assignment {
  final List<String> questions;
  final int slides, minutes;
  final DateTime? due; // a calendar day
  final String note;
  const Assignment({this.questions = assignmentBasics, this.slides = 5, this.minutes = 3, this.due, this.note = ''});

  /// The assignment in a session's settings, or null if none was sent (or it can't be read).
  static Assignment? of(Map<String, dynamic> settings) {
    final a = settings['assignment'];
    if (a is! Map) return null;
    final asked = a['questions'], slides = a['slides'], minutes = a['minutes'], due = a['due'], note = a['note'];
    if (asked is! List || slides is! num || minutes is! num) return null;
    return Assignment(
      questions: [
        for (final q in assignmentQuestions)
          if (asked.contains(q)) q,
      ],
      slides: slides.toInt(),
      minutes: minutes.toInt(),
      due: due is String ? DateTime.tryParse(due) : null,
      note: note is String ? note : '',
    );
  }

  Map<String, dynamic> toJson() => {
    'questions': questions,
    'slides': slides,
    'minutes': minutes,
    'due': due == null ? null : _day(due!),
    'note': note,
  };

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// "5 slides · 3 minutes · due: Friday, 18 December".
  String facts(S s) => [
    s.f(slides == 1 ? 'assignment_slide' : 'assignment_slides', [slides]),
    s.f(minutes == 1 ? 'assignment_minute' : 'assignment_minutes', [minutes]),
    if (due != null) s.f('assignment_due_is', [dayLabel(due!, s)]),
  ].join(' · ');

  /// The whole assignment as plain text, for copying.
  String text(S s, String place) => [
    s.f('assignment_title', [place]),
    facts(s),
    '',
    for (final (i, q) in questions.indexed) '${i + 1}. ${s['assignment_q_$q']}',
    if (note.isNotEmpty) ...['', '${s['assignment_note']}:', note],
    '',
    s['assignment_ai'],
  ].join('\n');
}

/// "Friday, 18 December" in the app's language.
String dayLabel(DateTime d, S s) => s.f('day_label', [s['weekday_${d.weekday}'], d.day, s['month_${d.month}']]);

/// The assignment as an A4 PDF made on the device. Real text, so it can be searched and goes over to a second
/// page when it is long.
Future<Uint8List> assignmentPdf(Assignment a, S s, String place) async {
  Future<pw.Font> font(String file) async => pw.Font.ttf(await rootBundle.load('assets/fonts/$file.ttf'));
  final regular = await font('NotoSansGeorgian-Regular');
  final bold = await font('NotoSansGeorgian-Bold');
  // For what the Georgian font has no letters for, such as a place typed in Cyrillic.
  final other = await font('Roboto-Regular');
  final title = s.f('assignment_title', [place]);
  final doc = pw.Document(title: title, creator: 'GeoClass');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      theme: pw.ThemeData.withFont(base: regular, bold: bold, fontFallback: [other]),
      footer: (_) =>
          pw.Text('GeoClass · geoclass.qgis.ge', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      build: (_) => [
        pw.Text(title, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text(a.facts(s), style: const pw.TextStyle(fontSize: 12, color: PdfColors.teal800)),
        pw.SizedBox(height: 16),
        for (final (i, q) in a.questions.indexed)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 10),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 24,
                  child: pw.Text('${i + 1}.', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                ),
                pw.Expanded(child: pw.Text(s['assignment_q_$q'])),
              ],
            ),
          ),
        if (a.note.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text(s['assignment_note'], style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          for (final line in a.note.split('\n')) pw.Text(line),
        ],
        pw.SizedBox(height: 16),
        pw.Text(s['assignment_ai'], style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
      ],
    ),
  );
  return doc.save();
}

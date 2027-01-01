import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';

/// The fonts, the animation, the flags and the facts of "Mystery country" that come with the app itself, with their licence files. Flutter collects
/// the licences of the packages on its own.
const bundledLicences = {
  'Noto Sans Georgian': 'assets/fonts/NotoSansGeorgian_OFL.txt',
  'Roboto': 'assets/fonts/Roboto_LICENSE.txt',
  'Cat playing animation': 'assets/lottie/LICENSE.txt',
  'flag-icons': 'assets/mystery/flags_LICENSE.txt',
  'Mystery country: data': 'assets/mystery/SOURCES.txt',
};

/// The copyright line is the font's own. The Apache License asks to say that the file was changed.
const _robotoNotice =
    'Copyright 2011 Google Inc. All Rights Reserved.\n\n'
    'GeoClass changed this font: it was reduced to Latin, Greek and Cyrillic, with digits, punctuation and symbols.\n\n';

/// Adds them to the licences Flutter knows. Called once, when the app starts.
void registerLicences() => LicenseRegistry.addLicense(() async* {
  for (final MapEntry(key: name, value: file) in bundledLicences.entries) {
    final text = (await rootBundle.loadString(file)).replaceAll('\r', '');
    yield LicenseEntryWithLineBreaks([name], name == 'Roboto' ? '$_robotoNotice$text' : text);
  }
});

final _ruled = RegExp(r'^[=-]{20,}$');
final _marker = RegExp(r'^(\([a-zა-ჰ]\)|\d+\.(\d+)?|(Version|ვერსია)(?= \d)) ');

/// GeoClass's own licence as paragraphs, with the part in the reader's language first. The file is
/// wrapped for a text editor, so its line breaks mean nothing on a phone.
List<String> licenceLines(String text, String lang) {
  final parts = text.replaceAll('\r', '').split(RegExp(r'\n=+\n(?=(?:ნაწილი|PART) )'));
  final [intro, ka, en] = parts;
  return [
    for (final part in [
      intro,
      ...lang == 'ka' ? [ka, en] : [en, ka],
    ])
      ..._paragraphs(part),
  ];
}

List<String> _paragraphs(String text) {
  final found = <String>[];
  // How far in a line must start to carry on the paragraph above it; null after a blank line.
  int? indent;
  for (final line in text.split('\n')) {
    final words = line.trim();
    if (words.isEmpty || _ruled.hasMatch(words)) {
      indent = null;
      continue;
    }
    final start = line.length - line.trimLeft().length;
    final marker = _marker.firstMatch(words);
    if (indent != null && marker == null && start >= indent) {
      found.last += ' $words';
    } else {
      found.add(words);
      indent = start + (marker?.group(0)!.length ?? 0);
    }
  }
  return found;
}

/// The full text of GeoClass's own licence, the one that binds.
class GeoClassLicencePage extends StatefulWidget {
  final S s;
  const GeoClassLicencePage({super.key, required this.s});
  @override
  State<GeoClassLicencePage> createState() => _GeoClassLicencePageState();
}

class _GeoClassLicencePageState extends State<GeoClassLicencePage> {
  late final _lines = rootBundle.loadString('LICENSE').then((t) => licenceLines(t, widget.s.lang));

  @override
  Widget build(BuildContext context) => _LicenceScaffold(
    title: widget.s['licence_full'],
    child: FutureBuilder(
      future: _lines,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text(widget.s['licences_failed']));
        final lines = snapshot.data;
        if (lines == null) return const Center(child: CircularProgressIndicator());
        final heading = Theme.of(context).textTheme.titleMedium;
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: lines.length,
          itemBuilder: (context, i) {
            final line = lines[i];
            final isHeading = RegExp(r'^\d+\. ').hasMatch(line);
            return Padding(
              padding: EdgeInsetsDirectional.only(
                top: isHeading ? 16 : 0,
                bottom: 10,
                start: line.startsWith('(') ? 16 : 0,
              ),
              child: Semantics(
                header: isHeading,
                child: Text(line, style: isHeading ? heading : null),
              ),
            );
          },
        );
      },
    ),
  );
}

/// Every third-party licence in the app. Flutter's own page has no Georgian, so this one shows the same list.
/// The licences stay in the language they were written in.
class LicencesPage extends StatefulWidget {
  final S s;
  const LicencesPage({super.key, required this.s});
  @override
  State<LicencesPage> createState() => _LicencesPageState();
}

class _LicencesPageState extends State<LicencesPage> {
  late final _licences = _load();

  Future<Map<String, List<LicenseEntry>>> _load() async {
    final found = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final name in entry.packages) {
        // Flutter lists the app itself too. Its licence has a page of its own.
        if (name != 'geoclass') (found[name] ??= []).add(entry);
      }
    }
    final others = found.keys.where((n) => !bundledLicences.containsKey(n)).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return {
      for (final name in [...bundledLicences.keys, ...others]) name: ?found[name],
    };
  }

  @override
  Widget build(BuildContext context) => _LicenceScaffold(
    title: widget.s['licences_title'],
    child: FutureBuilder(
      future: _licences,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text(widget.s['licences_failed']));
        final licences = snapshot.data;
        if (licences == null) return const Center(child: CircularProgressIndicator());
        final names = licences.keys.toList();
        return ListView.builder(
          itemCount: names.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.s['credits']),
                    const SizedBox(height: 12),
                    Text(widget.s['licences_about']),
                  ],
                ),
              );
            }
            final name = names[i - 1];
            return ListTile(
              title: Text(name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _LicencePage(name: name, entries: licences[name]!),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class _LicencePage extends StatelessWidget {
  final String name;
  final List<LicenseEntry> entries;
  const _LicencePage({required this.name, required this.entries});

  @override
  Widget build(BuildContext context) {
    // Null stands for the line between two licences.
    final lines = <LicenseParagraph?>[
      for (final (i, entry) in entries.indexed) ...[if (i > 0) null, ...entry.paragraphs],
    ];
    return _LicenceScaffold(
      title: name,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: lines.length,
        itemBuilder: (context, i) {
          final line = lines[i];
          if (line == null) return const Divider(height: 32);
          final centred = line.indent == LicenseParagraph.centeredIndent;
          return Padding(
            padding: EdgeInsetsDirectional.only(bottom: 10, start: centred ? 0 : 16.0 * line.indent),
            child: Text(line.text, textAlign: centred ? TextAlign.center : null),
          );
        },
      ),
    );
  }
}

class _LicenceScaffold extends StatelessWidget {
  final String title;
  final Widget child;
  const _LicenceScaffold({required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
    // A long title gets smaller on a phone instead of being cut.
    appBar: AppBar(
      title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child),
      ),
    ),
  );
}

// The facts of the "mystery country" game: every country that can be the secret one has every answer.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const cards = [
  'sea', 'ocean', 'equator', 'mountains', 'desert', 'river', 'tropics', //
  'georgia', 'neighbours', 'island', 'people', 'seaside', 'million', 'cultural', 'natural',
];
const continents = {'Europe', 'Asia', 'Africa', 'North America', 'South America', 'Oceania'};

/// Written by hand from a school atlas, not from the script: the cards whose answer is yes. Egypt has three neighbours,
/// as disputed territories are not counted; Australia's islands in the Torres Strait are 9.2 degrees from the equator.
const known = {
  'GEO': 'sea mountains river cultural natural million neighbours',
  'ARM': 'mountains river georgia neighbours cultural million',
  'TUR': 'sea mountains river georgia neighbours people million cultural natural',
  'FRA': 'sea ocean mountains river neighbours people million cultural natural',
  'CHE': 'mountains river neighbours cultural natural',
  'AUT': 'mountains river neighbours million cultural natural',
  'ISL': 'sea ocean island seaside cultural natural',
  'JPN': 'sea ocean mountains island people seaside million cultural natural',
  'EGY': 'sea desert river people million cultural natural',
  'MNG': 'mountains desert river million cultural natural',
  'IND': 'sea ocean equator mountains desert river tropics neighbours people million cultural natural',
  'AUS': 'sea ocean equator desert river people million cultural natural',
  'BRA': 'sea ocean equator river tropics neighbours people million cultural natural',
  'PER': 'sea ocean equator mountains desert river tropics neighbours people seaside million cultural natural',
  'CAN': 'sea ocean mountains river people million cultural natural',
  'NPL': 'mountains river people cultural natural',
};

void main() {
  final data = jsonDecode(File('assets/mystery/countries.json').readAsStringSync()) as Map<String, dynamic>;
  final list = (data['countries'] as List).cast<Map<String, dynamic>>();
  final byId = {for (final c in list) c['id'] as String: c};
  final heritage = jsonDecode(File('assets/mystery/heritage.json').readAsStringSync()) as Map<String, dynamic>;
  final sites = heritage['sites'] as Map<String, dynamic>;
  final world = {
    for (final c in (jsonDecode(File('assets/world.json').readAsStringSync()) as List).cast<Map<String, dynamic>>())
      if (c['en'] != null) c['id'] as String: c,
  };

  test('at least a hundred countries, each once and each on the map', () {
    expect(list.length, greaterThanOrEqualTo(100));
    expect(byId.length, list.length);
    expect(byId.keys.where((id) => !world.containsKey(id)), isEmpty);
  });

  test('every country has every answer; heritage is kept in its own file', () {
    for (final c in list) {
      final id = c['id'] as String;
      for (final card in cards) {
        final home = card == 'cultural' || card == 'natural' ? sites[id] as Map<String, dynamic>? : c;
        expect(home?[card], isA<bool>(), reason: '$id $card');
      }
      expect(c.containsKey('cultural') || c.containsKey('natural'), isFalse, reason: id);
      expect(continents.containsAll((c['continents'] as List).cast<String>()), isTrue, reason: id);
      expect(c['continents'], isNotEmpty, reason: id);
      expect({'N', 'S', 'E', 'W'}.containsAll((c['hemispheres'] as List).cast<String>()), isTrue, reason: id);
      expect((c['hemispheres'] as List).length, inInclusiveRange(2, 4), reason: id);
    }
  });

  test('every capital has its name in both languages', () {
    for (final c in list) {
      final capitals = (c['capitals'] as List).cast<Map<String, dynamic>>();
      expect(capitals, isNotEmpty, reason: '${c['id']}');
      for (final k in capitals) {
        expect(k['en'], matches(RegExp(r'^[A-Z]')), reason: '${c['id']}');
        expect(k['ka'], matches(RegExp(r'^[ა-ჰ \-–.]+$')), reason: '${c['id']} ${k['en']}');
      }
    }
  });

  test('land neighbours are neighbours both ways', () {
    for (final c in list) {
      for (final n in (c['borders'] as List).cast<String>()) {
        expect(world.containsKey(n), isTrue, reason: '${c['id']} $n');
        if (byId[n] != null) expect(byId[n]!['borders'], contains(c['id']), reason: '${c['id']} $n');
      }
      expect(c['neighbours'], (c['borders'] as List).length > 3, reason: '${c['id']}');
      expect(c['georgia'], (c['borders'] as List).contains('GEO'), reason: '${c['id']}');
    }
  });

  test('two borders the source has wrong', () {
    expect(byId['USA']!['borders'], unorderedEquals(['CAN', 'MEX'])); // Guantanamo is not a border with Cuba
    expect(byId['BWA']!['borders'], contains('ZMB')); // 150 metres, with the Kazungula bridge
    expect(byId['ZMB']!['borders'], contains('BWA'));
  });

  test('the answers do not contradict each other', () {
    for (final c in list) {
      final id = c['id'];
      if (c['ocean'] == true) expect(c['sea'], isTrue, reason: '$id');
      if (c['seaside'] == true) expect(c['sea'], isTrue, reason: '$id');
      if (c['island'] == true) expect(c['sea'], isTrue, reason: '$id');
    }
    const landlocked = [
      'AFG', 'ARM', 'AUT', 'AZE', 'BFA', 'BLR', 'BOL', 'BTN', 'BWA', 'CAF', 'CHE', 'CZE', 'ETH', 'HUN', 'KAZ', 'KGZ',
      'LAO', 'LSO', 'LUX', 'MDA', 'MKD', 'MLI', 'MNG', 'NER', 'NPL', 'PRY', 'SRB', 'SVK', 'SWZ', 'TCD', 'TKM', 'UGA',
      'UZB', 'ZMB', 'ZWE', 'SDS', 'RWA', 'BDI', 'MWI', 'TJK', //
    ];
    for (final c in list) {
      expect(c['sea'], !landlocked.contains(c['id']), reason: '${c['id']}');
    }
  });

  test('countries from the school atlas', () {
    known.forEach((id, yes) {
      final c = {...?byId[id], ...?(sites[id] as Map<String, dynamic>?)};
      if (byId[id] == null) return;
      expect(
        {
          for (final k in cards)
            if (c[k] == true) k,
        },
        yes.split(' ').toSet(),
        reason: id,
      );
    });
    expect(known.keys.where(byId.containsKey).length, greaterThanOrEqualTo(14));
  });

  test('Georgia and its transcontinental neighbours count on both continents', () {
    for (final id in ['GEO', 'TUR', 'RUS', 'KAZ']) {
      expect(byId[id]?['continents'], unorderedEquals(['Europe', 'Asia']), reason: id);
    }
    expect(byId['GEO']!['hemispheres'], unorderedEquals(['N', 'E']));
  });

  test('every source is named with its licence, and heritage carries its own', () {
    for (final s in (data['sources'] as List).cast<Map<String, dynamic>>()) {
      expect(s['name'], isNotEmpty);
      expect(s['licence'], isNotEmpty);
      expect(s['url'], startsWith('https://'));
    }
    expect(heritage['licence'], 'CC BY-SA 4.0');
    expect(heritage['source'], contains('UNESCO'));
    expect(heritage['changes'], isNotEmpty);
  });

  test('every country has a flag, and the whole folder is small', () {
    var bytes = File('assets/mystery/countries.json').lengthSync() + File('assets/mystery/heritage.json').lengthSync();
    for (final id in byId.keys) {
      final flag = File('assets/mystery/flags/$id.webp');
      expect(flag.existsSync(), isTrue, reason: id);
      bytes += flag.lengthSync();
    }
    expect(Directory('assets/mystery/flags').listSync().length, list.length);
    expect(bytes, lessThan(600 * 1024));
  });

  test('a landmark, where there is one, has both names', () {
    sites.forEach((id, s) {
      expect(byId.containsKey(id), isTrue, reason: id);
      final l = (s as Map<String, dynamic>)['landmark'] as Map<String, dynamic>?;
      expect(l == null, s['cultural'] == false && s['natural'] == false, reason: id);
      if (l != null) {
        expect(l['en'], isNotEmpty);
        expect(l['ka'], matches(RegExp('[ა-ჰ]')), reason: id);
      }
    });
  });
}

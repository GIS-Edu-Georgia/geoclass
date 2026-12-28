import 'dart:math';

import 'georgia.dart';

/// A natural zone. Its map is a picture named after [id] in the folder of its [ZonePlace].
class Zone {
  final String id, ka, en;

  /// Said after the answer.
  final String factKa, factEn;

  /// Where it lies, for whoever cannot see the map: a screen reader says it instead of the picture.
  final String whereKa, whereEn;

  /// Zones it is easily taken for; the hard level offers them.
  final List<String> near;
  const Zone(
    this.id, {
    required this.ka,
    required this.en,
    required this.factKa,
    required this.factEn,
    required this.whereKa,
    required this.whereEn,
    required this.near,
  });

  String name(String lang) => lang == 'ka' ? ka : en;
  String fact(String lang) => lang == 'ka' ? factKa : factEn;
  String where(String lang) => lang == 'ka' ? whereKa : whereEn;
}

enum ZoneLevel { easy, hard }

/// Whose zones: those of the world (tool/zones/build_zone_maps.py) or of Georgia (tool/zones/build_georgia_zones.py).
enum ZonePlace { world, georgia }

/// Name the zone in colour, or find the named one on the plain map.
enum ZoneMode { guess, find }

/// The map under the zones: grey land, or with its heights, which are a hint.
enum ZoneGround { plain, relief }

/// The zones of the world.
const zones = [
  Zone(
    'taiga',
    ka: 'ტაიგა',
    en: 'Taiga',
    factKa: 'ჩრდილოეთის წიწვოვანი ტყე. ზამთარი გრძელი და ცივია, ზაფხული მოკლე.',
    factEn: 'The conifer forest of the north. The winter is long and cold, the summer short.',
    whereKa: 'ფართო ზოლი კანადასა და ალასკაში, სკანდინავიასა და ციმბირში',
    whereEn: 'a wide belt across Canada and Alaska, Scandinavia and Siberia',
    near: ['tundra', 'broadleaf', 'steppe', 'wetlands'],
  ),
  Zone(
    'tundra',
    ka: 'ტუნდრა',
    en: 'Tundra',
    factKa: 'ცივი, უტყეო მიწა. ნიადაგი სიღრმეში გაყინულია, ამიტომ ხეები თითქმის ვერ იზრდება.',
    factEn: 'Cold land without forest. The ground is frozen underneath, so trees can hardly grow.',
    whereKa: 'ჩრდილოეთ ამერიკისა და ევრაზიის უკიდურესი ჩრდილოეთი, არქტიკის სანაპიროსთან',
    whereEn: 'the far north of North America and Eurasia, along the Arctic coast',
    near: ['taiga', 'ice', 'wetlands', 'steppe'],
  ),
  Zone(
    'mediterranean',
    ka: 'ხმელთაშუაზღვის ტიპის ზონა',
    en: 'Mediterranean zone',
    factKa: 'ცხელი, მშრალი ზაფხული და რბილი, წვიმიანი ზამთარი.',
    factEn: 'Hot, dry summers and mild, rainy winters.',
    whereKa:
        'სამხრეთ ევროპისა და ჩრდილოეთ აფრიკის სანაპირო, კალიფორნიასა და ჩილეს შუა ნაწილში, აფრიკის სამხრეთ კიდესა და ავსტრალიის სამხრეთში',
    whereEn:
        'the coasts of southern Europe and northern Africa, California, central Chile, the southern tip of Africa and the south of '
        'Australia',
    near: ['desert', 'steppe', 'broadleaf', 'savanna'],
  ),
  Zone(
    'rainforest',
    ka: 'ტროპიკული ტენიანი ტყე',
    en: 'Tropical moist forest',
    factKa: 'თბილი, ნოტიო და ხშირი ტყე. მცენარეებისა და ცხოველების უამრავი სახეობა ცხოვრობს.',
    factEn: 'Warm, wet and dense forest. A huge number of plant and animal species live there.',
    whereKa: 'ამაზონი და ბრაზილიის სანაპირო, კონგოს აუზი, მადაგასკარის აღმოსავლეთი, ინდოეთი, სამხრეთ-აღმოსავლეთი აზია',
    whereEn: 'the Amazon and the coast of Brazil, the Congo basin, eastern Madagascar, India and Southeast Asia',
    near: ['savanna', 'wetlands', 'broadleaf', 'reefs'],
  ),
  Zone(
    'equatorial',
    ka: 'ეკვატორული ტყე',
    en: 'Equatorial forest',
    factKa: 'ტროპიკული ტყის ნაწილი ეკვატორთან. უხვად წვიმს თითქმის მთელი წელი.',
    factEn: 'The part of the tropical forest near the equator. It rains a lot almost all year.',
    whereKa: 'ამაზონი, კონგოს აუზი, ინდონეზია და ახალი გვინეა',
    whereEn: 'the Amazon, the Congo basin, Indonesia and New Guinea',
    near: ['savanna', 'wetlands', 'broadleaf', 'reefs'],
  ),
  Zone(
    'desert',
    ka: 'უდაბნო',
    en: 'Desert',
    factKa: 'ნალექი ძალიან ცოტაა. მცენარეები და ცხოველები გვალვას არიან შეგუებული.',
    factEn: 'Very little rain or snow falls. Plants and animals are used to drought.',
    whereKa:
        'აფრიკის ჩრდილოეთი და არაბეთი, ცენტრალური აზია, ავსტრალიის შუაგული, აფრიკის სამხრეთ-დასავლეთი, აშშ-ის '
        'სამხრეთ-დასავლეთი',
    whereEn:
        'northern Africa and Arabia, Central Asia, the middle of Australia, the southwest of Africa and of the USA',
    near: ['steppe', 'savanna', 'mediterranean'],
  ),
  Zone(
    'ice',
    ka: 'მყინვარები',
    en: 'Glaciers',
    factKa: 'თოვლისგან წარმოქმნილი მრავალწლიანი ყინული, რომელიც ნელა მოძრაობს.',
    factEn: 'Ice of many years, made from snow, that moves slowly.',
    whereKa: 'ანტარქტიდა, გრენლანდია, ალასკის, ჰიმალაისა და ანდების მაღალი მთები',
    whereEn: 'Antarctica, Greenland and the high mountains of Alaska, the Himalayas and the Andes',
    near: ['tundra', 'taiga'],
  ),
  Zone(
    'reefs',
    ka: 'მარჯნის რიფები',
    en: 'Coral reefs',
    factKa: 'თბილ, არაღრმა ზღვაში მარჯნების აგებული რიფები. ბევრი თევზის სახლია.',
    factEn: 'Reefs built by corals in warm, shallow sea. They are home to many fish.',
    whereKa:
        'ზღვაში: კარიბის ზღვა, წითელი ზღვა, აფრიკის აღმოსავლეთი სანაპირო, ინდონეზია, ავსტრალიის ჩრდილო-აღმოსავლეთი და '
        'წყნარი ოკეანის კუნძულები',
    whereEn:
        'in the sea: the Caribbean, the Red Sea, the east coast of Africa, Indonesia, the northeast of Australia '
        'and the Pacific islands',
    near: ['wetlands', 'mediterranean'],
  ),
  Zone(
    'savanna',
    ka: 'სავანა',
    en: 'Savanna',
    factKa: 'ბალახიანი ვაკე იშვიათი ხეებით. წვიმიანი და მშრალი სეზონი ენაცვლება.',
    factEn: 'Grassland with scattered trees. A rainy and a dry season take turns.',
    whereKa: 'აფრიკა საჰარის სამხრეთით და აღმოსავლეთით, ბრაზილიის შუაგული, ავსტრალიის ჩრდილოეთი',
    whereEn: 'Africa south of the Sahara and in the east, the middle of Brazil and the north of Australia',
    near: ['steppe', 'desert', 'mediterranean'],
  ),
  Zone(
    'steppe',
    ka: 'სტეპი და პრერია',
    en: 'Steppe and prairie',
    factKa: 'ზომიერი სარტყლის ბალახიანი ვაკე, თითქმის უხეო.',
    factEn: 'Grassland of the temperate belt, almost without trees.',
    whereKa: 'უკრაინიდან ყაზახეთისა და მონღოლეთისკენ, ჩრდილოეთ ამერიკის შუაგული, არგენტინა',
    whereEn: 'from Ukraine to Kazakhstan and Mongolia, the middle of North America and Argentina',
    near: ['savanna', 'desert', 'broadleaf', 'mediterranean'],
  ),
  Zone(
    'wetlands',
    ka: 'ჭაობები',
    en: 'Wetlands',
    factKa: 'წყლით გაჟღენთილი მიწა. ინახავს წყალსა და ნახშირბადს.',
    factEn: 'Land soaked with water. It stores water and carbon.',
    whereKa: 'ბევრი პატარა ადგილი: დასავლეთ ციმბირი, კანადა ჰადსონის ყურესთან, ამაზონი, კონგო, ინდოეთი',
    whereEn: 'many small places: western Siberia, Canada near Hudson Bay, the Amazon, the Congo and India',
    near: ['taiga', 'tundra', 'broadleaf'],
  ),
  Zone(
    'broadleaf',
    ka: 'ფართოფოთლოვანი ტყე',
    en: 'Broadleaf forest',
    factKa: 'ზომიერი სარტყლის ტყე. ხეების უმეტესობას ზამთრისთვის ფოთოლი სცვივა.',
    factEn: 'Forest of the temperate belt. Most of its trees drop their leaves for the winter.',
    whereKa: 'ევროპა, აშშ-ის აღმოსავლეთი, ჩინეთის აღმოსავლეთი, კორეა და იაპონია',
    whereEn: 'Europe, the east of the USA, eastern China, Korea and Japan',
    near: ['taiga', 'steppe', 'mediterranean', 'wetlands'],
  ),
];

/// The large zones everyone learns first.
const _easy = {
  ...{'taiga', 'tundra', 'desert', 'savanna', 'steppe', 'rainforest', 'ice'},
  ...{'ge_colchis', 'ge_dry', 'ge_forest', 'ge_msteppe', 'ge_nival'},
};

List<Zone> allZones(ZonePlace place) => place == ZonePlace.georgia ? georgiaZones : zones;

List<Zone> zonesOf(ZoneLevel level, [ZonePlace place = ZonePlace.world]) => switch (level) {
  ZoneLevel.easy => [...allZones(place).where((z) => _easy.contains(z.id))],
  ZoneLevel.hard => allZones(place),
};

/// Equatorial forest is a part of the tropical one: with both offered, two answers would be right.
bool _clash(Zone a, Zone b) => const {'rainforest', 'equatorial'}.containsAll({a.id, b.id}) && a.id != b.id;

/// One zone on the map and the four to choose from.
typedef ZoneQuestion = ({Zone zone, List<Zone> choices});

/// Every zone of the level once, in random order.
List<ZoneQuestion> zoneQuiz(ZoneLevel level, Random random, [ZonePlace place = ZonePlace.world]) {
  final all = zonesOf(level, place);
  return [
    for (final zone in [...all]..shuffle(random)) (zone: zone, choices: _choices(zone, all, level, random)),
  ];
}

List<Zone> _choices(Zone zone, List<Zone> all, ZoneLevel level, Random random) {
  final others = [...all.where((z) => z.id != zone.id)]..shuffle(random);
  // On the hard level two of the three wrong answers are look-alikes.
  final alike = level == ZoneLevel.hard ? others.where((z) => zone.near.contains(z.id)).take(2) : const <Zone>[];
  final chosen = [zone, ...alike];
  for (final z in others) {
    if (chosen.length == 4) break;
    if (!chosen.contains(z) && !chosen.any((c) => _clash(c, z))) chosen.add(z);
  }
  return chosen..shuffle(random);
}

/// The settings of a new contest on phones, as the server takes them (worker/src/games/zones.ts). Naming has no mode in
/// them, so that apps from before finding still play it; relief is only said when chosen, and older apps show the plain
/// map then. On the map of Georgia the level has a name of its own ('ge_easy'): an app that does not know this map asks
/// to update while it waits for the start, not only when the questions come.
Map<String, dynamic> zonesContest(
  ZoneLevel level,
  Random random, [
  ZoneMode mode = ZoneMode.guess,
  bool relief = false,
  ZonePlace place = ZonePlace.world,
]) => {
  'level': '${place == ZonePlace.georgia ? _ge : ''}${level.name}',
  if (relief) 'relief': true,
  if (mode == ZoneMode.find) 'mode': mode.name,
  'rounds': [
    for (final (:zone, :choices) in zoneQuiz(level, random, place))
      {
        'zone': zone.id,
        if (mode == ZoneMode.guess) 'choices': [for (final c in choices) c.id],
      },
  ],
};

/// The questions of a contest, by their number in it; a zone to be found has no choices. Throws when they come from
/// another version of the game.
List<ZoneQuestion> contestQuestions(Map<String, dynamic> settings) {
  final all = allZones(zonePlaceOf(settings));
  Zone zone(Object? id) => all.firstWhere((z) => z.id == id);
  final find = zoneModeOf(settings) == ZoneMode.find;
  return [
    for (final r in settings['rounds'] as List)
      (
        zone: zone((r as Map)['zone']),
        choices: [
          if (!find)
            for (final c in r['choices'] as List) zone(c),
        ],
      ),
  ];
}

ZoneMode zoneModeOf(Map<String, dynamic> settings) =>
    ZoneMode.values.byName(settings['mode'] as String? ?? ZoneMode.guess.name);

bool zoneReliefOf(Map<String, dynamic> settings) => settings['relief'] == true;

const _ge = 'ge_';

ZonePlace zonePlaceOf(Map<String, dynamic> settings) =>
    '${settings['level']}'.startsWith(_ge) ? ZonePlace.georgia : ZonePlace.world;

ZoneLevel zoneLevelOf(Map<String, dynamic> settings) =>
    ZoneLevel.values.byName((settings['level'] as String).replaceFirst(_ge, ''));

/// The same numbers for the same student after every reload, but others than the neighbour's.
Random randomOf(String participant) {
  var h = 0;
  for (final c in participant.codeUnits) {
    h = (h * 31 + c) & 0x3fffffff;
  }
  return Random(h);
}

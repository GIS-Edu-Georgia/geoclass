import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

const mysteryMinTeams = 2, mysteryMaxTeams = 8, mysteryMaxRounds = 20;

/// The clue cards by group. Two of them ask back: which continent, which hemisphere.
const mysteryCards = {
  'place': ['continent', 'hemisphere', 'sea', 'ocean', 'equator'],
  'nature': ['mountains', 'desert', 'river', 'tropics'],
  'borders': ['georgia', 'neighbours', 'island'],
  'people': ['people', 'seaside', 'million'],
  'heritage': ['cultural', 'natural'],
};
const mysteryContinents = ['Europe', 'Asia', 'Africa', 'North America', 'South America', 'Oceania'];
const mysteryHemispheres = ['N', 'S', 'E', 'W'];

/// What a card asks back, if it does.
List<String>? mysteryChoices(String card) => switch (card) {
  'continent' => mysteryContinents,
  'hemisphere' => mysteryHemispheres,
  _ => null,
};

/// Every card that can be opened: `sea`, `continent:Asia`.
final mysteryAllCards = [
  for (final card in mysteryCards.values.expand((c) => c))
    if (mysteryChoices(card) case final choices?) ...[for (final x in choices) '$card:$x'] else card,
];

/// Where the answers of a card come from.
const mysterySources = {
  'continent': 'Natural Earth, GeoClass',
  'hemisphere': 'Natural Earth',
  'sea': 'Natural Earth',
  'ocean': 'Natural Earth',
  'equator': 'Natural Earth',
  'mountains': 'Natural Earth, GeoClass',
  'desert': 'RESOLVE Ecoregions 2017',
  'river': 'Natural Earth, GeoClass',
  'tropics': 'RESOLVE Ecoregions 2017',
  'georgia': 'Natural Earth',
  'neighbours': 'Natural Earth, GeoNames',
  'island': 'Natural Earth, GeoClass',
  'people': 'GeoNames',
  'seaside': 'GeoNames, Natural Earth',
  'million': 'GeoNames',
  'cultural': 'UNESCO World Heritage Centre',
  'natural': 'UNESCO World Heritage Centre',
};

typedef MysteryName = ({String ka, String en});

/// A country that can be the secret one, with the answer to every card.
class MysteryCountry {
  final String id, iso, ka, en;
  final List<String> continents, hemispheres;
  final List<MysteryName> capitals;
  final Map<String, bool> cards;
  final MysteryName? landmark;
  const MysteryCountry({
    required this.id,
    required this.iso,
    required this.ka,
    required this.en,
    required this.continents,
    required this.hemispheres,
    required this.capitals,
    required this.cards,
    this.landmark,
  });

  String name(String lang) => lang == 'ka' ? ka : en;
  String get flag => 'assets/mystery/flags/$id.webp';

  /// The answer of a card; null if there is no such card.
  bool? answer(String card) => switch (card.split(':')) {
    ['continent', final x] when mysteryContinents.contains(x) => continents.contains(x),
    ['hemisphere', final x] when mysteryHemispheres.contains(x) => hemispheres.contains(x),
    _ => cards[card],
  };
}

MysteryName _name(Map<String, dynamic> x) => (ka: x['ka'] as String, en: x['en'] as String);

/// The heritage has a file and a licence of its own (CC BY-SA 4.0), so it is joined to the rest only here.
List<MysteryCountry> parseMystery(String countries, String heritage, String names) {
  final sites = (jsonDecode(heritage) as Map<String, dynamic>)['sites'] as Map<String, dynamic>;
  final byIso = jsonDecode(names) as Map<String, dynamic>;
  return [
    for (final c in ((jsonDecode(countries) as Map<String, dynamic>)['countries'] as List).cast<Map<String, dynamic>>())
      MysteryCountry(
        id: c['id'] as String,
        iso: c['iso'] as String,
        en: (byIso[c['iso']] as List)[0] as String,
        ka: (byIso[c['iso']] as List)[1] as String,
        continents: (c['continents'] as List).cast<String>(),
        hemispheres: (c['hemispheres'] as List).cast<String>(),
        capitals: [for (final x in c['capitals'] as List) _name(x as Map<String, dynamic>)],
        cards: {
          for (final MapEntry(:key, :value) in c.entries)
            if (value is bool) key: value,
          'cultural': sites[c['id']]['cultural'] as bool,
          'natural': sites[c['id']]['natural'] as bool,
        },
        landmark: switch (sites[c['id']]['landmark']) {
          final Map<String, dynamic> x => _name(x),
          _ => null,
        },
      ),
  ];
}

Future<List<MysteryCountry>>? _countries;

/// The countries, read once. A failed reading is not kept.
Future<List<MysteryCountry>> loadMystery() => _countries ??= () async {
  try {
    final [countries, heritage, names] = await Future.wait([
      rootBundle.loadString('assets/mystery/countries.json'),
      rootBundle.loadString('assets/mystery/heritage.json'),
      rootBundle.loadString('assets/countries.json'),
    ]);
    return parseMystery(countries, heritage, names);
  } catch (_) {
    _countries = null;
    rethrow;
  }
}();

/// One secret for each round, none twice.
List<T> pickSecrets<T>(List<T> from, int rounds, [Random? random]) =>
    ([...from]..shuffle(random ?? Random())).take(rounds).toList();

/// play: the teams ask, open cards and guess. capital: the country is found, its capital is asked once.
/// shown: the country is on the screen. over: no round is left.
enum MysteryPhase { play, capital, shown, over }

/// One move of a round. Of a spoken question only the answer is kept, never its words.
class MysteryStep {
  final int team;

  /// question, card or guess.
  final String kind;

  /// The card opened or the country named.
  final String? what;
  final bool yes;
  const MysteryStep(this.team, this.kind, this.what, this.yes);
}

/// A game as it stands, whoever keeps it: this device ([Mystery]) or the server ([MysteryOnline]).
mixin MysteryState {
  List<String> get teams;
  List<int> get scores;
  int get round;
  int get rounds;
  int get turn;

  /// The team whose turn it is has asked or opened a card.
  bool get acted;
  bool get paused;
  MysteryPhase get phase;

  /// The moves of this round.
  List<MysteryStep> get steps;

  /// Who found the country of this round, and whether the capital too.
  int? get foundBy;
  bool get capitalFound;

  Iterable<MysteryStep> _of(String kind) => steps.where((s) => s.kind == kind);
  int get hints => _of('card').length;

  /// What the right country brings now.
  int get worth => max(2, 5 - hints);

  /// The cards opened and their answers.
  Map<String, bool> get opened => {for (final s in _of('card')) s.what!: s.yes};

  /// The countries named, and wrong.
  Set<String> get wrong => {
    for (final s in _of('guess'))
      if (!s.yes) s.what!,
  };
  MysteryStep? get lastQuestion => _of('question').lastOrNull;
  bool get lastRound => round == rounds - 1;

  /// The teams from the most points to the least; equal ones as they stand.
  List<int> get ranking =>
      [for (var i = 0; i < teams.length; i++) i]
        ..sort((a, b) => scores[a] == scores[b] ? a.compareTo(b) : scores[b].compareTo(scores[a]));
  List<int> get winners => [
    for (final (i, s) in scores.indexed)
      if (s > 0 && s == scores.reduce(max)) i,
  ];
}

/// The game of a session as the server last told it: all of it to the teacher, to a phone without the secret.
class MysteryOnline with MysteryState {
  @override
  final List<String> teams;
  @override
  final List<int> scores;
  @override
  final int round, rounds, turn;
  @override
  final bool acted, paused, capitalFound;
  @override
  final MysteryPhase phase;
  @override
  final List<MysteryStep> steps;
  @override
  final int? foundBy;

  /// How many moves the server has taken. It goes with every move, so one made on an old state is refused.
  final int n;

  /// The country of this round, if this device may know it, and for the teacher those of all the rounds.
  final String? country;
  final List<String> secrets;

  MysteryOnline._(Map<String, dynamic> j, {required this.paused, required this.secrets})
    : teams = (j['teams'] as List).cast<String>(),
      scores = (j['scores'] as List).cast<int>(),
      round = j['round'] as int,
      rounds = j['rounds'] as int? ?? secrets.length,
      turn = j['turn'] as int,
      acted = j['acted'] as bool,
      capitalFound = j['capitalFound'] as bool,
      phase = MysteryPhase.values.byName(j['phase'] as String),
      steps = [
        for (final x in (j['steps'] as List).cast<Map<String, dynamic>>())
          MysteryStep(x['team'] as int, x['kind'] as String, x['what'] as String?, x['yes'] as bool),
      ],
      foundBy = j['foundBy'] as int?,
      n = j['n'] as int,
      country = j['country'] as String? ?? (secrets.isEmpty ? null : secrets[j['round'] as int]);

  /// Null if the settings can't be read: from a newer server, perhaps.
  static MysteryOnline? of(Map<String, dynamic> settings, String status) {
    try {
      final secrets = (settings['secrets'] as List? ?? const []).cast<String>();
      return MysteryOnline._(settings, paused: status != 'open', secrets: secrets);
    } on Object {
      return null;
    }
  }
}

/// The rules. A team asks a question aloud, which is free, or opens a card, which is a clue for everyone; then it may
/// name the country. The first right answer brings 5 points, one less for each clue opened, but at least 2; the
/// capital one more. The same rules are on the server
/// (worker/src/games/mystery.ts): test/fixtures/mystery_rules.json holds both to them.
class Mystery with MysteryState {
  @override
  final List<String> teams;
  final List<MysteryCountry> secrets;

  /// Every country that can be named.
  final Set<String> known;
  @override
  final List<int> scores;
  @override
  int round = 0, turn = 0;
  @override
  bool acted = false, paused = false;
  @override
  var phase = MysteryPhase.play;
  @override
  final steps = <MysteryStep>[];
  @override
  int? foundBy;
  @override
  bool capitalFound = false;

  Mystery(this.teams, this.secrets, this.known)
    : assert(teams.length >= mysteryMinTeams && teams.length <= mysteryMaxTeams),
      assert(secrets.isNotEmpty && secrets.length <= mysteryMaxRounds),
      scores = List.filled(teams.length, 0);

  @override
  int get rounds => secrets.length;
  MysteryCountry get secret => secrets[round];
  void _turnTo(int team) {
    turn = team % teams.length;
    acted = false;
  }

  /// Takes a move, or refuses it and changes nothing.
  bool act(Map<String, dynamic> move) {
    final what = move['do'];
    if (what == 'pause' || what == 'resume') {
      if (paused == (what == 'pause') || phase == MysteryPhase.over) return false;
      paused = !paused;
      return true;
    }
    if (paused) return false;
    switch ((phase, move)) {
      case (MysteryPhase.play, {'do': 'question', 'yes': final bool yes}) when !acted:
        steps.add(MysteryStep(turn, 'question', null, yes));
        acted = true;
      case (MysteryPhase.play, {'do': 'fix'}) when lastQuestion != null:
        final at = steps.lastIndexOf(lastQuestion!), old = steps[at];
        steps[at] = MysteryStep(old.team, old.kind, null, !old.yes);
      case (MysteryPhase.play, {'do': 'card', 'card': final String card}) when !acted && !opened.containsKey(card):
        final answer = secret.answer(card);
        if (answer == null) return false;
        steps.add(MysteryStep(turn, 'card', card, answer));
        acted = true;
      case (MysteryPhase.play, {'do': 'guess', 'country': final String country})
          when acted && known.contains(country) && !wrong.contains(country):
        final right = country == secret.id;
        steps.add(MysteryStep(turn, 'guess', country, right));
        if (right) {
          scores[turn] += worth;
          foundBy = turn;
          phase = MysteryPhase.capital;
        } else {
          _turnTo(turn + 1);
        }
      case (MysteryPhase.play, {'do': 'pass'}):
        _turnTo(turn + 1);
      case (MysteryPhase.capital, {'do': 'capital', 'capital': final String? capital}):
        capitalFound = secret.capitals.any((c) => c.en == capital);
        if (capitalFound) scores[turn]++;
        phase = MysteryPhase.shown;
      case (MysteryPhase.play || MysteryPhase.capital, {'do': 'end'}):
        phase = MysteryPhase.shown;
      case (MysteryPhase.shown, {'do': 'next'}):
        if (lastRound) {
          phase = MysteryPhase.over;
          return true;
        }
        round++;
        steps.clear();
        foundBy = null;
        capitalFound = false;
        _turnTo(round);
        phase = MysteryPhase.play;
      default:
        return false;
    }
    return true;
  }
}

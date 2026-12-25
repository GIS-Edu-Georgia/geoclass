import 'dart:math';

import 'package:flutter/widgets.dart';

import 'turning.dart';

/// The two turned games as a contest on the students' own devices: everyone gets the same mixed maps, and the server
/// does the turns again and gives the points (worker/src/games/turning.ts).

/// The server takes no more turns than this in one answer.
const maxContestMoves = 500;

const maxContestRounds = 5;

/// What a contest puts around the map of a round.
class ContestFrame {
  /// The round and the time left.
  final Widget header;

  /// In place of the buttons once the round is over: the points and the way on.
  final Widget result;

  /// The round was handed in, so nothing turns any more.
  final bool over;

  /// After each turn, undo or new start.
  final VoidCallback onChanged;

  /// The place the student thinks it is; only in the round map.
  final ValueChanged<String>? onPick;
  const ContestFrame({
    required this.header,
    required this.result,
    required this.over,
    required this.onChanged,
    this.onPick,
  });
}

/// One round of the round map.
class RingsRound {
  final RingPlace place;
  final List<RingPlace> choices;
  final RingsGame game;
  const RingsRound(this.place, this.choices, this.game);
}

/// The settings of a new contest with the names, as the server takes them.
Map<String, dynamic> namesContest(
  NamesMap map,
  NamesKind kind,
  TurningLevel level,
  int rounds,
  Random random, {
  String? region,
}) {
  final triples = [for (final p in map.points) p.places];
  return {
    'level': level.name,
    'kind': kind.name,
    if (kind == NamesKind.municipalities) 'region': region,
    'places': [for (final p in map.places) p.id],
    'triples': triples,
    'rounds': [
      for (var i = 0; i < rounds; i++) {'at': NamesGame.mixed(map.places.length, triples, level.turns, random).at},
    ],
  };
}

/// The settings of a new contest with the round map: another place in each round.
Map<String, dynamic> ringsContest(List<RingPlace> places, TurningLevel level, int rounds, Random random) {
  final chosen = [...places]..shuffle(random);
  return {
    'level': level.name,
    'rounds': [
      for (final p in chosen.take(rounds))
        {
          'place': p.id,
          'choices': ([
            p,
            ...([...places.where((o) => o.id != p.id)]..shuffle(random)).take(3),
          ]..shuffle(random)).map((o) => o.id).toList(),
          'at': RingsGame.mixed(level, random).at,
        },
    ],
  };
}

TurningLevel levelOf(Map<String, dynamic> settings) => TurningLevel.values.byName(settings['level'] as String);

/// The clock the server keeps in the settings.
int? startOf(Map<String, dynamic> settings) => (settings['startedAt'] as num?)?.toInt();
int? endOf(Map<String, dynamic> settings) => (settings['endsAt'] as num?)?.toInt();

/// One student's round, as the teacher's page gets it.
class ContestRow {
  final String participantId;
  final int round, score, moves, createdAt;
  const ContestRow(this.participantId, this.round, this.score, this.moves, this.createdAt);

  static ContestRow? of(Map<String, dynamic> j) {
    try {
      return ContestRow(
        j['participantId'] as String,
        (j['round'] as num).toInt(),
        (j['score'] as num).toInt(),
        ((j['answer'] as Map<String, dynamic>)['moves'] as List? ?? const []).length, // the zones have none
        (j['createdAt'] as num).toInt(),
      );
    } on Object {
      return null;
    }
  }
}

/// A student's place in the contest.
class ContestRank {
  final String participantId;
  final int score, rounds, moves;

  /// From the start of the clock to the last round handed in; null when the clock was started again since.
  final int? seconds;
  const ContestRank(this.participantId, this.score, this.rounds, this.moves, this.seconds);
}

/// Most points first; with equal points, who handed in the last round sooner. The moves are shown, but don't count.
List<ContestRank> contestRanks(List<ContestRow> rows, int? startedAt) {
  final of = <String, List<ContestRow>>{};
  for (final r in rows) {
    (of[r.participantId] ??= []).add(r);
  }
  final last = {for (final e in of.entries) e.key: e.value.map((r) => r.createdAt).reduce(max)};
  int sum(String id, int Function(ContestRow) what) => of[id]!.map(what).reduce((a, b) => a + b);
  return [
    for (final id in of.keys)
      ContestRank(
        id,
        sum(id, (r) => r.score),
        of[id]!.length,
        sum(id, (r) => r.moves),
        startedAt == null || last[id]! < startedAt ? null : last[id]! - startedAt,
      ),
  ]..sort((a, b) {
    final points = b.score.compareTo(a.score);
    return points != 0 ? points : last[a.participantId]!.compareTo(last[b.participantId]!);
  });
}

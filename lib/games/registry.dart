import 'package:flutter/material.dart';

import 'aerial.dart';
import 'emergency.dart';
import 'least_cost.dart';
import 'mountains.dart';
import 'mystery.dart';
import 'order.dart';
import 'game.dart';
import 'hydro.dart';
import 'profile.dart';
import 'rivers.dart';
import 'slope.dart';
import 'spin.dart';
import 'thematic.dart';
import 'timelapse.dart';
import 'travel.dart';
import 'turning.dart';
import 'viewshed.dart';
import 'watershed.dart';
import 'zones.dart';

final Map<String, GameModule> _modules = {
  for (final g in const <GameModule>[TravelGame(), AerialGame(), ProfileGame(), SlopeGame(), ViewshedGame(), WatershedGame(), HydroGame(), LeastCostGame(), ThematicGame(), EmergencyGame(), TimelapseGame(), OrderGame(), TurningGame(), RingsGameModule(), ZonesGame(), MountainsGame(), MysteryGame(), RiversGame(), SpinGame()]) g.id: g,
};

/// Adds a game. A new game is one module and one line in the list above; tests add their own.
void registerGame(GameModule module) => _modules[module.id] = module;

/// The module of a game, or null for a game still handled directly in the pages.
GameModule? gameModule(String id) => _modules[id];

/// The games a teacher can pick from, in this order, then any other registered game.
const _order = ['travel', 'coordinates', 'aerial', 'evidence', 'mapping', 'cards', 'plates', 'puzzle', 'layout', 'profile', 'slope', 'viewshed', 'watershed', 'hydro', 'least-cost', 'thematic', 'emergency', 'timelapse', 'order', 'turning', 'rings', 'zones', 'mountains', 'mystery', 'rivers', 'spin'];

List<String> pickableGames() => [..._order, ..._modules.keys.where((id) => !_order.contains(id))];

/// Games of one screen: in the teacher's list beside the others, but played right there, without a session.
const screenGames = ['duel'];

IconData gameIcon(String id) =>
    gameModule(id)?.icon ??
    switch (id) {
      'coordinates' => Icons.my_location,
      'mapping' => Icons.draw,
      'cards' => Icons.style,
      'evidence' => Icons.receipt_long,
      'plates' => Icons.palette_outlined,
      'puzzle' => Icons.extension,
      'layout' => Icons.map_outlined,
      'duel' => Icons.public,
      _ => Icons.travel_explore,
    };

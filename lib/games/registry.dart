import 'package:flutter/material.dart';

import 'aerial.dart';
import 'emergency.dart';
import 'least_cost.dart';
import 'game.dart';
import 'hydro.dart';
import 'profile.dart';
import 'slope.dart';
import 'thematic.dart';
import 'timelapse.dart';
import 'travel.dart';
import 'viewshed.dart';
import 'watershed.dart';

final Map<String, GameModule> _modules = {
  for (final g in const <GameModule>[TravelGame(), AerialGame(), ProfileGame(), SlopeGame(), ViewshedGame(), WatershedGame(), HydroGame(), LeastCostGame(), ThematicGame(), EmergencyGame(), TimelapseGame()]) g.id: g,
};

/// Adds a game. A new game is one module and one line in the list above; tests add their own.
void registerGame(GameModule module) => _modules[module.id] = module;

/// The module of a game, or null for a game still handled directly in the pages.
GameModule? gameModule(String id) => _modules[id];

/// The games a teacher can pick from, in this order, then any other registered game.
const _order = ['travel', 'coordinates', 'aerial', 'evidence', 'mapping', 'cards', 'plates', 'puzzle', 'puzzle-hex', 'layout', 'profile', 'slope', 'viewshed', 'watershed', 'hydro', 'least-cost', 'thematic', 'emergency', 'timelapse'];

/// Cards in the list that open another game's setup with one of its variants chosen: the session is of that game.
const _variants = {'puzzle-hex': 'puzzle'};

/// The game a session is created as, for a card picked from the list.
String sessionGame(String picked) => _variants[picked] ?? picked;

List<String> pickableGames() => [..._order, ..._modules.keys.where((id) => !_order.contains(id))];

IconData gameIcon(String id) =>
    gameModule(id)?.icon ??
    switch (id) {
      'coordinates' => Icons.my_location,
      'mapping' => Icons.draw,
      'cards' => Icons.style,
      'evidence' => Icons.receipt_long,
      'plates' => Icons.palette_outlined,
      'puzzle' => Icons.extension,
      'puzzle-hex' => Icons.hexagon_outlined,
      'layout' => Icons.map_outlined,
      _ => Icons.travel_explore,
    };

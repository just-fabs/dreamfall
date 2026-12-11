import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';

/// Startschwierigkeit aus dem Alter (ux-spec 8.7.1): 4 → R0 … 9 → R5, je
/// Minigame (Lichter aus: 8.1.6). Danach passt sich jedes Minigame an
/// (DifficultyTracker). Ersetzt die drei Stufen aus 3.13.
Map<MinigameType, int> startSchwierigkeit(int alter) => startRaenge(alter);

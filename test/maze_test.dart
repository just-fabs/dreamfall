import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Maze.generate', () {
    test('jede Zelle ist vom Start aus erreichbar', () {
      for (var seed = 0; seed < 200; seed++) {
        final maze = Maze.generate(width: 6, height: 10, seed: seed);
        final dist = maze.distancesFrom(maze.start);
        expect(dist.length, maze.width * maze.height, reason: 'seed $seed');
      }
    });

    test('Ausgang liegt in der oberen Reihe und ist erreichbar', () {
      for (var seed = 0; seed < 200; seed++) {
        final maze = Maze.generate(width: 8, height: 12, seed: seed);
        expect(maze.exit.y, maze.height - 1);
        expect(maze.isReachable(maze.start, maze.exit), isTrue);
      }
    });

    test('Durchgänge: zusammenhängend, genau Zellen − 1 (G6)', () {
      for (var seed = 0; seed < 50; seed++) {
        final maze = Maze.generate(width: 7, height: 9, seed: seed);
        final zellen = maze.width * maze.height;
        expect(maze.passageCount, zellen - 1, reason: 'seed $seed');
      }
    });

    test('gleicher Seed ergibt gleiches Labyrinth', () {
      final a = Maze.generate(width: 6, height: 6, seed: 7);
      final b = Maze.generate(width: 6, height: 6, seed: 7);
      expect(a.exit, b.exit);
      for (var y = 0; y < 6; y++) {
        for (var x = 0; x < 6; x++) {
          for (final d in Direction.values) {
            expect(a.isOpen(Cell(x, y), d), b.isOpen(Cell(x, y), d));
          }
        }
      }
    });

    test('zu kleine Größe wirft einen Fehler', () {
      expect(() => Maze.generate(width: 1, height: 5), throwsArgumentError);
    });
  });
}

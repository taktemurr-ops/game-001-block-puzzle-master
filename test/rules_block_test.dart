// QA kural testleri (Blok Bulmaca / Blok Sudoku). Kaynak: türün yaygın
// kuralları (Block Blast / Woodoku): parça ızgaraya sığıyorsa konur, dolu
// satır/sütun (Blok Sudoku'da 3x3 kutu da) aynı anda temizlenir, üç parça
// bitince yeni üçlü gelir, hiçbir parça sığmazsa oyun biter.
import 'package:flutter_test/flutter_test.dart';
import 'package:game_001_block_puzzle_master/game/block_engine.dart';
import 'package:game_001_block_puzzle_master/game/rules.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/core/rng.dart';

BlockLevel board(int size, {int box = 0, List<int>? cells, Map<int, int> bombs = const {}, Set<int> gems = const {}, BlockGoal goal = const BlockGoal(GoalType.score, 100000), bool zen = false}) =>
    BlockLevel(
      size: size,
      cells: cells ?? List.filled(size * size, Cell.empty),
      gems: gems,
      bombs: bombs,
      goal: goal,
      moveLimit: 0,
      timeLimit: 0,
      seed: 42,
      difficulty: 3,
      zen: zen,
      aiMoves: 0,
      box: box,
    );

BlockPiece shape(int s) => BlockPiece(s, kShapes[s], 1);

void main() {
  test('tek satır temizliği: parça boyu + 10·n² puan, satır boşalır', () {
    final cells = List.filled(64, Cell.empty);
    for (var x = 0; x < 7; x++) {
      cells[x] = 1; // üst satırın 7 hücresi dolu
    }
    cells[63] = 1; // tam temizlik bonusu girmesin
    final g = BlockGame(board(8, cells: cells));
    g.tray[0] = shape(0); // tek kare
    final r = g.place(0, 7, 0);
    expect(r.lines, 1);
    expect(r.points, 1 + 10);
    expect(g.score, 11);
    expect([for (var x = 0; x < 8; x++) g.cells[x]].every((v) => v == Cell.empty), isTrue);
    expect(g.combo, 1);
  });

  test('satır + sütun aynı anda: n=2 → 10·4 puan, kesişim bir kez temizlenir', () {
    final cells = List.filled(64, Cell.empty);
    for (var k = 1; k < 8; k++) {
      cells[k] = 1; // satır 0, x=1..7
      cells[k * 8] = 1; // sütun 0, y=1..7
    }
    cells[63] = 1;
    final g = BlockGame(board(8, cells: cells));
    g.tray[0] = shape(0);
    final r = g.place(0, 0, 0);
    expect(r.lines, 2);
    expect(r.points, 1 + 40);
    expect(g.cells[1], Cell.empty);
    expect(g.cells[8], Cell.empty);
    expect(g.cells[63], 1);
  });

  test('tam temizlik bonusu +300', () {
    final cells = List.filled(64, Cell.empty);
    for (var x = 0; x < 7; x++) {
      cells[x] = 1;
    }
    final g = BlockGame(board(8, cells: cells));
    g.tray[0] = shape(0);
    final r = g.place(0, 7, 0);
    expect(g.cells.every((v) => v == Cell.empty), isTrue);
    expect(r.points, 1 + 10 + 300);
  });

  test('kombo: art arda temizlikte (combo-1)·10·n eklenir, temizliksiz hamle sıfırlar', () {
    final cells = List.filled(64, Cell.empty);
    for (var x = 0; x < 7; x++) {
      cells[x] = 1;
      cells[8 + x] = 1;
    }
    cells[63] = 1; // tam temizlik bonusu girmesin
    final g = BlockGame(board(8, cells: cells));
    g.tray[0] = shape(0);
    g.tray[1] = shape(0);
    g.tray[2] = shape(0);
    expect(g.place(0, 7, 0).points, 11);
    expect(g.place(1, 7, 1).points, 1 + 10 + 10, reason: 'kombo 2');
    expect(g.combo, 2);
    g.tray[2] = shape(0);
    g.place(2, 3, 4);
    expect(g.combo, 0);
  });

  test('Blok Sudoku: dolu 3x3 kutu temizlenir ve satır gibi sayılır', () {
    final cells = List.filled(81, Cell.empty);
    for (final i in [0, 1, 2, 9, 10, 11, 18, 19]) {
      cells[i] = 1;
    }
    final g = BlockGame(board(9, box: 3, cells: cells));
    g.tray[0] = shape(0);
    final r = g.place(0, 2, 2);
    expect(r.lines, 1);
    expect([0, 1, 2, 9, 10, 11, 18, 19, 20].every((i) => g.cells[i] == Cell.empty), isTrue);
  });

  test('buz iki temizlik ister; taş temizlenince kalkar', () {
    final cells = List.filled(64, Cell.empty);
    for (var x = 0; x < 7; x++) {
      cells[x] = 1;
    }
    cells[3] = Cell.ice2;
    cells[5] = Cell.stone;
    final g = BlockGame(board(8, cells: cells));
    g.tray[0] = shape(0);
    g.place(0, 7, 0);
    expect(g.cells[3], Cell.ice1);
    expect(g.cells[5], Cell.empty);
  });

  test('geçersiz yerleşim reddedilir (taşma, çakışma)', () {
    final g = BlockGame(board(8));
    g.tray[0] = shape(17); // 5'li yatay
    expect(g.canPlace(g.tray[0]!, 4, 0), isFalse);
    expect(g.canPlace(g.tray[0]!, 3, 0), isTrue);
    expect(() => g.place(0, 4, 0), throwsStateError);
    g.place(0, 3, 0);
    g.tray[1] = shape(0);
    expect(g.canPlace(g.tray[1]!, 3, 0), isFalse);
  });

  test('üç parça bitince yeni üçlü; hiçbir parça sığmazsa kayıp, zen kipinde kayıp yok', () {
    final g = BlockGame(board(8));
    for (var t = 0; t < 3; t++) {
      g.tray[t] = shape(0);
    }
    g.place(0, 0, 0);
    g.place(1, 2, 0);
    expect(g.tray.where((p) => p != null).length, 1);
    g.place(2, 4, 0);
    expect(g.tray.every((p) => p != null), isTrue);
    // dama tahtası: 1 hücrelik boşluklar, büyük parçalar sığmaz
    final cells = [for (var i = 0; i < 64; i++) ((i % 8) + (i ~/ 8)).isEven ? 1 : Cell.empty];
    final g2 = BlockGame(board(8, cells: cells));
    g2.tray = [shape(9), shape(10), shape(20)];
    expect(g2.hasMove, isFalse);
    expect(g2.lost, isTrue);
    final g3 = BlockGame(board(8, cells: cells, zen: true));
    g3.tray = [shape(9), shape(10), shape(20)];
    expect(g3.lost, isFalse);
  });

  test('bomba: sayaç her hamlede azalır, sıfırda patlar; temizlenen bomba kalkar', () {
    final g = BlockGame(board(8, bombs: {63: 2}, cells: List.filled(64, Cell.empty)..[63] = 1));
    g.tray = [shape(0), shape(0), shape(0)];
    g.place(0, 0, 0);
    expect(g.exploded, isFalse);
    g.place(1, 2, 2);
    expect(g.exploded, isTrue);
    expect(g.lost, isTrue);
  });

  test('geri al ve kayıt: aynı parça akışı (deterministik)', () {
    final rules = BlockRules();
    final planner = LevelPlanner(gameId: rules.gameId, optionalMechanics: rules.optionalMechanics);
    final lv = rules.finalize(rules.build(planner.spec(40)));
    final g = BlockGame(lv);
    final r = SeededRandom(5);
    for (var k = 0; k < 25 && !g.lost && !g.won; k++) {
      final m = g.bestMove()!;
      final snap = g.serialize();
      g.place(m.tray, m.x, m.y);
      final after = g.serialize();
      if (r.chance(0.3)) {
        g.undo();
        expect(g.serialize(), snap);
        g.place(m.tray, m.x, m.y);
        expect(g.serialize(), after, reason: 'geri al + aynı hamle aynı sonucu verir');
      }
      final back = BlockGame.restore(lv, g.serialize());
      expect(back.serialize(), g.serialize());
    }
  });

  test('bot yüzlerce bölümde: puan negatif değil, kural dışı hamle yok, bölüm hedefi ulaşılabilir', () {
    final rules = BlockRules();
    final sudoku = BlockRules(sudoku: true, id: 'oyun-blok-sudoku');
    for (final rr in [rules, sudoku]) {
      final planner = LevelPlanner(gameId: rr.gameId, optionalMechanics: rr.optionalMechanics);
      var wins = 0;
      for (var l = 1; l <= 120; l += 1) {
        final gl = rr.build(planner.spec(l));
        expect(gl.validation.ok, isTrue);
        final lv = rr.finalize(gl);
        final g = BlockGame(lv);
        var guard = 0;
        while (!g.won && !g.lost && guard++ < 400) {
          final m = g.bestMove();
          expect(m, isNotNull, reason: 'hamle var ama bot bulamadı');
          expect(g.canPlace(g.tray[m!.tray]!, m.x, m.y), isTrue);
          final before = g.score;
          g.place(m.tray, m.x, m.y);
          expect(g.score, greaterThanOrEqualTo(before));
        }
        if (g.won) wins++;
        if (lv.goal.target > 0) {
          // doğrulamadaki yapay zekâ aynı akışla kazandı; hamle sınırı ona göre
          if (lv.moveLimit > 0) expect(lv.moveLimit, greaterThanOrEqualTo(lv.aiMoves));
        }
      }
      // ignore: avoid_print
      print('QA ${rr.gameId}: bot 120 bölümün $wins tanesini kazandı');
      expect(wins, greaterThan(100));
    }
  });
}

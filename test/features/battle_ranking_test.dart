import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/room.dart';
import 'package:pilgi_card_battle/features/battle/battle_repository.dart';
import 'package:pilgi_card_battle/features/battle/battle_result.dart';
import 'package:pilgi_card_battle/features/battle/battle_rules.dart';

BattleAnswer _a(String uid, int round, bool correct, [int ms = 0]) =>
    BattleAnswer(
      uid: uid,
      round: round,
      choice: correct ? 'O' : 'X',
      correct: correct,
      elapsedMs: ms,
    );

Room _room(Map<String, int> scores, {Map<String, String> names = const {}}) =>
    Room(
      id: 'r',
      code: 'ABC234',
      hostId: 'a',
      subjectId: 's',
      name: '방',
      status: RoomStatus.finished,
      players: {
        for (final e in scores.entries)
          e.key: RoomPlayer(nickname: e.key.toUpperCase(), score: e.value),
      },
      memberNames: names,
      createdAt: DateTime(2026, 12, 11),
    );

void main() {
  test('답안으로 다시 계산한 점수 = 제출할 때 규칙 (콤보 포함)', () {
    final answers = [
      _a('a', 0, true),
      _a('a', 1, true),
      _a('a', 2, false),
      _a('b', 0, false),
    ];
    final s = scoresFromAnswers(answers);
    final full = BattleRules.answerScore(correct: true, elapsedMs: 0);
    expect(s['a'], full + full + BattleRules.comboBonus);
    expect(s['b'], 0);
  });

  test('라운드 순서가 섞여 와도 같은 점수', () {
    final a = scoresFromAnswers([_a('a', 1, true), _a('a', 0, true)]);
    final b = scoresFromAnswers([_a('a', 0, true), _a('a', 1, true)]);
    expect(a, b);
  });

  test('끝난 방에 다시 들어와 players 점수가 0이 돼도 순위는 답안 기준', () {
    // 둘 다 결과 화면을 나갔다 다시 들어옴 → players 점수 0
    final room = _room({'a': 0, 'b': 0});
    final ranked = resultRanking(room, [_a('a', 0, true), _a('b', 0, false)]);
    expect(ranked.first.uid, 'a');
    expect(ranked.first.score, greaterThan(0));
    expect(ranked.last.score, 0);
  });

  test('답을 냈지만 대기실에 없는 사람도 이름표로 순위에 남는다', () {
    final room = _room({'b': 0}, names: {'a': '친구A'});
    final ranked = resultRanking(room, [_a('a', 0, true)]);
    expect(ranked.map((r) => r.uid), ['a', 'b']);
    expect(ranked.first.nickname, '친구A');
  });

  test('답안이 아직 안 왔으면 players 점수 그대로', () {
    final ranked = resultRanking(_room({'a': 300, 'b': 900}), const []);
    expect(ranked.map((r) => r.uid), ['b', 'a']);
    expect(ranked.first.score, 900);
  });
}

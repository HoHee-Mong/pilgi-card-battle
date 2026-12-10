import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/room.dart';
import 'package:pilgi_card_battle/features/bank/bank_repository.dart';
import 'package:pilgi_card_battle/features/bank/question_picker.dart';

BankEntry _e(String id, {int votes = 0, int week = 1, bool excluded = false}) =>
    BankEntry(
      cardId: id,
      addedBy: 'u',
      addedByNickname: 'n',
      week: week,
      voteCount: votes,
      addedAt: DateTime(2026, 12, 1),
      excluded: excluded,
    );

/// 표 수가 서로 다른 n개 (c0이 가장 많음)
List<BankEntry> _ranked(int n) => [
  for (var i = 0; i < n; i++) _e('c$i', votes: n - i),
];

Set<String> _ids(List<BankEntry> l) => {for (final e in l) e.cardId};

void main() {
  test('상위 문제 수: 10→7, 20→14, 30→21', () {
    expect(topSlots(10, PickRatio.standard), 7);
    expect(topSlots(20, PickRatio.standard), 14);
    expect(topSlots(30, PickRatio.standard), 21);
    expect(topSlots(5, PickRatio.standard), 4);
    expect(topSlots(10, PickRatio.topOnly), 10);
  });

  for (final count in [10, 20, 30]) {
    test('$count문제: 상위 풀 70% + 하위 풀 30%, 중복 없음', () {
      final pool = _ranked(count * 3); // 상위 풀 = 앞 절반
      final half = (pool.length + 1) ~/ 2;
      final upper = _ids(pool.sublist(0, half));
      final picked = pickBalanced(pool, count: count, random: Random(1));
      expect(picked.length, count);
      expect(_ids(picked).length, count, reason: '중복 없음');
      final fromUpper = picked.where((e) => upper.contains(e.cardId)).length;
      expect(fromUpper, topSlots(count, PickRatio.standard));
      expect(
        picked.length - fromUpper,
        count - topSlots(count, PickRatio.standard),
      );
      // 상위 몫은 투표 많은 순 맨 앞부터
      expect(
        _ids(picked).containsAll({for (var i = 0; i < fromUpper; i++) 'c$i'}),
        isTrue,
      );
    });
  }

  test('결과는 투표 많은 순으로 정렬', () {
    final picked = pickBalanced(_ranked(40), count: 10, random: Random(3));
    for (var i = 1; i < picked.length; i++) {
      expect(picked[i - 1].voteCount >= picked[i].voteCount, isTrue);
    }
  });

  test('전체가 요청보다 적으면 있는 것만, 중복 없이', () {
    final picked = pickBalanced(_ranked(6), count: 10);
    expect(picked.length, 6);
    expect(_ids(picked).length, 6);
  });

  test('하위 풀이 모자라면 상위에서 보충 (전체 = 요청 수 + 1)', () {
    final picked = pickBalanced(_ranked(11), count: 10, random: Random(2));
    expect(picked.length, 10);
    expect(_ids(picked).length, 10);
  });

  test('투표가 하나도 없어도 뽑힌다', () {
    final pool = [for (var i = 0; i < 25; i++) _e('z$i')];
    final picked = pickBalanced(pool, count: 10, random: Random(5));
    expect(picked.length, 10);
    expect(_ids(picked).length, 10);
  });

  test('모두 같은 표 수면 무작위로 섞여서 매번 같지 않다', () {
    final pool = [for (var i = 0; i < 30; i++) _e('s$i', votes: 2)];
    final a = _ids(pickBalanced(pool, count: 10, random: Random(1)));
    final b = _ids(pickBalanced(pool, count: 10, random: Random(99)));
    expect(a.length, 10);
    expect(a == b, isFalse);
  });

  test('출제 제외 문제는 빠진다', () {
    final pool = [
      ..._ranked(12),
      _e('x1', votes: 100, excluded: true),
      _e('x2', votes: 0, excluded: true),
    ];
    final picked = pickBalanced(pool, count: 10, random: Random(4));
    expect(picked.any((e) => e.excluded), isFalse);
    expect(picked.length, 10);
  });

  test('출제 제외가 많아 남은 문제가 적으면 남은 것만', () {
    final pool = [
      for (var i = 0; i < 8; i++) _e('x$i', votes: i, excluded: true),
      _e('ok1', votes: 1),
      _e('ok2'),
    ];
    expect(_ids(pickBalanced(pool, count: 10)), {'ok1', 'ok2'});
  });

  test('범위(주차) 밖은 빠지고, 검수 안 된(usable 밖) 카드도 빠진다', () {
    final pool = [
      _e('w3a', week: 3, votes: 5),
      _e('w3b', week: 3, votes: 1),
      _e('w4', week: 4, votes: 9),
      _e('draft', week: 3, votes: 7),
    ];
    final picked = pickBalanced(
      pool,
      count: 10,
      weeks: [3],
      usable: {'w3a', 'w3b', 'w4'},
    );
    expect(_ids(picked), {'w3a', 'w3b'});
  });

  test('같은 cardId가 두 번 들어와도 한 번만', () {
    final pool = [_e('dup', votes: 3), _e('dup', votes: 3), _e('b')];
    expect(pickBalanced(pool, count: 5).length, 2);
  });

  test('0문제 요청이나 빈 문제은행', () {
    expect(pickBalanced(_ranked(5), count: 0), isEmpty);
    expect(pickBalanced(const [], count: 10), isEmpty);
  });

  test('topVoted(모의고사)도 출제 제외를 뺀다', () {
    final pool = [_e('a', votes: 9, excluded: true), _e('b', votes: 1)];
    expect(BankRepository.pickTopVoted(pool, limit: 10).map((e) => e.cardId), [
      'b',
    ]);
  });
}

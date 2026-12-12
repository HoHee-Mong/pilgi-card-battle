import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/card.dart';
import 'package:pilgi_card_battle/core/models/room.dart';
import 'package:pilgi_card_battle/features/mock_exam/mock_pick.dart';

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

QuizCard _c(
  String id, {
  CardType type = CardType.mcq,
  CardDifficulty difficulty = CardDifficulty.normal,
  CardStatus status = CardStatus.verified,
}) => QuizCard.sample().copyWith(
  id: id,
  type: type,
  difficulty: difficulty,
  status: status,
);

void main() {
  group('allocateByWeek', () {
    test('비율대로 나눈다 (1:2:3, 12문항 → 2/4/6)', () {
      final r = allocateByWeek(
        count: 12,
        weights: {1: 1, 2: 2, 3: 3},
        available: {1: 50, 2: 50, 3: 50},
      );
      expect(r, {1: 2, 2: 4, 3: 6});
    });

    test('합은 항상 문항 수 (나머지 처리)', () {
      final r = allocateByWeek(
        count: 10,
        weights: {1: 1, 2: 1, 3: 1},
        available: {1: 9, 2: 9, 3: 9},
      );
      expect(r.values.fold<int>(0, (a, b) => a + b), 10);
    });

    test('주차 문제가 모자라면 다른 주차로 돌린다', () {
      final r = allocateByWeek(
        count: 10,
        weights: {1: 3, 2: 1},
        available: {1: 2, 2: 20},
      );
      expect(r, {1: 2, 2: 8});
    });

    test('전체가 모자라면 있는 만큼만', () {
      final r = allocateByWeek(
        count: 30,
        weights: {1: 1, 2: 1},
        available: {1: 3, 2: 4},
      );
      expect(r, {1: 3, 2: 4});
    });
  });

  group('mockCandidates', () {
    final entries = [
      _e('a'),
      _e('b'),
      _e('c'),
      _e('d', excluded: true),
      _e('e'),
      _e('f', week: 2),
    ];
    final cards = {
      'a': _c('a'),
      'b': _c('b', type: CardType.ox),
      'c': _c('c', difficulty: CardDifficulty.hard),
      'd': _c('d'),
      'e': _c('e', status: CardStatus.draft),
      'f': _c('f'),
    };

    test('유형·난이도·출제 제외·검수·범위로 거른다', () {
      final got = mockCandidates(
        entries,
        cards,
        const MockSettings(
          count: 10,
          weeks: {1},
          types: {CardType.mcq},
          difficulties: {CardDifficulty.normal},
        ),
      ).map((e) => e.cardId);
      expect(got, ['a']);
    });

    test('기본 설정은 모두 포함 (출제 제외·초안만 빠짐)', () {
      final got = mockCandidates(
        entries,
        cards,
        const MockSettings(count: 10),
      ).map((e) => e.cardId).toSet();
      expect(got, {'a', 'b', 'c', 'f'});
    });

    test('카드 본문이 없는 항목은 빠진다', () {
      final got = mockCandidates(
        [_e('zz')],
        cards,
        const MockSettings(count: 10),
      );
      expect(got, isEmpty);
    });
  });

  group('pickMockQuestions', () {
    final entries = [
      for (var i = 0; i < 20; i++) _e('w1-$i', votes: 20 - i, week: 1),
      for (var i = 0; i < 20; i++) _e('w2-$i', votes: 20 - i, week: 2),
    ];
    final cards = {for (final e in entries) e.cardId: _c(e.cardId)};

    test('주차 비율을 지킨다 (많이:적게 = 3:1, 8문항 → 6/2)', () {
      final got = pickMockQuestions(
        entries,
        cards,
        const MockSettings(count: 8, weekWeights: {1: 3, 2: 1}),
        random: Random(1),
      );
      expect(got.where((e) => e.week == 1).length, 6);
      expect(got.where((e) => e.week == 2).length, 2);
    });

    test('중복 없고 투표 많은 순', () {
      final got = pickMockQuestions(
        entries,
        cards,
        const MockSettings(count: 10, weekWeights: {1: 2, 2: 2}),
        random: Random(2),
      );
      expect(got.map((e) => e.cardId).toSet().length, got.length);
      for (var i = 1; i < got.length; i++) {
        expect(got[i - 1].voteCount >= got[i].voteCount, isTrue);
      }
    });

    test('비율 없이 고르면 70/30으로 하위 문제도 섞인다', () {
      final got = pickMockQuestions(
        entries,
        cards,
        const MockSettings(count: 10),
        random: Random(3),
      );
      expect(got.length, 10);
      // 하위 절반(표 10 이하)에서 3문제
      expect(got.where((e) => e.voteCount <= 10).length, 3);
    });

    test('문제가 모자라면 있는 만큼만', () {
      final got = pickMockQuestions(
        entries.take(5),
        cards,
        const MockSettings(count: 10),
      );
      expect(got.length, 5);
    });
  });
}

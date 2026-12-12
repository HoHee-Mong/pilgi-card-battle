import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/card.dart';
import 'package:pilgi_card_battle/core/models/progress.dart';
import 'package:pilgi_card_battle/core/models/room.dart';
import 'package:pilgi_card_battle/features/mock_exam/quick_vote_screen.dart';
import 'package:pilgi_card_battle/features/mock_exam/rewards_screen.dart';
import 'package:pilgi_card_battle/features/room/progress_rules.dart';

BankEntry _e(
  String id, {
  int votes = 0,
  List<String> voters = const [],
  String by = 'other',
  bool excluded = false,
  int day = 1,
}) => BankEntry(
  cardId: id,
  addedBy: by,
  addedByNickname: 'n',
  week: 1,
  voteCount: votes,
  voters: voters,
  addedAt: DateTime(2026, 12, day),
  excluded: excluded,
);

void main() {
  final day1 = DateTime(2026, 12, 10, 9);
  final day2 = DateTime(2026, 12, 11, 9);

  group('출석 보상', () {
    test('하루 한 번만 받는다', () {
      final (p1, g1) = applyEvent(const Progress(), XpEvent.checkIn, day1);
      expect(g1, checkInXp(1));
      expect(checkInClaimed(p1, day1), isTrue);
      final (p2, g2) = applyEvent(p1, XpEvent.checkIn, day1);
      expect(g2, 0);
      expect(p2.xp, p1.xp);
    });

    test('다음 날 다시 받고, 연속 출석 보너스가 붙는다', () {
      final (p1, _) = applyEvent(const Progress(), XpEvent.checkIn, day1);
      expect(checkInClaimed(p1, day2), isFalse);
      final (p2, g2) = applyEvent(p1, XpEvent.checkIn, day2);
      expect(p2.streak, 2);
      expect(g2, checkInXp(2));
      expect(checkInXp(2), greaterThan(checkInXp(1)));
    });

    test('보너스는 7일째에서 멈춘다', () {
      expect(checkInXp(1), 10);
      expect(checkInXp(7), 40);
      expect(checkInXp(30), 40);
      expect(checkInXp(0), 10);
    });

    test('출석 보상은 다른 퀘스트·카운터를 건드리지 않는다', () {
      final (p, _) = applyEvent(const Progress(), XpEvent.checkIn, day1);
      expect(p.votes + p.cards + p.battles + p.mocks, 0);
      expect(p.claimed, [kCheckInClaimId]);
    });
  });

  group('오늘 투표 XP', () {
    test('투표 XP + 퀘스트 보상', () {
      var p = const Progress();
      for (var i = 0; i < 5; i++) {
        (p, _) = applyEvent(p, XpEvent.vote, day1);
      }
      expect(todayVoteXp(p, day1), 5 * XpEvent.vote.xp + 30);
      expect(todayVoteXp(p, day2), 0);
    });
  });

  group('간편 투표 순서', () {
    final cards = {
      for (final id in ['a', 'b', 'c', 'd', 'e', 'mine', 'draft'])
        id: QuizCard.sample().copyWith(
          id: id,
          status: id == 'draft' ? CardStatus.draft : CardStatus.verified,
        ),
    };
    test('안 누른 문제만, 표 적은 순, 내 문제는 뒤, 제외·초안 빠짐', () {
      final q = quickVoteQueue(
        [
          _e('a', votes: 3),
          _e('b', votes: 0, day: 1),
          _e('c', votes: 0, day: 5),
          _e('d', votes: 1, voters: ['me']),
          _e('e', excluded: true),
          _e('mine', by: 'me'),
          _e('draft'),
          _e('gone'),
        ],
        cards,
        'me',
      ).map((e) => e.cardId);
      expect(q, ['c', 'b', 'a', 'mine']);
    });
  });
}

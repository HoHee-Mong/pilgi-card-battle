import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/card.dart';
import 'package:pilgi_card_battle/features/cards/card_confirm.dart';
import 'package:pilgi_card_battle/features/cards/card_xp.dart';

void main() {
  group('confirmChecklist', () {
    test('객관식은 보기 확인 항목이 있다', () {
      final items = confirmChecklist(
        CardConfirmKind.verify,
        type: CardType.mcq,
      );
      expect(items.any((s) => s.contains('보기')), isTrue);
    });

    test('OX·단답은 보기 항목이 없다', () {
      for (final t in [CardType.ox, CardType.short]) {
        final items = confirmChecklist(CardConfirmKind.verify, type: t);
        expect(items.any((s) => s.contains('보기')), isFalse);
      }
    });

    test('공유는 자료 원문 항목이 추가된다', () {
      final verify = confirmChecklist(
        CardConfirmKind.verify,
        type: CardType.ox,
      );
      final share = confirmChecklist(CardConfirmKind.share, type: CardType.ox);
      expect(share.length, verify.length + 1);
      expect(share.last, contains('그대로'));
    });
  });

  group('needsRegisterConfirm', () {
    final draft = QuizCard.sample().copyWith(status: CardStatus.draft);
    final verified = QuizCard.sample();

    test('새 카드를 검수 완료로 저장하면 확인', () {
      expect(needsRegisterConfirm(null, CardStatus.verified), isTrue);
    });
    test('초안 → 검수 완료면 확인', () {
      expect(needsRegisterConfirm(draft, CardStatus.verified), isTrue);
    });
    test('초안 저장은 확인 없음', () {
      expect(needsRegisterConfirm(null, CardStatus.draft), isFalse);
      expect(needsRegisterConfirm(verified, CardStatus.draft), isFalse);
    });
    test('공유 안 된 검수 완료 카드 수정은 확인 없음', () {
      expect(needsRegisterConfirm(verified, CardStatus.verified), isFalse);
    });
    test('공유된 카드를 고치면 다시 확인', () {
      final shared = verified.copyWith(roomIds: ['r1']);
      expect(needsRegisterConfirm(shared, CardStatus.verified), isTrue);
    });
  });

  group('confirmMessage', () {
    test('AI가 만든 카드는 AI 안내', () {
      expect(confirmMessage(CardConfirmKind.verify), contains('AI'));
    });
    test('직접 쓴 카드는 AI 문구 없음', () {
      expect(
        confirmMessage(CardConfirmKind.verify, aiMade: false),
        isNot(contains('AI')),
      );
    });
  });
}

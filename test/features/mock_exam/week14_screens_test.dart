import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/auth/auth_providers.dart';
import 'package:pilgi_card_battle/core/models/card.dart';
import 'package:pilgi_card_battle/core/models/progress.dart';
import 'package:pilgi_card_battle/core/models/room.dart';
import 'package:pilgi_card_battle/core/theme/app_theme.dart';
import 'package:pilgi_card_battle/features/cards/card_confirm.dart';
import 'package:pilgi_card_battle/features/mock_exam/mock_exam_repository.dart';
import 'package:pilgi_card_battle/features/mock_exam/mock_exam_setup_screen.dart';
import 'package:pilgi_card_battle/features/mock_exam/quick_vote_screen.dart';
import 'package:pilgi_card_battle/features/mock_exam/rewards_screen.dart';
import 'package:pilgi_card_battle/features/room/progress_repository.dart';
import 'package:pilgi_card_battle/features/room/progress_rules.dart';
import 'package:pilgi_card_battle/features/sources/source_consent.dart';

final _room = Room.sample();

BankEntry _e(String id, int week, int votes) => BankEntry(
  cardId: id,
  addedBy: 'other',
  addedByNickname: '선우',
  week: week,
  voteCount: votes,
  addedAt: DateTime(2026, 12, 1),
);

final _entries = [
  for (var i = 0; i < 6; i++) _e('w3-$i', 3, i),
  for (var i = 0; i < 6; i++) _e('w4-$i', 4, i),
];
final _cards = {
  for (final e in _entries)
    e.cardId: QuizCard.sample().copyWith(
      id: e.cardId,
      week: e.week,
      question: '문제 ${e.cardId}',
      difficulty: e.cardId.endsWith('0')
          ? CardDifficulty.hard
          : CardDifficulty.normal,
    ),
};

Future<void> _settle(WidgetTester tester, bool forever) async {
  if (!forever) {
    await tester.pumpAndSettle();
    return;
  }
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Progress progress = const Progress(),
  bool animatesForever = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uidProvider.overrideWithValue('me'),
        myProgressProvider.overrideWith((ref) => Stream.value(progress)),
        mockBankProvider(_room.id)
            .overrideWith((ref) => Stream.value(_entries)),
        mockBankCardsProvider(_room.id).overrideWith((ref) async => _cards),
        myMockExamsProvider(_room.id).overrideWith((ref) => Stream.value([])),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await _settle(tester, animatesForever);
}

void main() {
  testWidgets('등록 확인: 모두 체크해야 올리기', (tester) async {
    bool? result;
    await _pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result = await confirmCardRegistration(
              context,
              kind: CardConfirmKind.share,
              card: QuizCard.sample(),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('친구들이 풀 문제로 올라가요'), findsOneWidget);
    expect(find.textContaining('정답: SYN+ACK'), findsOneWidget);
    // 체크 전에는 눌러도 닫히지 않는다
    await tester.tap(find.text('올리기'));
    await tester.pumpAndSettle();
    expect(find.text('친구들이 풀 문제로 올라가요'), findsOneWidget);
    for (final box in find.byType(Checkbox).evaluate().toList()) {
      await tester.tap(find.byWidget(box.widget));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('올리기'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('자료 사용 동의: 체크해야 계속', (tester) async {
    var agreed = 0;
    await _pump(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: SourceConsentCard(onAgree: () async => agreed++),
        ),
      ),
    );
    expect(find.text('자료 사용 안내'), findsOneWidget);
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
    expect(agreed, 0);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
    expect(agreed, 1);
  });

  testWidgets('보상 화면: 안 받았으면 받기 버튼, 받았으면 완료', (tester) async {
    final today = dayKey(DateTime.now());
    await _pump(
      tester,
      RewardsScreen(room: _room),
      progress: Progress(streak: 3, lastActive: today, day: today, votes: 2),
    );
    expect(find.text('오늘의 보상'), findsOneWidget);
    expect(find.textContaining('출석 보상 받기 +${checkInXp(3)} XP'), findsOneWidget);
    expect(find.text('3일 연속'), findsOneWidget);
    expect(find.text('오늘 2번 투표했어요'), findsOneWidget);
    expect(find.text('2/5'), findsOneWidget);
  });

  testWidgets('보상 화면: 받았으면 완료 표시', (tester) async {
    final today = dayKey(DateTime.now());
    await _pump(
      tester,
      RewardsScreen(room: _room),
      progress: Progress(
        streak: 3,
        lastActive: today,
        day: today,
        claimed: const [kCheckInClaimId],
      ),
    );
    expect(find.text('오늘 출석 보상 받았어요'), findsOneWidget);
  });

  testWidgets('간편 투표: 표 적은 문제부터, 넘기면 끝 화면', (tester) async {
    await _pump(tester, QuickVoteScreen(room: _room));
    expect(find.text('간편 투표'), findsOneWidget);
    expect(find.text('1/12'), findsOneWidget);
    expect(find.text('아직 표 없음'), findsOneWidget);
    await tester.tap(find.text('정답 보기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('정답: '), findsOneWidget);
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.text('넘기기'));
      await tester.pumpAndSettle();
    }
    expect(find.text('12문제를 다 봤어요'), findsOneWidget);
    expect(find.text('이번엔 투표하지 않았어요'), findsOneWidget);
  });

  testWidgets('간편 투표: 좁은 폰(360)에서도 버튼 글자가 안 잘린다', (tester) async {
    await _pump(tester, QuickVoteScreen(room: _room));
    await tester.binding.setSurfaceSize(const Size(360, 2400));
    await tester.pumpAndSettle();
    for (final label in ['넘기기', '나올 것 같아요']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
    }
  });

  testWidgets('모의고사 설정: 유형·난이도·주차별 비율', (tester) async {
    await _pump(
      tester,
      MockExamSetupScreen(room: _room),
      animatesForever: true,
    );
    expect(find.text('간편 투표'), findsOneWidget);
    expect(find.text('오늘의 보상'), findsOneWidget);
    expect(find.text('조건에 맞는 12문제 중 10문제 · 제한 시간 10분'), findsOneWidget);

    // 어려움만 빼면 각 주차 0번 카드가 빠진다
    await tester.tap(find.widgetWithText(FilterChip, '어려움'));
    await _settle(tester, true);
    expect(find.text('조건에 맞는 10문제 중 10문제 · 제한 시간 10분'), findsOneWidget);

    // 주차별 비율: 3주차 많이, 4주차 적게 → 3주차가 더 많다
    await tester.tap(find.text('주차별 비율 정하기'));
    await _settle(tester, true);
    expect(find.text('3주차'), findsWidgets);
    final many = find.widgetWithText(ChoiceChip, '많이');
    final few = find.widgetWithText(ChoiceChip, '적게');
    await tester.tap(many.first);
    await tester.tap(few.last);
    await _settle(tester, true);
    // 5문제씩 있으니 3:1이어도 3주차 5(전부), 4주차 5로 채워진다
    expect(find.text('5문제'), findsNWidgets(2));

    await tester.tap(find.widgetWithText(ChoiceChip, '10문항'));
    await _settle(tester, true);
  });
}

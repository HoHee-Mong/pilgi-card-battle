import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/attempt.dart';
import 'package:pilgi_card_battle/features/review/review_rules.dart';

Attempt _a(String card, bool correct, DateTime at) => Attempt(
  id: '$card-${at.millisecondsSinceEpoch}',
  cardId: card,
  subjectId: 's',
  concept: '',
  correct: correct,
  mode: AttemptMode.battle,
  at: at,
);

void main() {
  final wrongDay = DateTime(2026, 12, 1, 23, 50); // 자정 직전에 틀림

  test('처음 틀리면 다음 날(1일) 복습', () {
    final item = scheduleWrong(cardId: 'c', subjectId: 's', at: wrongDay);
    expect(item.anchorDay, '2026-12-01');
    expect(item.nextDay, '2026-12-02');
    expect(item.stage, 0);
    expect(item.done, isFalse);
  });

  test('1일 → 3일 → 7일 일정 (틀린 날 기준), 다 맞히면 끝', () {
    var item = scheduleWrong(cardId: 'c', subjectId: 's', at: wrongDay);
    item = applyReview(item, correct: true, at: DateTime(2026, 12, 2, 9));
    expect(item.stage, 1);
    expect(item.nextDay, '2026-12-04'); // 12/1 + 3일
    item = applyReview(item, correct: true, at: DateTime(2026, 12, 4, 9));
    expect(item.stage, 2);
    expect(item.nextDay, '2026-12-08'); // 12/1 + 7일
    item = applyReview(item, correct: true, at: DateTime(2026, 12, 8, 9));
    expect(item.done, isTrue);
    expect(item.nextDay, isNull);
    expect(item.isDue('2026-12-20'), isFalse);
  });

  test('복습에서 또 틀리면 그날 기준 1일 복습부터 다시', () {
    var item = scheduleWrong(cardId: 'c', subjectId: 's', at: wrongDay);
    item = applyReview(item, correct: true, at: DateTime(2026, 12, 2));
    item = applyReview(item, correct: false, at: DateTime(2026, 12, 4, 10));
    expect(item.stage, 0);
    expect(item.anchorDay, '2026-12-04');
    expect(item.nextDay, '2026-12-05');
    expect(item.firstWrongAt, wrongDay, reason: '처음 틀린 날은 그대로');
  });

  test('밀린 복습: 오늘 할 일에 들어가고, 맞히면 다음 날짜가 과거가 아니게', () {
    final item = scheduleWrong(cardId: 'c', subjectId: 's', at: wrongDay);
    expect(item.isDue('2026-12-10'), isTrue);
    expect(item.isOverdue('2026-12-10'), isTrue);
    final next = applyReview(item, correct: true, at: DateTime(2026, 12, 10));
    // 원래 12/4였지만 이미 지나서 내일로
    expect(next.nextDay, '2026-12-11');
  });

  test('오늘 할 복습 / 앞으로 할 복습 나누기', () {
    final a = scheduleWrong(
      cardId: 'a',
      subjectId: 's',
      at: DateTime(2026, 12, 8),
    );
    final b = scheduleWrong(
      cardId: 'b',
      subjectId: 's',
      at: DateTime(2026, 12, 10),
    );
    expect(dueToday([a, b], '2026-12-10').map((i) => i.cardId), ['a']);
    expect(upcoming([a, b], '2026-12-10').map((i) => i.cardId), ['b']);
  });

  test('풀이 기록 → 새 오답만 일정 생성, 카드마다 하나 (중복 없음)', () {
    final out = syncFromAttempts([
      _a('x', false, DateTime(2026, 12, 1)),
      _a('x', false, DateTime(2026, 12, 2)),
      _a('y', true, DateTime(2026, 12, 2)),
    ], {});
    expect(out.map((i) => i.cardId), ['x']);
    expect(out.single.firstWrongAt, DateTime(2026, 12, 1));
    expect(out.single.nextDay, '2026-12-03');
  });

  test('이미 다시 맞힌 옛 오답은 일정을 만들지 않는다', () {
    final out = syncFromAttempts([
      _a('old', false, DateTime(2026, 11, 1)),
      _a('old', true, DateTime(2026, 11, 2)),
    ], {});
    expect(out, isEmpty);
  });

  test('같은 기록으로 다시 맞춰도 바뀌지 않는다 (중복 일정 방지)', () {
    final at = DateTime(2026, 12, 1);
    final first = syncFromAttempts([_a('x', false, at)], {});
    final again = syncFromAttempts([_a('x', false, at)], {'x': first.single});
    expect(again, isEmpty);
  });

  test('배틀에서 또 틀리면(오답 재발생) 1일 복습부터 다시', () {
    var item = scheduleWrong(
      cardId: 'x',
      subjectId: 's',
      at: DateTime(2026, 12, 1),
    );
    item = applyReview(item, correct: true, at: DateTime(2026, 12, 2));
    final out = syncFromAttempts(
      [
        _a('x', false, DateTime(2026, 12, 1)),
        _a('x', false, DateTime(2026, 12, 3, 15)),
      ],
      {'x': item},
    );
    expect(out.single.stage, 0);
    expect(out.single.nextDay, '2026-12-04');
  });

  test('다 끝낸 문제를 나중에 또 틀리면 다시 일정', () {
    var item = scheduleWrong(
      cardId: 'x',
      subjectId: 's',
      at: DateTime(2026, 12, 1),
    );
    for (final d in [2, 4, 8]) {
      item = applyReview(item, correct: true, at: DateTime(2026, 12, d));
    }
    expect(item.done, isTrue);
    final out = syncFromAttempts(
      [_a('x', false, DateTime(2026, 12, 9))],
      {'x': item},
    );
    expect(out.single.done, isFalse);
    expect(out.single.nextDay, '2026-12-10');
  });

  test('저장 형식으로 오가도 그대로', () {
    final item = scheduleWrong(cardId: 'c', subjectId: 's', at: wrongDay);
    final back = ReviewItem.fromMap('c', item.toMap());
    expect(back.nextDay, item.nextDay);
    expect(back.anchorDay, item.anchorDay);
    expect(back.stage, 0);
  });

  test('월말·연말 넘어가는 날짜 계산', () {
    expect(addDays('2026-12-31', 1), '2027-01-01');
    expect(addDays('2026-02-26', 3), '2026-03-01');
    expect(dayLabel('2026-12-11', '2026-12-10'), '내일');
    expect(dayLabel('2026-12-12', '2026-12-10'), '모레');
    expect(dayLabel('2027-01-03', '2026-12-10'), '1월 3일');
  });
}

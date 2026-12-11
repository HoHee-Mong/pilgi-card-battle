import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/subject.dart';
import 'package:pilgi_card_battle/features/room/exam_schedule.dart';

Subject _s(String name, DateTime? exam) => Subject(
  id: name,
  ownerId: 'u',
  name: name,
  examDate: exam,
  createdAt: DateTime(2026, 9, 1),
);

void main() {
  final now = DateTime(2026, 12, 10, 23, 59); // 자정 직전

  test('D-7 / D-Day / 종료된 시험', () {
    expect(ddayText(DateTime(2026, 12, 17), now: now), 'D-7');
    expect(ddayText(DateTime(2026, 12, 10, 9), now: now), 'D-Day');
    expect(ddayText(DateTime(2026, 12, 9), now: now), '종료된 시험');
  });

  test('시각과 상관없이 날짜로만 센다 (자정 직전·직후)', () {
    expect(daysUntil(DateTime(2026, 12, 11), now: now), 1);
    expect(
      daysUntil(DateTime(2026, 12, 11), now: DateTime(2026, 12, 11, 0, 1)),
      0,
    );
  });

  test('연말·서머타임 걸쳐도 하루 단위', () {
    expect(daysUntil(DateTime(2027, 1, 1), now: DateTime(2026, 12, 31)), 1);
    expect(daysUntil(DateTime(2026, 3, 30), now: DateTime(2026, 3, 28)), 2);
  });

  test('여러 과목: 가까운 시험 먼저, 끝난 시험은 뒤, 날짜 없는 과목은 빠짐', () {
    final list = examSchedule([
      _s('데이터베이스', DateTime(2026, 12, 17)),
      _s('인공지능', DateTime(2026, 12, 13)),
      _s('앱 프로그래밍', DateTime(2026, 12, 10)),
      _s('지난 과목', DateTime(2026, 12, 1)),
      _s('미정', null),
    ], now: now);
    expect(list.map((s) => s.name), ['앱 프로그래밍', '인공지능', '데이터베이스', '지난 과목']);
  });

  test('날짜 바꾸기·지우기 (다른 정보는 그대로)', () {
    final s = _s('DB', DateTime(2026, 12, 17));
    final moved = withExamDate(s, DateTime(2026, 12, 20, 15, 30));
    expect(moved.examDate, DateTime(2026, 12, 20));
    expect(moved.name, 'DB');
    expect(moved.ownerId, 'u');
    expect(withExamDate(s, null).examDate, isNull);
  });
}

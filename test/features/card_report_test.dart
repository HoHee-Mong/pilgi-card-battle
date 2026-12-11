import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/models/card.dart';
import 'package:pilgi_card_battle/core/models/room.dart';
import 'package:pilgi_card_battle/features/bank/card_report.dart';

CardReport _r(String id, ReportStatus s, {String card = 'c1'}) => CardReport(
  id: id,
  cardId: card,
  roomId: 'r',
  reporterId: id,
  reporterNickname: id,
  reason: ReportReason.wrongAnswer,
  createdAt: DateTime(2026, 12, 10),
  status: s,
);

void main() {
  final room = Room.sample(); // 방장 sample-user
  final entry = BankEntry.sample(1); // 올린 사람 sample-user-2
  final card = QuizCard.sample(1);

  test('신고 문서 ID = 카드_신고자 (같은 사람 중복 신고 방지)', () {
    expect(CardReport.docId('c1', 'u1'), 'c1_u1');
    expect(CardReport.docId('c1', 'u1'), CardReport.docId('c1', 'u1'));
    expect(
      CardReport.docId('c1', 'u2') == CardReport.docId('c1', 'u1'),
      isFalse,
    );
  });

  test('신고 사유 확인: 사유 없음·기타 빈칸·너무 긴 내용', () {
    expect(validateReport(null, ''), isNotNull);
    expect(validateReport(ReportReason.other, '   '), isNotNull);
    expect(validateReport(ReportReason.other, '보기 3번 오타'), isNull);
    expect(validateReport(ReportReason.wrongAnswer, ''), isNull);
    expect(validateReport(ReportReason.wrongChoices, 'x' * 201), isNotNull);
  });

  test('신고 사유·상세가 저장 형식으로 그대로 오간다', () {
    final r = CardReport(
      id: 'c1_u1',
      cardId: 'c1',
      roomId: 'room',
      reporterId: 'u1',
      reporterNickname: '선우',
      reason: ReportReason.explanationMismatch,
      detail: '해설이 다른 문제 얘기',
      createdAt: DateTime(2026, 12, 10),
    );
    final back = CardReport.fromMap(r.id, r.toMap());
    expect(back.reason, ReportReason.explanationMismatch);
    expect(back.detail, '해설이 다른 문제 얘기');
    expect(back.status, ReportStatus.received);
    expect(back.resolvedBy, isNull);
  });

  test('처리 권한: 방장·카드 주인만, 일반 멤버는 안 됨', () {
    expect(
      canManageReports(
        room: room,
        uid: 'sample-user',
        entry: entry,
        card: card,
      ),
      isTrue,
    );
    expect(
      canManageReports(room: room, uid: card.ownerId, entry: entry, card: card),
      isTrue,
    );
    expect(
      canManageReports(room: room, uid: 'stranger', entry: entry, card: card),
      isFalse,
    );
    // 카드를 못 읽으면 올린 사람 기준
    expect(
      canManageReports(room: room, uid: entry.addedBy, entry: entry),
      isTrue,
    );
  });

  test('재검수 대기·출제 제외 → 출제에서 빠짐', () {
    expect(
      excludedAfter(ReportStatus.reviewPending, otherReportsOfCard: []),
      isTrue,
    );
    expect(
      excludedAfter(ReportStatus.excluded, otherReportsOfCard: []),
      isTrue,
    );
  });

  test('수정 완료 → 다시 출제 (다른 신고가 재검수 중이어도)', () {
    expect(
      excludedAfter(
        ReportStatus.fixed,
        otherReportsOfCard: [_r('o', ReportStatus.reviewPending)],
      ),
      isFalse,
    );
  });

  test('반려해도 다른 신고가 재검수 중이면 계속 빠짐', () {
    expect(
      excludedAfter(
        ReportStatus.rejected,
        otherReportsOfCard: [_r('o', ReportStatus.reviewPending)],
      ),
      isTrue,
    );
    expect(
      excludedAfter(
        ReportStatus.rejected,
        otherReportsOfCard: [_r('o', ReportStatus.rejected)],
      ),
      isFalse,
    );
  });

  test('신고 접수만으로는 출제에서 빠지지 않는다 (한 명이 남의 문제를 못 뺌)', () {
    expect(ReportStatus.received.excludes, isFalse);
    expect(
      excludedAfter(ReportStatus.received, otherReportsOfCard: []),
      isFalse,
    );
  });

  test('처리 안 된 신고 수', () {
    final list = [
      _r('a', ReportStatus.received),
      _r('b', ReportStatus.reviewPending),
      _r('c', ReportStatus.fixed),
      _r('d', ReportStatus.received, card: 'other'),
    ];
    expect(openReportCount(list, 'c1'), 2);
  });
}

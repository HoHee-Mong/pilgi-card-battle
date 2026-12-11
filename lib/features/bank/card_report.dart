import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/card.dart';
import '../../core/models/model_utils.dart';
import '../../core/models/room.dart';

/// 신고 사유
enum ReportReason {
  wrongAnswer('정답이 잘못됨'),
  wrongQuestion('문제 내용이 잘못됨'),
  wrongChoices('선택지가 잘못됨'),
  explanationMismatch('문제와 해설이 일치하지 않음'),
  other('기타');

  const ReportReason(this.label);
  final String label;
}

/// 신고 처리 상태
enum ReportStatus {
  /// 신고 접수 (아직 아무도 안 봄). 출제에는 영향 없음
  received('신고 접수'),

  /// 재검수 대기: 관리자가 확인 중. 출제에서 잠시 빠진다
  reviewPending('재검수 대기'),

  /// 수정 완료: 다시 출제된다
  fixed('수정 완료'),

  /// 신고 반려: 문제 없음. 다시 출제된다
  rejected('신고 반려'),

  /// 출제 제외: 오류 확인. 이 방 출제에서 계속 빠진다 (다시 "수정 완료"로 바꾸면 복구)
  excluded('출제 제외');

  const ReportStatus(this.label);
  final String label;

  /// 아직 처리가 끝나지 않은 상태
  bool get isOpen => this == received || this == reviewPending;

  /// 이 상태로 바꿀 때 문제은행 항목을 출제에서 뺄지
  bool get excludes => this == reviewPending || this == excluded;
}

/// 기타 사유 상세 내용 최대 길이
const kReportDetailMax = 200;

/// `rooms/{roomId}/reports/{cardId}_{reporterId}` — 문제 오류 신고.
///
/// 문서 ID를 "카드_신고자"로 고정해서 한 사람이 같은 문제를 두 번 신고할 수 없다.
class CardReport {
  const CardReport({
    required this.id,
    required this.cardId,
    required this.roomId,
    required this.reporterId,
    required this.reporterNickname,
    required this.reason,
    this.detail = '',
    required this.createdAt,
    this.status = ReportStatus.received,
    this.resolvedAt,
    this.resolvedBy,
  });

  final String id;
  final String cardId;
  final String roomId;
  final String reporterId;
  final String reporterNickname;
  final ReportReason reason;

  /// 상세 내용 (기타일 때 필수, 나머지는 선택)
  final String detail;
  final DateTime createdAt;
  final ReportStatus status;

  /// 처리 시간·처리한 사람 uid (처리 전에는 null)
  final DateTime? resolvedAt;
  final String? resolvedBy;

  static String docId(String cardId, String uid) => '${cardId}_$uid';

  factory CardReport.fromMap(String id, Map<String, dynamic> map) => CardReport(
    id: id,
    cardId: map['cardId'] as String? ?? '',
    roomId: map['roomId'] as String? ?? '',
    reporterId: map['reporterId'] as String? ?? '',
    reporterNickname: map['reporterNickname'] as String? ?? '',
    reason: readEnum(ReportReason.values, map['reason'], ReportReason.other),
    detail: map['detail'] as String? ?? '',
    createdAt: readDate(map['createdAt']),
    status: readEnum(ReportStatus.values, map['status'], ReportStatus.received),
    resolvedAt: readDateOrNull(map['resolvedAt']),
    resolvedBy: map['resolvedBy'] as String?,
  );

  Map<String, dynamic> toMap() => {
    'cardId': cardId,
    'roomId': roomId,
    'reporterId': reporterId,
    'reporterNickname': reporterNickname,
    'reason': reason.name,
    'detail': detail,
    'createdAt': writeDate(createdAt),
    'status': status.name,
    'resolvedAt': resolvedAt == null ? null : writeDate(resolvedAt!),
    'resolvedBy': resolvedBy,
  };
}

class ReportException implements Exception {
  const ReportException(this.message);
  final String message;

  @override
  String toString() => 'ReportException: $message';
}

/// 신고를 처리할 수 있는 사람: 방장 또는 문제를 만든 사람(카드 주인, 없으면 올린 사람).
/// 일반 멤버는 신고만 할 수 있고 출제 제외·삭제는 못 한다.
bool canManageReports({
  required Room room,
  required String uid,
  required BankEntry entry,
  QuizCard? card,
}) => room.isHost(uid) || (card?.ownerId ?? entry.addedBy) == uid;

/// 신고 입력값 확인. 문제가 없으면 null, 있으면 안내 문구.
String? validateReport(ReportReason? reason, String detail) {
  if (reason == null) return '신고 사유를 골라 주세요';
  final d = detail.trim();
  if (reason == ReportReason.other && d.isEmpty) return '기타 사유를 적어 주세요';
  if (d.length > kReportDetailMax) return '상세 내용은 $kReportDetailMax자까지 쓸 수 있어요';
  return null;
}

/// 이 카드에 대해 처리 안 된 신고 수
int openReportCount(Iterable<CardReport> reports, String cardId) =>
    reports.where((r) => r.cardId == cardId && r.status.isOpen).length;

/// 한 신고의 상태를 바꿀 때 문제은행 항목의 출제 제외 값.
///
/// - 재검수 대기·출제 제외 → 뺀다
/// - 수정 완료 → 다시 넣는다 (같은 문제의 다른 신고도 함께 끝난 것으로 본다)
/// - 반려·접수 → 같은 문제에 아직 "재검수 대기/출제 제외"인 다른 신고가 있으면 계속 빠진다
bool excludedAfter(
  ReportStatus next, {
  required Iterable<CardReport> otherReportsOfCard,
}) {
  if (next.excludes) return true;
  if (next == ReportStatus.fixed) return false;
  return otherReportsOfCard.any((r) => r.status.excludes);
}

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => ReportRepository(FirebaseFirestore.instance),
);

/// 문제 오류 신고 저장·처리
class ReportRepository {
  ReportRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _reports(String roomId) =>
      _db.collection('rooms').doc(roomId).collection('reports');

  DocumentReference<Map<String, dynamic>> _entry(
    String roomId,
    String cardId,
  ) => _db.collection('rooms').doc(roomId).collection('bank').doc(cardId);

  /// 방의 신고 전체 (방 멤버만 읽을 수 있다)
  Stream<List<CardReport>> watchRoomReports(String roomId) =>
      _reports(roomId).snapshots().map(
        (s) =>
            [for (final d in s.docs) CardReport.fromMap(d.id, d.data())]
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  /// 신고하기. 같은 사람이 같은 문제를 이미 신고했거나 문제은행에서 빠진 문제면 실패.
  Future<void> submit({
    required String roomId,
    required String cardId,
    required String uid,
    required String nickname,
    required ReportReason reason,
    String detail = '',
  }) async {
    final problem = validateReport(reason, detail);
    if (problem != null) throw ReportException(problem);
    final ref = _reports(roomId).doc(CardReport.docId(cardId, uid));
    final entryRef = _entry(roomId, cardId);
    final cardRef = _db.collection('cards').doc(cardId);
    await _db.runTransaction((tx) async {
      final entry = await tx.get(entryRef);
      if (!entry.exists) {
        throw const ReportException('문제은행에서 빠진 문제라 신고할 수 없어요.');
      }
      final card = await tx.get(cardRef);
      if (!card.exists) {
        throw const ReportException('지워진 문제라 신고할 수 없어요.');
      }
      final existing = await tx.get(ref);
      if (existing.exists) {
        throw const ReportException('이미 신고한 문제예요. 처리 결과를 기다려 주세요.');
      }
      tx.set(ref, {
        ...CardReport(
          id: ref.id,
          cardId: cardId,
          roomId: roomId,
          reporterId: uid,
          reporterNickname: nickname,
          reason: reason,
          detail: detail.trim(),
          createdAt: DateTime.now(),
        ).toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// 신고 상태 바꾸기 (방장·문제 만든 사람만). 문제은행 항목의 출제 제외도 같이 맞춘다.
  ///
  /// 진행 중인 배틀은 시작할 때 정한 문제 목록(`rooms.cardIds`)을 그대로 쓰므로
  /// 다음 판부터 적용된다. 오답 기록·배틀 기록은 건드리지 않는다.
  Future<void> setStatus({
    required Room room,
    required CardReport report,
    required ReportStatus next,
    required String uid,
  }) async {
    final entryRef = _entry(room.id, report.cardId);
    final cardRef = _db.collection('cards').doc(report.cardId);
    final others =
        (await _reports(room.id)
                .where('cardId', isEqualTo: report.cardId)
                .get())
            .docs
            .where((d) => d.id != report.id)
            .map((d) => CardReport.fromMap(d.id, d.data()))
            .toList();
    await _db.runTransaction((tx) async {
      final entrySnap = await tx.get(entryRef);
      final entryData = entrySnap.data();
      final cardSnap = await tx.get(cardRef);
      final cardData = cardSnap.data();
      final entry = entryData == null
          ? null
          : BankEntry.fromMap(entrySnap.id, entryData);
      final card = cardData == null
          ? null
          : QuizCard.fromMap(cardSnap.id, cardData);
      final allowed = entry == null
          ? room.isHost(uid)
          : canManageReports(room: room, uid: uid, entry: entry, card: card);
      if (!allowed) {
        throw const ReportException('방장이나 문제를 만든 사람만 처리할 수 있어요.');
      }
      final closing = !next.isOpen;
      tx.update(_reports(room.id).doc(report.id), {
        'status': next.name,
        'resolvedAt': closing ? FieldValue.serverTimestamp() : null,
        'resolvedBy': closing ? uid : null,
      });
      if (entry != null) {
        tx.update(entryRef, {
          'excluded': excludedAfter(next, otherReportsOfCard: others),
        });
      }
      // 수정 완료면 같은 문제의 다른 열린 신고도 같이 끝낸다
      if (next == ReportStatus.fixed) {
        for (final o in others.where((o) => o.status.isOpen)) {
          tx.update(_reports(room.id).doc(o.id), {
            'status': ReportStatus.fixed.name,
            'resolvedAt': FieldValue.serverTimestamp(),
            'resolvedBy': uid,
          });
        }
      }
    });
  }

  /// 신고 없이 직접 출제 제외/복구 (방장·문제 만든 사람만)
  Future<void> setExcluded({
    required Room room,
    required BankEntry entry,
    QuizCard? card,
    required String uid,
    required bool excluded,
  }) async {
    if (!canManageReports(room: room, uid: uid, entry: entry, card: card)) {
      throw const ReportException('방장이나 문제를 만든 사람만 바꿀 수 있어요.');
    }
    await _entry(room.id, entry.cardId).update({'excluded': excluded});
  }
}

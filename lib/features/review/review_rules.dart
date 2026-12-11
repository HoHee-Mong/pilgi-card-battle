import '../../core/models/attempt.dart';
import '../../core/models/model_utils.dart';

/// 복습 간격 (틀린 날 기준 1일 → 3일 → 7일 뒤). 바꾸려면 여기만 고친다.
const kReviewOffsets = [1, 3, 7];

/// 기기 현지 날짜 → "yyyy-MM-dd" (자정·시간대 문제를 피하려고 날짜 문자열로 저장)
String reviewDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// "yyyy-MM-dd" → 현지 날짜(자정)
DateTime parseDay(String day) {
  final p = day.split('-');
  if (p.length != 3) return DateTime(1970);
  return DateTime(
    int.tryParse(p[0]) ?? 1970,
    int.tryParse(p[1]) ?? 1,
    int.tryParse(p[2]) ?? 1,
  );
}

/// [day]에 [days]일 더한 날 (달력 기준이라 서머타임에도 하루가 밀리지 않는다)
String addDays(String day, int days) {
  final d = parseDay(day);
  return reviewDay(DateTime(d.year, d.month, d.day + days));
}

/// `users/{uid}/reviews/{cardId}` — 오답 복습 일정. 카드마다 하나라서 중복 일정이 생기지 않는다.
class ReviewItem {
  const ReviewItem({
    required this.cardId,
    this.subjectId = '',
    required this.firstWrongAt,
    required this.lastWrongAt,
    required this.anchorDay,
    this.lastReviewedAt,
    this.nextDay,
    this.stage = 0,
    this.done = false,
  });

  final String cardId;
  final String subjectId;

  /// 처음 틀린 시각
  final DateTime firstWrongAt;

  /// 마지막으로 틀린 시각 (풀이 기록과 비교해 "또 틀림"을 알아낸다)
  final DateTime lastWrongAt;

  /// 일정의 기준일 = 마지막으로 틀린 날. 1·3·7일은 이 날부터 센다
  final String anchorDay;
  final DateTime? lastReviewedAt;

  /// 다음 복습일 ("yyyy-MM-dd"). 다 끝나면 null
  final String? nextDay;

  /// 끝낸 복습 수 0~3. 0이면 다음은 1일 뒤 복습
  final int stage;

  /// 1·3·7일 복습을 모두 맞혔다
  final bool done;

  /// 오늘(또는 지난 날) 해야 하는 복습인지. 날짜가 지났으면 밀린 복습으로 오늘 한다
  bool isDue(String today) =>
      !done && nextDay != null && nextDay!.compareTo(today) <= 0;

  bool isOverdue(String today) =>
      !done && nextDay != null && nextDay!.compareTo(today) < 0;

  /// 지금 하는 복습이 몇 일차인지 (1·3·7)
  int get currentOffset =>
      kReviewOffsets[stage.clamp(0, kReviewOffsets.length - 1)];

  factory ReviewItem.fromMap(String id, Map<String, dynamic> map) {
    final first = readDate(map['firstWrongAt']);
    return ReviewItem(
      cardId: id,
      subjectId: map['subjectId'] as String? ?? '',
      firstWrongAt: first,
      lastWrongAt: readDateOrNull(map['lastWrongAt']) ?? first,
      anchorDay: map['anchorDay'] as String? ?? reviewDay(first),
      lastReviewedAt: readDateOrNull(map['lastReviewedAt']),
      nextDay: map['nextDay'] as String?,
      stage: readInt(map['stage']),
      done: map['done'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
    'cardId': cardId,
    'subjectId': subjectId,
    'firstWrongAt': writeDate(firstWrongAt),
    'lastWrongAt': writeDate(lastWrongAt),
    'anchorDay': anchorDay,
    'lastReviewedAt': lastReviewedAt == null
        ? null
        : writeDate(lastReviewedAt!),
    'nextDay': nextDay,
    'stage': stage,
    'done': done,
  };
}

/// 새로 틀렸을 때의 일정: 그날을 기준으로 1일 뒤부터 다시 시작.
ReviewItem scheduleWrong({
  required String cardId,
  required String subjectId,
  required DateTime at,
  ReviewItem? previous,
}) {
  final day = reviewDay(at);
  return ReviewItem(
    cardId: cardId,
    subjectId: subjectId.isNotEmpty ? subjectId : previous?.subjectId ?? '',
    firstWrongAt: previous?.firstWrongAt ?? at,
    lastWrongAt: at,
    anchorDay: day,
    lastReviewedAt: previous?.lastReviewedAt,
    nextDay: addDays(day, kReviewOffsets.first),
    stage: 0,
  );
}

/// 복습 결과 반영.
///
/// - 맞힘: 다음 단계로. 다음 복습일 = 기준일 + (3 또는 7)일. 그날이 이미 지났으면
///   (밀린 복습) 내일로. 7일 복습까지 맞히면 끝.
/// - 틀림: 오늘을 새 기준일로 1일 뒤 복습부터 다시 ([scheduleWrong]).
ReviewItem applyReview(
  ReviewItem item, {
  required bool correct,
  required DateTime at,
}) {
  if (!correct) {
    return scheduleWrong(
      cardId: item.cardId,
      subjectId: item.subjectId,
      at: at,
      previous: item,
    );
  }
  final today = reviewDay(at);
  final stage = item.stage + 1;
  if (stage >= kReviewOffsets.length) {
    return ReviewItem(
      cardId: item.cardId,
      subjectId: item.subjectId,
      firstWrongAt: item.firstWrongAt,
      lastWrongAt: item.lastWrongAt,
      anchorDay: item.anchorDay,
      lastReviewedAt: at,
      nextDay: null,
      stage: kReviewOffsets.length,
      done: true,
    );
  }
  var next = addDays(item.anchorDay, kReviewOffsets[stage]);
  if (next.compareTo(today) <= 0) next = addDays(today, 1);
  return ReviewItem(
    cardId: item.cardId,
    subjectId: item.subjectId,
    firstWrongAt: item.firstWrongAt,
    lastWrongAt: item.lastWrongAt,
    anchorDay: item.anchorDay,
    lastReviewedAt: at,
    nextDay: next,
    stage: stage,
  );
}

/// 풀이 기록(혼자 풀기·배틀·모의고사)을 보고 새로 생기거나 다시 시작할 일정을 고른다.
///
/// - 일정이 없는 카드: 마지막 풀이가 오답일 때만 만든다 (이미 오답 노트에서 다시 맞힌 옛 카드는 건너뜀)
/// - 일정이 있는 카드: 그 뒤에 또 틀린 기록이 있으면 1일 복습부터 다시
/// 반환: 저장할 일정 (바뀐 것만)
List<ReviewItem> syncFromAttempts(
  Iterable<Attempt> attempts,
  Map<String, ReviewItem> existing,
) {
  final byCard = <String, List<Attempt>>{};
  for (final a in attempts) {
    if (a.cardId.isEmpty) continue;
    byCard.putIfAbsent(a.cardId, () => []).add(a);
  }
  final out = <ReviewItem>[];
  for (final MapEntry(key: cardId, value: list) in byCard.entries) {
    final wrongs = list.where((a) => !a.correct).toList();
    if (wrongs.isEmpty) continue;
    wrongs.sort((a, b) => a.at.compareTo(b.at));
    final lastWrong = wrongs.last;
    final prev = existing[cardId];
    if (prev == null) {
      final latest = list.reduce((a, b) => a.at.isAfter(b.at) ? a : b);
      if (latest.correct) continue;
      final item = scheduleWrong(
        cardId: cardId,
        subjectId: lastWrong.subjectId,
        at: lastWrong.at,
      );
      out.add(
        ReviewItem(
          cardId: item.cardId,
          subjectId: item.subjectId,
          firstWrongAt: wrongs.first.at,
          lastWrongAt: item.lastWrongAt,
          anchorDay: item.anchorDay,
          nextDay: item.nextDay,
        ),
      );
    } else if (lastWrong.at.isAfter(prev.lastWrongAt)) {
      out.add(
        scheduleWrong(
          cardId: cardId,
          subjectId: lastWrong.subjectId,
          at: lastWrong.at,
          previous: prev,
        ),
      );
    }
  }
  return out;
}

/// 오늘 할 복습 (밀린 것 먼저, 그다음 오래 기다린 순)
List<ReviewItem> dueToday(Iterable<ReviewItem> items, String today) =>
    items.where((i) => i.isDue(today)).toList()
      ..sort((a, b) => a.nextDay!.compareTo(b.nextDay!));

/// 앞으로 할 복습 (가까운 날 순)
List<ReviewItem> upcoming(Iterable<ReviewItem> items, String today) =>
    items.where((i) => !i.done && i.nextDay != null && !i.isDue(today)).toList()
      ..sort((a, b) => a.nextDay!.compareTo(b.nextDay!));

/// "내일" / "모레" / "12월 11일"
String dayLabel(String day, String today) {
  final a = parseDay(today);
  final b = parseDay(day);
  final d = DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  if (d == 1) return '내일';
  if (d == 2) return '모레';
  return '${b.month}월 ${b.day}일';
}

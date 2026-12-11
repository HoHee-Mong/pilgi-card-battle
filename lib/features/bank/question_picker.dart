import 'dart:math';

import '../../core/models/room.dart';

/// 투표 편중 방지 출제 비율. 팀에서 확정한 값이 아니라 초기값이라 여기 한 곳에서 바꾼다.
class PickRatio {
  const PickRatio({this.top = 0.7});

  /// 투표 상위 문제 비율 (0~1). 나머지는 투표 하위 문제.
  final double top;

  /// 기본: 상위 70% + 하위 30%
  static const standard = PickRatio();

  /// 예전처럼 투표 많은 순으로만
  static const topOnly = PickRatio(top: 1);
}

/// [count]문제 중 상위에서 뽑을 수. 10 → 7, 20 → 14, 30 → 21 (반올림).
int topSlots(int count, PickRatio ratio) =>
    (count * ratio.top).round().clamp(0, count);

/// 출제할 수 있는 항목만 남긴다: 범위([weeks], 비면 전체) 안, 출제 제외 아님,
/// [usable]이 주어지면 그 안에 있는 것(= 카드가 남아 있고 검수 완료), cardId 중복 없음.
List<BankEntry> pickableEntries(
  Iterable<BankEntry> entries, {
  Iterable<int> weeks = const [],
  Set<String>? usable,
}) {
  final w = weeks.toSet();
  final seen = <String>{};
  return [
    for (final e in entries)
      if ((w.isEmpty || w.contains(e.week)) &&
          !e.excluded &&
          (usable == null || usable.contains(e.cardId)) &&
          seen.add(e.cardId))
        e,
  ];
}

/// 투표 편중 방지 문제 선정 (배틀·모의고사 공용).
///
/// 1. [pickableEntries]로 범위·출제 제외·검수 조건을 먼저 적용한다
///    (모의고사 주차·유형·난이도 설정도 그 전에 걸러서 넘기면 된다).
/// 2. 투표 많은 순으로 줄 세운다. 표가 같은 문제끼리는 [random]으로 섞는다.
/// 3. 앞쪽(상위) 풀에서 [topSlots]개, 뒤쪽(하위) 풀에서 나머지를 뽑는다.
///    상위 풀 = 줄의 앞 절반(홀수면 앞이 하나 더), 하위 풀 = 뒤 절반.
/// 4. 한쪽이 모자라면 다른 쪽에서 채운다. 전체가 모자라면 있는 만큼만 (중복 없음).
///
/// 결과 순서: 투표 많은 순 (배틀 출제 순서·모의고사 문항 순서).
/// 투표 수는 친구들의 예상일 뿐이라 확률로 바꾸지 않는다.
List<BankEntry> pickBalanced(
  Iterable<BankEntry> entries, {
  required int count,
  Iterable<int> weeks = const [],
  Set<String>? usable,
  PickRatio ratio = PickRatio.standard,
  Random? random,
}) {
  if (count <= 0) return const [];
  final rng = random ?? Random();
  final pool = pickableEntries(entries, weeks: weeks, usable: usable);
  if (pool.isEmpty) return const [];

  // 투표순 정렬, 같은 표 수 안에서는 무작위
  final shuffled = [...pool]..shuffle(rng);
  final ranked = [...shuffled]
    ..sort((a, b) => b.voteCount.compareTo(a.voteCount));
  if (ranked.length <= count) return ranked;

  final half = (ranked.length + 1) ~/ 2;
  final upper = ranked.sublist(0, half);
  final lower = ranked.sublist(half);

  var wantTop = topSlots(count, ratio);
  var wantLow = count - wantTop;
  // 한쪽이 모자라면 반대쪽에서 보충
  if (lower.length < wantLow) {
    wantTop += wantLow - lower.length;
    wantLow = lower.length;
  }
  if (upper.length < wantTop) {
    wantLow += wantTop - upper.length;
    wantTop = upper.length;
  }

  // 상위 풀은 투표 많은 순으로, 하위 풀은 무작위로 (표 없는 문제도 나올 수 있게)
  final pickedTop = upper.take(wantTop);
  final pickedLow = ([...lower]..shuffle(rng)).take(wantLow);
  final order = {for (final (i, e) in ranked.indexed) e.cardId: i};
  return [...pickedTop, ...pickedLow]
    ..sort((a, b) => order[a.cardId]!.compareTo(order[b.cardId]!));
}

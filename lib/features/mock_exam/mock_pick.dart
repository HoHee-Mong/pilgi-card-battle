import 'dart:math';

import '../../core/models/card.dart';
import '../../core/models/room.dart';
import '../bank/question_picker.dart';

/// 주차별 비중 단계 (주차마다 고른다). 숫자가 클수록 그 주차 문제가 많이 나온다.
const kWeekWeights = [1, 2, 3];

String weekWeightLabel(int w) => switch (w) {
  1 => '적게',
  2 => '보통',
  _ => '많이',
};

/// 모의고사 출제 설정 (14주차: 주차별 비율·유형·난이도)
class MockSettings {
  const MockSettings({
    required this.count,
    this.weeks = const {},
    this.weekWeights = const {},
    this.types = const {CardType.mcq, CardType.ox, CardType.short},
    this.difficulties = const {
      CardDifficulty.easy,
      CardDifficulty.normal,
      CardDifficulty.hard,
    },
  });

  /// 문항 수 (10/20/30)
  final int count;

  /// 범위. 비면 전체 주차.
  final Set<int> weeks;

  /// 주차별 비중. 비어 있으면 비율을 정하지 않고 범위 전체에서 고른다.
  /// 값이 없는 주차는 [kWeekWeights]의 보통(2).
  final Map<int, int> weekWeights;
  final Set<CardType> types;
  final Set<CardDifficulty> difficulties;

  bool get usesWeekRatio => weekWeights.isNotEmpty;

  int weightOf(int week) => weekWeights[week] ?? 2;
}

/// 출제할 수 있는 문제: 출제 제외 아님 + 카드가 남아 있고 검수 완료 + 범위·유형·난이도 맞음.
/// [cards]는 cardId → 카드 본문.
List<BankEntry> mockCandidates(
  Iterable<BankEntry> entries,
  Map<String, QuizCard> cards,
  MockSettings s,
) {
  final usable = {
    for (final c in cards.values)
      if (c.isVerified &&
          s.types.contains(c.type) &&
          s.difficulties.contains(c.difficulty))
        c.id,
  };
  return pickableEntries(entries, weeks: s.weeks, usable: usable);
}

/// 주차별 문항 수 나누기. [weights] 비율대로 [count]를 나누되(큰 나머지 순),
/// 주차에 있는 문제 수([available])를 넘지 않게 하고 남는 몫은 문제가 남은 주차로 돌린다.
/// 반환: 주차 → 문항 수 (0인 주차는 빠짐). 전체 문제가 모자라면 합이 [count]보다 작다.
Map<int, int> allocateByWeek({
  required int count,
  required Map<int, int> weights,
  required Map<int, int> available,
}) {
  final weeks = [
    for (final w in weights.keys.toList()..sort())
      if ((weights[w] ?? 0) > 0 && (available[w] ?? 0) > 0) w,
  ];
  final result = {for (final w in weeks) w: 0};
  var left = count;
  // 매 바퀴: 아직 자리가 있는 주차끼리 비율대로 나눈다
  while (left > 0) {
    final open = [
      for (final w in weeks)
        if (result[w]! < available[w]!) w,
    ];
    if (open.isEmpty) break;
    final total = open.fold<int>(0, (a, w) => a + weights[w]!);
    final exact = {for (final w in open) w: left * weights[w]! / total};
    var given = 0;
    for (final w in open) {
      final room = available[w]! - result[w]!;
      final n = min(exact[w]!.floor(), room);
      result[w] = result[w]! + n;
      given += n;
    }
    var rest = left - given;
    // 나머지는 소수점이 큰 순으로 한 문제씩
    final byRemainder = [...open]
      ..sort((a, b) {
        final ra = exact[a]! - exact[a]!.floor();
        final rb = exact[b]! - exact[b]!.floor();
        final c = rb.compareTo(ra);
        return c != 0 ? c : weights[b]!.compareTo(weights[a]!);
      });
    for (final w in byRemainder) {
      if (rest == 0) break;
      if (result[w]! < available[w]!) {
        result[w] = result[w]! + 1;
        given++;
        rest--;
      }
    }
    if (given == 0) break;
    left -= given;
  }
  result.removeWhere((_, n) => n == 0);
  return result;
}

/// 모의고사 문항 고르기.
///
/// 1. [mockCandidates]로 범위·유형·난이도·출제 제외·검수 완료를 먼저 거른다.
/// 2. 주차별 비율을 정했으면 [allocateByWeek]로 주차마다 문항 수를 나누고,
///    주차 안에서 B의 [pickBalanced](투표 상위 70% + 하위 30%)로 고른다.
///    비율을 안 정했으면 후보 전체에서 [pickBalanced].
/// 3. 문항 순서는 투표 많은 순. 모자라면 있는 만큼만 (중복 없음).
List<BankEntry> pickMockQuestions(
  Iterable<BankEntry> entries,
  Map<String, QuizCard> cards,
  MockSettings s, {
  Random? random,
}) {
  final rng = random ?? Random();
  final pool = mockCandidates(entries, cards, s);
  if (!s.usesWeekRatio) {
    return pickBalanced(pool, count: s.count, random: rng);
  }
  final byWeek = <int, List<BankEntry>>{};
  for (final e in pool) {
    (byWeek[e.week] ??= []).add(e);
  }
  final plan = allocateByWeek(
    count: s.count,
    weights: {for (final w in byWeek.keys) w: s.weightOf(w)},
    available: {for (final w in byWeek.keys) w: byWeek[w]!.length},
  );
  final picked = [
    for (final MapEntry(key: w, value: n) in plan.entries)
      ...pickBalanced(byWeek[w]!, count: n, random: rng),
  ];
  picked.sort((a, b) => b.voteCount.compareTo(a.voteCount));
  return picked;
}

/// 설정 화면 요약용: 조건에 맞는 문제 수와 실제로 낼 문항 수
({int candidates, int willAsk}) mockPreview(
  Iterable<BankEntry> entries,
  Map<String, QuizCard> cards,
  MockSettings s,
) {
  final pool = mockCandidates(entries, cards, s);
  return (candidates: pool.length, willAsk: min(pool.length, s.count));
}

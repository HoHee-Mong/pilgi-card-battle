import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/card_generator.dart';
import '../../core/models/card.dart';
import '../../core/models/mock_exam.dart';
import '../../core/models/room.dart';
import '../../core/theme/layout.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/boss_sprite.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';
import '../../core/widgets/stat_chip.dart';
import '../bank/bank_repository.dart';
import '../room/room_sheets.dart';
import '../solo/solo_model.dart';
import 'mock_exam_model.dart';
import 'mock_exam_play_screen.dart';
import 'mock_exam_repository.dart';
import 'mock_pick.dart';
import 'rewards_screen.dart';

/// 모의고사 시작 (ink 배경, 보스전 대기 화면).
/// 문항 수(10/20/30)·범위(주차)·주차별 비율·유형·난이도를 고르면
/// 투표 상위 70% + 하위 30%로 문항을 뽑는다 ([pickMockQuestions]).
class MockExamSetupScreen extends ConsumerStatefulWidget {
  const MockExamSetupScreen({super.key, required this.room});

  final Room room;

  @override
  ConsumerState<MockExamSetupScreen> createState() =>
      _MockExamSetupScreenState();
}

class _MockExamSetupScreenState extends ConsumerState<MockExamSetupScreen> {
  int _count = mockCounts.first;

  /// 비어 있으면 전체 주차
  final Set<int> _weeks = {};

  /// 주차별 비율 직접 정하기
  bool _ratioOn = false;
  final Map<int, int> _weekWeights = {};
  final Set<CardType> _types = {...CardType.values};
  final Set<CardDifficulty> _difficulties = {...CardDifficulty.values};
  bool _loading = false;

  MockSettings _settings(List<int> bankWeeks) {
    final inRange = _weeks.isEmpty ? bankWeeks : (_weeks.toList()..sort());
    return MockSettings(
      count: _count,
      weeks: {..._weeks},
      weekWeights: _ratioOn
          ? {for (final w in inRange) w: _weekWeights[w] ?? 2}
          : const {},
      types: {..._types},
      difficulties: {..._difficulties},
    );
  }

  Future<void> _start(MockSettings settings) async {
    setState(() => _loading = true);
    final bank = ref.read(bankRepositoryProvider);
    final List<QuizCard> cards;
    final Map<String, int> votes;
    try {
      final entries = await ref.read(mockBankProvider(widget.room.id).future);
      final known = await ref.read(
        mockBankCardsProvider(widget.room.id).future,
      );
      final picked = pickMockQuestions(entries, known, settings, random: _rng);
      votes = {for (final e in picked) e.cardId: e.voteCount};
      // 본문은 시작할 때 다시 읽는다 (그 사이 고쳐졌을 수 있음)
      final loaded = await bank.cardsByIds([for (final e in picked) e.cardId]);
      // 객관식 보기 순서는 섞는다 (문항 순서는 투표 많은 순 그대로)
      cards = [
        for (final c in loaded)
          if (c.isVerified) shuffleChoices(c, _rng),
      ];
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('문제를 불러오지 못했어요: $e')));
      }
      return;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (cards.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('문제를 불러오지 못했어요. 카드가 지워졌을 수 있어요.')),
      );
      return;
    }
    // 풀이·결과는 하단 탭 없이 전체 화면
    final outcome = await Navigator.of(context, rootNavigator: true)
        .push<String>(
          MaterialPageRoute<String>(
            builder: (_) => MockExamPlayScreen(
              room: widget.room,
              cards: cards,
              votes: votes,
              weeks: _weeks.toList()..sort(),
            ),
          ),
        );
    // "한 판 더": 같은 조건으로 바로 다시 (투표가 바뀌었으면 문항도 바뀐다)
    if (outcome == 'again' && mounted) await _start(settings);
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final entries = ref.watch(mockBankProvider(room.id));
    final cardsAsync = ref.watch(mockBankCardsProvider(room.id));
    final list = entries.value ?? const <BankEntry>[];
    final weeks = bankWeeks(list);
    final settings = _settings(weeks);
    final cardsReady = cardsAsync.hasValue;
    final preview = mockPreview(list, cardsAsync.value ?? const {}, settings);
    final willAsk = cardsReady ? preview.willAsk : 0;
    final plan = settings.usesWeekRatio && cardsReady
        ? weekPlan(list, cardsAsync.value!, settings)
        : const <int, int>{};
    final history = ref.watch(myMockExamsProvider(room.id)).value ?? const [];

    final String summary;
    if (!cardsReady) {
      summary = cardsAsync.hasError ? '문제를 불러오지 못했어요' : '문제를 세는 중…';
    } else if (willAsk == 0) {
      summary = '이 조건에 맞는 문제가 없어요';
    } else {
      summary =
          '조건에 맞는 ${preview.candidates}문제 중 $willAsk문제'
          ' · 제한 시간 ${mockTimeLimitSec(willAsk) ~/ 60}분';
    }

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: SafeArea(
        child: ListView(
          padding: AppLayout.pagePadding(
            context,
            top: AppSpacing.section,
            bottom: AppSpacing.section * 2,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '모의고사',
                    style: AppTextStyles.titleL.copyWith(
                      color: AppColors.paper,
                    ),
                  ),
                ),
                Flexible(
                  child: Semantics(
                    button: true,
                    hint: '방 바꾸기',
                    child: GestureDetector(
                      onTap: () => showRoomPickerSheet(context),
                      child: StatChip(
                        label: shortLabel(room.name, 10),
                        icon: Icons.expand_more_rounded,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.section),
            const Center(child: BossSprite(hp: 1, maxHp: 1, size: 130)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '이번 보스: ${room.name} 모의고사',
              textAlign: TextAlign.center,
              style: AppTextStyles.heading.copyWith(color: AppColors.pink),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '친구들이 "나올 것 같아요"를 많이 누른 문제 70%에\n표가 적은 문제 30%를 섞어 만들어요',
              textAlign: TextAlign.center,
              style: AppTextStyles.label.copyWith(color: AppColors.paper),
            ),
            const SizedBox(height: AppSpacing.section),
            VoteRewardEntry(room: room),
            const SizedBox(height: AppSpacing.section),
            if (entries.isLoading && list.isEmpty)
              const Center(
                child: CircularProgressIndicator(color: AppColors.lime),
              )
            else if (list.isEmpty)
              ChunkyCard(
                shadowColor: AppColors.grape,
                child: Text(
                  '아직 문제은행이 비어 있어요.\n'
                  '"문제은행" 탭에서 내 카드를 올리고 친구들과 투표해 보세요.',
                  style: AppTextStyles.body,
                ),
              )
            else
              _Options(
                count: _count,
                weeks: weeks,
                selected: _weeks,
                ratioOn: _ratioOn,
                weekWeights: settings.weekWeights,
                plan: plan,
                types: _types,
                difficulties: _difficulties,
                onCount: (n) => setState(() => _count = n),
                onAllWeeks: () => setState(_weeks.clear),
                onWeek: (w, on) =>
                    setState(() => on ? _weeks.add(w) : _weeks.remove(w)),
                onRatio: (on) => setState(() => _ratioOn = on),
                onWeight: (w, v) => setState(() => _weekWeights[w] = v),
                onType: (t, on) => setState(() {
                  if (on) {
                    _types.add(t);
                  } else if (_types.length > 1) {
                    _types.remove(t);
                  }
                }),
                onDifficulty: (d, on) => setState(() {
                  if (on) {
                    _difficulties.add(d);
                  } else if (_difficulties.length > 1) {
                    _difficulties.remove(d);
                  }
                }),
                summary: summary,
              ),
            const SizedBox(height: AppSpacing.section),
            ChunkyButton(
              label: willAsk == 0 ? '풀 문제가 없어요' : '모의고사 시작',
              icon: Icons.play_arrow_rounded,
              large: true,
              shadowColor: AppColors.grape,
              loading: _loading,
              onPressed: willAsk == 0 || _loading
                  ? null
                  : () => _start(settings),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '실제 시험처럼 끝까지 풀고 한 번에 제출해요. 문제는 앞뒤로 옮겨 다닐 수 있어요.',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: AppColors.paper),
            ),
            if (history.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.section),
              _History(exams: history),
            ],
          ],
        ),
      ),
    );
  }
}

final _rng = Random();

/// 설정 화면 표시용: 주차별로 실제 몇 문제가 나올지 (뽑기 전 계획)
Map<int, int> weekPlan(
  List<BankEntry> entries,
  Map<String, QuizCard> cards,
  MockSettings s,
) {
  final available = <int, int>{};
  for (final e in mockCandidates(entries, cards, s)) {
    available[e.week] = (available[e.week] ?? 0) + 1;
  }
  return allocateByWeek(
    count: s.count,
    weights: {for (final w in available.keys) w: s.weightOf(w)},
    available: available,
  );
}

class _Options extends StatelessWidget {
  const _Options({
    required this.count,
    required this.weeks,
    required this.selected,
    required this.ratioOn,
    required this.weekWeights,
    required this.plan,
    required this.types,
    required this.difficulties,
    required this.onCount,
    required this.onAllWeeks,
    required this.onWeek,
    required this.onRatio,
    required this.onWeight,
    required this.onType,
    required this.onDifficulty,
    required this.summary,
  });

  final int count;
  final List<int> weeks;
  final Set<int> selected;
  final bool ratioOn;
  final Map<int, int> weekWeights;
  final Map<int, int> plan;
  final Set<CardType> types;
  final Set<CardDifficulty> difficulties;
  final ValueChanged<int> onCount;
  final VoidCallback onAllWeeks;
  final void Function(int week, bool on) onWeek;
  final ValueChanged<bool> onRatio;
  final void Function(int week, int weight) onWeight;
  final void Function(CardType type, bool on) onType;
  final void Function(CardDifficulty d, bool on) onDifficulty;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final ratioWeeks = weekWeights.keys.toList()..sort();
    return ChunkyCard(
      shadowColor: AppColors.grape,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('문항 수', style: AppTextStyles.heading),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final n in mockCounts)
                ChoiceChip(
                  label: Text('$n문항'),
                  selected: count == n,
                  onSelected: (_) => onCount(n),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.section),
          const Text('범위', style: AppTextStyles.heading),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ChoiceChip(
                label: const Text('전체'),
                selected: selected.isEmpty,
                onSelected: (_) => onAllWeeks(),
              ),
              for (final w in weeks)
                FilterChip(
                  label: Text('$w주차'),
                  selected: selected.contains(w),
                  onSelected: (on) => onWeek(w, on),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              value: ratioOn,
              onChanged: onRatio,
              contentPadding: EdgeInsets.zero,
              dense: true,
              activeThumbColor: AppColors.grape,
              title: const Text('주차별 비율 정하기', style: AppTextStyles.heading),
              subtitle: Text(
                ratioOn ? '주차마다 적게·보통·많이를 골라요' : '끄면 범위 전체에서 골라요',
                style: AppTextStyles.caption,
              ),
            ),
          ),
          if (ratioOn)
            for (final w in ratioWeeks)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text('$w주차', style: AppTextStyles.label),
                    ),
                    Expanded(
                      child: Wrap(
                        spacing: AppSpacing.xs,
                        children: [
                          for (final v in kWeekWeights)
                            ChoiceChip(
                              label: Text(weekWeightLabel(v)),
                              selected: weekWeights[w] == v,
                              onSelected: (_) => onWeight(w, v),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ),
                    Text('${plan[w] ?? 0}문제', style: AppTextStyles.chip),
                  ],
                ),
              ),
          const SizedBox(height: AppSpacing.section),
          const Text('유형', style: AppTextStyles.heading),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final t in CardType.values)
                FilterChip(
                  label: Text(CardGenerator.typeLabel(t)),
                  selected: types.contains(t),
                  onSelected: (on) => onType(t, on),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.section),
          const Text('난이도', style: AppTextStyles.heading),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final d in CardDifficulty.values)
                FilterChip(
                  label: Text(d.label),
                  selected: difficulties.contains(d),
                  onSelected: (on) => onDifficulty(d, on),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.section),
          Text(summary, style: AppTextStyles.label),
        ],
      ),
    );
  }
}

/// 이 방에서 내가 본 모의고사 (최근 5개)
class _History extends StatelessWidget {
  const _History({required this.exams});

  final List<MockExam> exams;

  @override
  Widget build(BuildContext context) {
    return ChunkyCard(
      title: '내 모의고사 기록',
      shadowColor: AppColors.grape,
      child: Column(
        children: [
          for (final e in exams.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${e.startedAt.month}/${e.startedAt.day} · ${e.total}문항'
                      '${e.weeks.isEmpty ? '' : ' · ${e.weeks.join(',')}주차'}',
                      style: AppTextStyles.bodyS,
                    ),
                  ),
                  Text(
                    '${e.score}/${e.total} · ${percentOf(e.score, e.total)}%',
                    style: AppTextStyles.chip,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

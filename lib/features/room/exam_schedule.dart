import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/subject.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';
import '../../core/widgets/stat_chip.dart';
import '../../fx/haptics.dart';
import '../subjects/subject_providers.dart';

/// 날짜만 남긴다 (기기 현지 날짜 기준, 시각·시간대 무시)
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// 오늘부터 시험일까지 남은 날 (현지 달력 기준). 지난 시험은 음수.
///
/// 시각을 빼고 연·월·일만 비교한다. 서머타임처럼 하루가 23·25시간인 날에도
/// 어긋나지 않게 UTC 자정끼리 뺀다.
int daysUntil(DateTime examDate, {DateTime? now}) {
  final t = now ?? DateTime.now();
  final a = DateTime.utc(t.year, t.month, t.day);
  final b = DateTime.utc(examDate.year, examDate.month, examDate.day);
  return b.difference(a).inDays;
}

/// D-day 글자: "D-7", "D-Day", "종료된 시험"
String ddayText(DateTime examDate, {DateTime? now}) {
  final d = daysUntil(examDate, now: now);
  if (d > 0) return 'D-$d';
  if (d == 0) return 'D-Day';
  return '종료된 시험';
}

/// 시험일이 있는 과목만, 다가오는 시험(가까운 순) → 끝난 시험(최근 순).
List<Subject> examSchedule(List<Subject> subjects, {DateTime? now}) {
  final withDate = subjects.where((s) => s.examDate != null).toList();
  final upcoming =
      withDate.where((s) => daysUntil(s.examDate!, now: now) >= 0).toList()
        ..sort((a, b) => a.examDate!.compareTo(b.examDate!));
  final ended =
      withDate.where((s) => daysUntil(s.examDate!, now: now) < 0).toList()
        ..sort((a, b) => b.examDate!.compareTo(a.examDate!));
  return [...upcoming, ...ended];
}

/// 시험일만 바꾼 과목 (null이면 시험일 지우기). `Subject.copyWith`는 null로 못 지워서 따로 만든다.
Subject withExamDate(Subject s, DateTime? date) => Subject(
  id: s.id,
  ownerId: s.ownerId,
  name: s.name,
  examDate: date == null ? null : dateOnly(date),
  createdAt: s.createdAt,
);

/// 로비 "시험 일정" 카드: 과목별 D-day 목록, 등록·수정·삭제.
///
/// 시험일은 내 과목 문서(`subjects/{id}.examDate`)에 저장된다 — 내 계정에만 있고,
/// 새로고침·재실행해도 남는다. 과목 이름·삭제 등 나머지는 과목 화면(A) 그대로.
class ExamScheduleCard extends ConsumerWidget {
  const ExamScheduleCard({super.key});

  /// 홈에 보여 줄 최대 줄 수 (나머지는 "더 보기")
  static const maxRows = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(mySubjectsProvider);
    final subjects = async.value ?? const <Subject>[];
    final list = examSchedule(subjects);
    final noDate = subjects.where((s) => s.examDate == null).toList();

    return ChunkyCard(
      title: '시험 일정',
      trailing: noDate.isEmpty
          ? null
          : TextButton.icon(
              onPressed: () => _add(context, ref, noDate),
              icon: const Icon(Icons.add_rounded),
              label: const Text('등록'),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (async.isLoading && subjects.isEmpty)
            const Text('불러오는 중이에요', style: AppTextStyles.label)
          else if (subjects.isEmpty)
            const Text(
              '과목을 먼저 만들면 시험 날짜를 등록할 수 있어요.',
              style: AppTextStyles.label,
            )
          else if (list.isEmpty)
            const Text(
              '등록된 시험이 없어요. 오른쪽 위 "등록"을 눌러 시험 날짜를 넣어 보세요.',
              style: AppTextStyles.label,
            ),
          for (final s in list.take(maxRows))
            _Row(
              subject: s,
              onEdit: () => _pick(context, ref, s),
              onDelete: () => _delete(context, ref, s),
            ),
          if (list.length > maxRows)
            TextButton(
              onPressed: () => _showAll(context, ref, list),
              child: Text('전체 ${list.length}개 보기'),
            ),
        ],
      ),
    );
  }

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    List<Subject> noDate,
  ) async {
    final subject = noDate.length == 1
        ? noDate.first
        : await showModalBottomSheet<Subject>(
            context: context,
            useSafeArea: true,
            builder: (ctx) => ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(AppSpacing.page),
              children: [
                const Text('어느 과목 시험인가요?', style: AppTextStyles.titleM),
                const SizedBox(height: AppSpacing.md),
                for (final s in noDate)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ChunkyButton(
                      label: s.name,
                      color: AppColors.paper,
                      onPressed: () => Navigator.pop(ctx, s),
                    ),
                  ),
              ],
            ),
          );
    if (subject == null || !context.mounted) return;
    await _pick(context, ref, subject);
  }

  Future<void> _pick(BuildContext context, WidgetRef ref, Subject s) async {
    final now = DateTime.now();
    final initial = s.examDate ?? now.add(const Duration(days: 7));
    final first = DateTime(now.year - 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? now : initial,
      firstDate: first,
      lastDate: DateTime(now.year + 3),
      helpText: '${s.name} 시험 날짜',
    );
    if (picked == null || !context.mounted) return;
    await _save(context, ref, withExamDate(s, picked), '시험 날짜를 저장했어요');
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Subject s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.name} 시험 일정을 지울까요?'),
        content: const Text('과목과 카드는 그대로 남아요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('그대로 두기'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _save(context, ref, withExamDate(s, null), '시험 일정을 지웠어요');
  }

  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    Subject next,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(subjectRepositoryProvider).update(next);
      Haptics.light();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('저장하지 못했어요. 잠시 후 다시 해 주세요.')),
      );
    }
  }

  void _showAll(BuildContext context, WidgetRef ref, List<Subject> list) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          const Text('시험 일정', style: AppTextStyles.titleM),
          const SizedBox(height: AppSpacing.md),
          for (final s in list)
            _Row(
              subject: s,
              onEdit: () {
                Navigator.pop(ctx);
                _pick(context, ref, s);
              },
              onDelete: () {
                Navigator.pop(ctx);
                _delete(context, ref, s);
              },
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.subject,
    required this.onEdit,
    required this.onDelete,
  });

  final Subject subject;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final date = subject.examDate!;
    final days = daysUntil(date);
    final color = days < 0
        ? AppColors.cream
        : days == 0
        ? AppColors.pink
        : days <= 7
        ? AppColors.sun
        : AppColors.lime;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        children: [
          StatChip(label: ddayText(date), color: color),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${subject.name} 시험',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w900,
                    color: days < 0 ? AppColors.inkSub : AppColors.ink,
                  ),
                ),
                Text(
                  '${date.year}.${date.month}.${date.day}',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '날짜 바꾸기',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_calendar_rounded),
          ),
          IconButton(
            tooltip: '일정 지우기',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

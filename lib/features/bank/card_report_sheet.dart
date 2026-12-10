import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/user_profile.dart';
import '../../core/models/card.dart';
import '../../core/models/room.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';
import '../../core/widgets/stat_chip.dart';
import '../../fx/haptics.dart';
import 'bank_repository.dart';
import 'card_report.dart';

/// 방의 신고 목록 (문제은행 배지·상세 시트용)
final roomReportsProvider = StreamProvider.autoDispose
    .family<List<CardReport>, String>(
      (ref, roomId) =>
          ref.watch(reportRepositoryProvider).watchRoomReports(roomId),
    );

final _entryProvider = StreamProvider.autoDispose
    .family<BankEntry?, (String, String)>(
      (ref, key) =>
          ref.watch(bankRepositoryProvider).watchEntry(key.$1, key.$2),
    );

/// 문제은행 카드 상세: 문제·정답·해설 확인, 오류 신고, (방장·만든 사람) 신고 처리·출제 제외.
Future<void> showCardDetailSheet(
  BuildContext context, {
  required Room room,
  required BankEntry entry,
  QuizCard? card,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          AppSpacing.section * 2,
        ),
        child: _CardDetail(room: room, entry: entry, card: card),
      ),
    ),
  );
}

class _CardDetail extends ConsumerStatefulWidget {
  const _CardDetail({required this.room, required this.entry, this.card});

  final Room room;
  final BankEntry entry;
  final QuizCard? card;

  @override
  ConsumerState<_CardDetail> createState() => _CardDetailState();
}

class _CardDetailState extends ConsumerState<_CardDetail> {
  bool _showAnswer = false;
  bool _reporting = false;
  bool _busy = false;
  ReportReason? _reason;
  final _detail = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit(String uid) async {
    final problem = validateReport(_reason, _detail.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final nickname = ref.read(nicknameProvider).value ?? '';
      await ref
          .read(reportRepositoryProvider)
          .submit(
            roomId: widget.room.id,
            cardId: widget.entry.cardId,
            uid: uid,
            nickname: nickname,
            reason: _reason!,
            detail: _detail.text,
          );
      Haptics.light();
      if (!mounted) return;
      setState(() => _reporting = false);
      _toast('신고했어요. 방장이나 문제를 만든 사람이 확인할 거예요.');
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ReportException
              ? e.message
              : '신고하지 못했어요. 잠시 후 다시 해 주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(CardReport r, ReportStatus next, String uid) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(reportRepositoryProvider)
          .setStatus(room: widget.room, report: r, next: next, uid: uid);
      Haptics.light();
      _toast('"${next.label}"(으)로 바꿨어요');
    } catch (e) {
      _toast(e is ReportException ? e.message : '바꾸지 못했어요. 잠시 후 다시 해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleExcluded(BankEntry entry, String uid) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(reportRepositoryProvider)
          .setExcluded(
            room: widget.room,
            entry: entry,
            card: widget.card,
            uid: uid,
            excluded: !entry.excluded,
          );
      Haptics.light();
      _toast(entry.excluded ? '다음 판부터 다시 출제돼요' : '다음 판부터 출제에서 빠져요');
    } catch (e) {
      _toast(e is ReportException ? e.message : '바꾸지 못했어요. 잠시 후 다시 해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(uidProvider);
    final card = widget.card;
    final entry =
        ref
            .watch(_entryProvider((widget.room.id, widget.entry.cardId)))
            .value ??
        widget.entry;
    final reports =
        (ref.watch(roomReportsProvider(widget.room.id)).value ?? const [])
            .where((r) => r.cardId == entry.cardId)
            .toList();
    final mine = uid == null
        ? null
        : reports.where((r) => r.reporterId == uid).firstOrNull;
    final manager =
        uid != null &&
        canManageReports(room: widget.room, uid: uid, entry: entry, card: card);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Expanded(child: Text('문제 확인', style: AppTextStyles.titleM)),
            if (entry.excluded)
              const StatChip(
                label: '출제 제외 중',
                icon: Icons.block_rounded,
                color: AppColors.wrong,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (card == null)
          const Text('지워졌거나 불러오지 못한 문제예요.', style: AppTextStyles.label)
        else
          ChunkyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${card.week}주차 · ${card.ownerNickname}',
                  style: AppTextStyles.caption,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(card.question, style: AppTextStyles.heading),
                if (card.choices.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  for (final (i, c) in card.choices.indexed)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text('${i + 1}. $c', style: AppTextStyles.body),
                    ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (_showAnswer) ...[
                  Text('정답: ${card.answer}', style: AppTextStyles.heading),
                  if (card.explanation.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(card.explanation, style: AppTextStyles.bodyS),
                  ],
                ] else
                  TextButton.icon(
                    onPressed: () => setState(() => _showAnswer = true),
                    icon: const Icon(Icons.visibility_rounded),
                    label: const Text('정답·해설 보기'),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.section),
        // ---- 신고 ----
        if (uid != null && card != null) ...[
          if (mine != null)
            ChunkyCard(
              color: AppColors.cream,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                '내 신고: ${mine.reason.label} · ${mine.status.label}',
                style: AppTextStyles.label,
              ),
            )
          else if (!_reporting)
            ChunkyButton(
              label: '오류 신고',
              icon: Icons.flag_rounded,
              color: AppColors.paper,
              onPressed: () => setState(() => _reporting = true),
            )
          else
            _reportForm(uid),
        ],
        // ---- 처리 (방장·만든 사람) ----
        if (manager) ...[
          const SizedBox(height: AppSpacing.section),
          const Text('신고 처리', style: AppTextStyles.heading),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            '방장이나 문제를 만든 사람만 볼 수 있어요. 바꾼 내용은 다음 판부터 적용돼요.',
            style: AppTextStyles.caption,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (reports.isEmpty)
            const Text('들어온 신고가 없어요.', style: AppTextStyles.label),
          for (final r in reports) _reportRow(r, uid),
          const SizedBox(height: AppSpacing.md),
          ChunkyButton(
            label: entry.excluded ? '다시 출제하기' : '출제에서 빼기',
            icon: entry.excluded
                ? Icons.restart_alt_rounded
                : Icons.block_rounded,
            color: entry.excluded ? AppColors.lime : AppColors.sun,
            loading: _busy,
            onPressed: _busy ? null : () => _toggleExcluded(entry, uid),
          ),
        ],
      ],
    );
  }

  Widget _reportForm(String uid) {
    return ChunkyCard(
      color: AppColors.cream,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('무엇이 잘못됐나요?', style: AppTextStyles.heading),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final r in ReportReason.values)
                ChoiceChip(
                  label: Text(r.label),
                  selected: _reason == r,
                  onSelected: _busy
                      ? null
                      : (_) => setState(() {
                          _reason = r;
                          _error = null;
                        }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _detail,
            maxLength: kReportDetailMax,
            maxLines: 3,
            minLines: 1,
            enabled: !_busy,
            decoration: InputDecoration(
              hintText: _reason == ReportReason.other
                  ? '어떤 점이 잘못됐는지 적어 주세요 (필수)'
                  : '자세한 내용 (선택)',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                _error!,
                style: AppTextStyles.label.copyWith(color: AppColors.pink),
              ),
            ),
          Row(
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _reporting = false;
                        _error = null;
                      }),
                child: const Text('취소'),
              ),
              const Spacer(),
              ChunkyButton(
                label: '신고하기',
                expand: false,
                loading: _busy,
                onPressed: _busy ? null : () => _submit(uid),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reportRow(CardReport r, String uid) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ChunkyCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        radius: AppRadius.button,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${r.reporterNickname.isEmpty ? '친구' : r.reporterNickname} · '
              '${r.reason.label}',
              style: AppTextStyles.label,
            ),
            if (r.detail.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(r.detail, style: AppTextStyles.bodyS),
            ],
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final s in ReportStatus.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: r.status == s,
                    onSelected: _busy || r.status == s
                        ? null
                        : (_) => _setStatus(r, s, uid),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

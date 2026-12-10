import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/models/attempt.dart';
import '../../core/models/card.dart';
import '../../core/theme/layout.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/stat_chip.dart';
import '../bank/bank_repository.dart';
import '../room/room_providers.dart';
import '../solo/quiz_question_view.dart';
import '../solo/solo_providers.dart';
import 'review_repository.dart';
import 'review_rules.dart';

/// 오늘의 복습 풀기 (ink 배경). 한 문제씩 풀고 바로 채점.
///
/// - 맞히면 다음 단계(3일·7일 뒤), 틀리면 내일 1일 복습부터 다시
/// - 결과는 풀이 기록에도 남겨 오답 노트에 반영된다 (mode: solo)
/// - 지워진 문제는 일정을 끝내고, 지금 방에서 출제 제외된 문제는 이번 복습에서 뺀다
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key, required this.items});

  final List<ReviewItem> items;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  List<(ReviewItem, QuizCard)>? _queue;
  String? _error;
  String? _notice;
  int _index = 0;
  int _correct = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = ref.read(uidProvider);
    if (uid == null) {
      setState(() => _error = '로그인이 필요해요.');
      return;
    }
    try {
      final bank = ref.read(bankRepositoryProvider);
      final cards = await bank.cardsByIds([
        for (final i in widget.items) i.cardId,
      ]);
      final byId = {for (final c in cards) c.id: c};
      // 지워진(또는 읽을 수 없게 된) 문제는 일정을 끝낸다
      final gone = [
        for (final i in widget.items)
          if (!byId.containsKey(i.cardId)) i.cardId,
      ];
      final repo = ref.read(reviewRepositoryProvider);
      for (final id in gone) {
        await repo.close(uid, id);
      }
      // 지금 방에서 출제 제외된 문제는 이번 복습에서 뺀다 (일정은 그대로)
      final room = ref.read(currentRoomProvider).value;
      var excluded = <String>{};
      if (room != null) {
        final all = await bank.watchBank(room.id).first;
        excluded = {
          for (final e in all)
            if (e.excluded) e.cardId,
        };
      }
      final queue = [
        for (final i in widget.items)
          if (byId[i.cardId] != null && !excluded.contains(i.cardId))
            (i, byId[i.cardId]!),
      ];
      final skipped =
          gone.length +
          widget.items.where((i) => excluded.contains(i.cardId)).length;
      if (!mounted) return;
      setState(() {
        _queue = queue;
        if (skipped > 0) {
          _notice = '지워졌거나 출제 제외된 문제 $skipped개는 뺐어요.';
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = '복습 문제를 불러오지 못했어요.');
    }
  }

  Future<void> _onAnswered(ReviewItem item, QuizCard card, bool correct) async {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    if (correct) _correct++;
    // 풀이 기록과 일정이 같은 시각을 쓰게 (다시 맞출 때 "또 틀림"으로 두 번 세지 않게)
    final at = DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
    );
    setState(() => _saving = true);
    try {
      final next = applyReview(item, correct: correct, at: at);
      await ref.read(reviewRepositoryProvider).save(uid, next);
      final attempts = ref.read(attemptRepositoryProvider);
      await attempts.saveAttempts(uid, [
        Attempt(
          id: attempts.newId(uid),
          cardId: card.id,
          subjectId: card.subjectId,
          concept: card.concept,
          correct: correct,
          mode: AttemptMode.solo,
          at: at,
        ),
      ]);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('복습 결과를 저장하지 못했어요. 인터넷 연결을 확인해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = _queue;
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.paper,
        title: const Text('오늘의 복습'),
      ),
      body: SafeArea(
        child: _error != null
            ? _Center(_error!)
            : queue == null
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.paper),
              )
            : queue.isEmpty
            ? _Center(_notice ?? '오늘 복습할 문제가 없어요.')
            : _index >= queue.length
            ? _done(queue.length)
            : _question(queue),
      ),
    );
  }

  Widget _question(List<(ReviewItem, QuizCard)> queue) {
    final (item, card) = queue[_index];
    final last = _index + 1 >= queue.length;
    return ListView(
      padding: AppLayout.pagePadding(
        context,
        top: AppSpacing.lg,
        bottom: AppSpacing.section * 2,
      ),
      children: [
        if (_notice != null && _index == 0) ...[
          Text(
            _notice!,
            style: AppTextStyles.label.copyWith(color: AppColors.paper),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        Text(
          '${_index + 1} / ${queue.length}',
          style: AppTextStyles.heading.copyWith(color: AppColors.paper),
        ),
        const SizedBox(height: AppSpacing.md),
        QuizQuestionView(
          key: ValueKey(card.id),
          card: card,
          badge: StatChip(
            label: item.isOverdue(reviewDay(DateTime.now()))
                ? '밀린 ${item.currentOffset}일 복습'
                : '${item.currentOffset}일 복습',
            color: AppColors.sun,
          ),
          nextLabel: last ? '복습 끝내기' : '다음 문제',
          onAnswered: (correct, _) => _onAnswered(item, card, correct),
          onNext: () {
            if (_saving) return;
            setState(() => _index++);
          },
        ),
      ],
    );
  }

  Widget _done(int total) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '복습 끝!',
            style: AppTextStyles.titleL.copyWith(color: AppColors.lime),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '$total문제 중 $_correct문제 맞혔어요.\n'
            '맞힌 문제는 다음 단계로, 틀린 문제는 내일 다시 나와요.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: AppColors.paper),
          ),
          const SizedBox(height: AppSpacing.section),
          ChunkyButton(
            label: '로비로',
            expand: false,
            color: AppColors.lime,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );
}

class _Center extends StatelessWidget {
  const _Center(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppTextStyles.body.copyWith(color: AppColors.paper),
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/card_generator.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/models/card.dart';
import '../../core/models/room.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';
import '../../core/widgets/stat_chip.dart';
import '../../fx/haptics.dart';
import '../../fx/sound.dart';
import '../bank/bank_repository.dart';
import '../room/progress_repository.dart';
import '../room/progress_rules.dart';
import '../subjects/arcade_app_bar.dart';
import 'mock_exam_repository.dart';
import 'rewards_screen.dart';

/// 간편 투표 순서: 내가 아직 안 누른 문제만, 표가 적은 문제부터 (투표 쏠림 방지),
/// 표가 같으면 최근에 올라온 문제부터, 내가 올린 문제는 맨 뒤.
/// 출제 제외·초안·본문 없는 카드는 빠진다.
List<BankEntry> quickVoteQueue(
  Iterable<BankEntry> entries,
  Map<String, QuizCard> cards,
  String uid,
) {
  final list = [
    for (final e in entries)
      if (!e.excluded &&
          !e.votedBy(uid) &&
          (cards[e.cardId]?.isVerified ?? false))
        e,
  ];
  list.sort((a, b) {
    final mineA = a.addedBy == uid ? 1 : 0;
    final mineB = b.addedBy == uid ? 1 : 0;
    if (mineA != mineB) return mineA.compareTo(mineB);
    final v = a.voteCount.compareTo(b.voteCount);
    return v != 0 ? v : b.addedAt.compareTo(a.addedAt);
  });
  return list;
}

/// 간편 투표: 문제를 한 장씩 넘기며 "나올 것 같아요" / "넘기기"만 누른다.
/// 투표는 B의 [BankRepository.toggleVote], XP는 [ProgressRepository.record] 한 곳으로.
class QuickVoteScreen extends ConsumerStatefulWidget {
  const QuickVoteScreen({super.key, required this.room});

  final Room room;

  @override
  ConsumerState<QuickVoteScreen> createState() => _QuickVoteScreenState();
}

class _QuickVoteScreenState extends ConsumerState<QuickVoteScreen> {
  /// 화면을 연 순간의 순서 (투표하면서 목록이 바뀌어도 순서는 그대로)
  List<BankEntry>? _queue;
  int _index = 0;
  int _voted = 0;
  int _xp = 0;
  bool _showAnswer = false;
  bool _busy = false;

  void _next() => setState(() {
    _index++;
    _showAnswer = false;
  });

  Future<void> _vote(BankEntry entry) async {
    final uid = ref.read(uidProvider);
    if (uid == null || _busy) return;
    setState(() => _busy = true);
    Haptics.light();
    Sound.play(Sfx.vote);
    try {
      final votedNow = await ref
          .read(bankRepositoryProvider)
          .toggleVote(roomId: widget.room.id, cardId: entry.cardId, uid: uid);
      if (votedNow) {
        _voted++;
        _xp += await ref
            .read(progressRepositoryProvider)
            .record(uid, XpEvent.vote);
      }
      if (mounted) _next();
    } on BankException catch (e) {
      _toast(e.message);
      if (mounted) _next();
    } catch (_) {
      _toast('투표하지 못했어요. 잠시 후 다시 눌러 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(uidProvider) ?? '';
    final entries = ref.watch(mockBankProvider(widget.room.id));
    final cards = ref.watch(mockBankCardsProvider(widget.room.id));
    if (_queue == null && entries.hasValue && cards.hasValue) {
      _queue = quickVoteQueue(entries.value!, cards.value!, uid);
    }
    final queue = _queue;
    final cardMap = cards.value ?? const <String, QuizCard>{};

    return Scaffold(
      appBar: ArcadeAppBar(
        trailing: [
          if (queue != null && queue.isNotEmpty && _index < queue.length)
            StatChip(label: '${_index + 1}/${queue.length}'),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          AppSpacing.section * 2,
        ),
        children: [
          ArcadeTitle(
            title: '간편 투표',
            subtitle: '${widget.room.name} · 나올 것 같으면 ★, 아니면 넘기기',
          ),
          const SizedBox(height: AppSpacing.section),
          if (queue == null)
            if (entries.hasError || cards.hasError)
              const ArcadeEmpty(message: '문제를 불러오지 못했어요.')
            else
              const Center(child: CircularProgressIndicator())
          else if (queue.isEmpty)
            const ArcadeEmpty(
              message: '지금 투표할 문제가 없어요.\n모든 문제에 투표했거나 문제은행이 비어 있어요.',
            )
          else if (_index >= queue.length)
            _Done(seen: queue.length, voted: _voted, xp: _xp, room: widget.room)
          else
            ..._current(queue[_index], cardMap[queue[_index].cardId]),
        ],
      ),
    );
  }

  List<Widget> _current(BankEntry entry, QuizCard? card) {
    if (card == null) {
      // 그 사이 문제은행에서 빠진 카드
      return [
        const ArcadeEmpty(message: '문제은행에서 빠진 문제예요.'),
        const SizedBox(height: AppSpacing.section),
        ChunkyButton(label: '다음 문제', color: AppColors.paper, onPressed: _next),
      ];
    }
    return [
      ChunkyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                StatChip(
                  label: '${card.week}주차',
                  color: AppColors.cyan,
                  border: false,
                ),
                StatChip(
                  label: CardGenerator.typeLabel(card.type),
                  color: AppColors.cream,
                  border: false,
                ),
                StatChip(
                  label: card.difficulty.label,
                  color: AppColors.cream,
                  border: false,
                ),
                StatChip(
                  label: entry.voteCount == 0
                      ? '아직 표 없음'
                      : '★ ${entry.voteCount}',
                  color: AppColors.sun,
                  border: false,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(card.question, style: AppTextStyles.titleM),
            if (card.type == CardType.mcq) ...[
              const SizedBox(height: AppSpacing.sm),
              for (final (i, c) in card.choices.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    '${String.fromCharCode(65 + i)}. $c',
                    style: AppTextStyles.body,
                  ),
                ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (_showAnswer)
              ChunkyCard(
                color: AppColors.lime,
                radius: AppRadius.button,
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('정답: ${card.answer}', style: AppTextStyles.heading),
                    if (card.explanation.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(card.explanation, style: AppTextStyles.bodyS),
                    ],
                  ],
                ),
              )
            else
              TextButton.icon(
                onPressed: () => setState(() => _showAnswer = true),
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('정답 보기'),
              ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '올린 사람: ${entry.addedByNickname}',
              style: AppTextStyles.caption,
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.section),
      Row(
        children: [
          Expanded(
            child: ChunkyButton(
              label: '넘기기',
              icon: Icons.skip_next_rounded,
              color: AppColors.paper,
              large: true,
              onPressed: _busy ? null : _next,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: ChunkyButton(
              label: '나올 것 같아요',
              icon: Icons.star_rounded,
              color: AppColors.sun,
              large: true,
              loading: _busy,
              onPressed: _busy ? null : () => _vote(entry),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        '표가 적은 문제부터 보여 줘요. 투표 1번에 ${XpEvent.vote.xp} XP (하루 $kVoteXpPerDay번까지)',
        textAlign: TextAlign.center,
        style: AppTextStyles.caption,
      ),
    ];
  }
}

class _Done extends StatelessWidget {
  const _Done({
    required this.seen,
    required this.voted,
    required this.xp,
    required this.room,
  });

  final int seen;
  final int voted;
  final int xp;
  final Room room;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChunkyCard(
          color: AppColors.sun,
          child: Column(
            children: [
              const Icon(Icons.star_rounded, size: 56, color: AppColors.ink),
              const SizedBox(height: AppSpacing.sm),
              Text('$seen문제를 다 봤어요', style: AppTextStyles.titleM),
              const SizedBox(height: AppSpacing.xs),
              Text(
                voted == 0 ? '이번엔 투표하지 않았어요' : '$voted표를 던졌어요 · +$xp XP',
                style: AppTextStyles.heading,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '친구들의 표가 모여 모의고사 문제가 돼요',
                style: AppTextStyles.caption.copyWith(color: AppColors.ink),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.section),
        ChunkyButton(
          label: '오늘의 보상 보기',
          icon: Icons.card_giftcard_rounded,
          color: AppColors.lime,
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => RewardsScreen(room: room)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        ChunkyButton(
          label: '모의고사로 돌아가기',
          color: AppColors.paper,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

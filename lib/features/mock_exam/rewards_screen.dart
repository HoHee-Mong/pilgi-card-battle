import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/models/progress.dart';
import '../../core/models/room.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';
import '../../core/widgets/stat_chip.dart';
import '../../fx/haptics.dart';
import '../../fx/sound.dart';
import '../room/progress_repository.dart';
import '../room/progress_rules.dart';
import '../subjects/arcade_app_bar.dart';
import 'quick_vote_screen.dart';

/// 투표 퀘스트 ("‘나올 것 같아요’ 5번 누르기")
Quest get _voteQuest => kDailyQuests.firstWhere((q) => q.id == 'vote5');

/// 오늘 투표로 받은 XP (하루 [kVoteXpPerDay]번까지 + 퀘스트 보상)
int todayVoteXp(Progress p, DateTime now) {
  if (p.day != dayKey(now)) return 0;
  final perVote =
      (p.votes < kVoteXpPerDay ? p.votes : kVoteXpPerDay) * XpEvent.vote.xp;
  final quest = p.claimed.contains(_voteQuest.id) ? _voteQuest.xp : 0;
  return perVote + quest;
}

/// 오늘 출석 보상을 받으면 이어지는 연속 출석 일수 (보상 화면 표시용)
int streakIfCheckIn(Progress p, DateTime now) => applyCheckIn(p, now).streak;

/// 투표·출석 보상 화면 (14주차 피드백 "투표 참여 부족").
/// 출석 보상은 하루 한 번 [XpEvent.checkIn], 투표 XP는 투표할 때 자동으로 쌓인다.
class RewardsScreen extends ConsumerStatefulWidget {
  const RewardsScreen({super.key, this.room});

  /// 있으면 "간편 투표 하러 가기" 버튼을 보여 준다
  final Room? room;

  @override
  ConsumerState<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends ConsumerState<RewardsScreen> {
  bool _claiming = false;

  Future<void> _claim() async {
    final uid = ref.read(uidProvider);
    if (uid == null || _claiming) return;
    setState(() => _claiming = true);
    final gained = await ref
        .read(progressRepositoryProvider)
        .record(uid, XpEvent.checkIn);
    if (!mounted) return;
    setState(() => _claiming = false);
    if (gained <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('오늘 출석 보상은 이미 받았거나 저장하지 못했어요')),
      );
      return;
    }
    Haptics.medium();
    Sound.play(Sfx.correct);
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: ChunkyCard(
          color: AppColors.sun,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                size: 64,
                color: AppColors.ink,
              ),
              const SizedBox(height: AppSpacing.sm),
              const Text('출석 보상!', style: AppTextStyles.titleL),
              const SizedBox(height: AppSpacing.xs),
              Text('+$gained XP', style: AppTextStyles.titleM),
              const SizedBox(height: AppSpacing.section),
              ChunkyButton(
                label: '좋아요',
                color: AppColors.lime,
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(myProgressProvider).value ?? const Progress();
    final now = DateTime.now();
    final claimed = checkInClaimed(p, now);
    final streak = claimed ? p.streak : streakIfCheckIn(p, now);
    final (level, into, need) = levelOf(p.xp);
    final votesToday = p.day == dayKey(now) ? p.votes : 0;
    final quest = _voteQuest;
    final questDone = p.day == dayKey(now) && p.claimed.contains(quest.id);

    return Scaffold(
      appBar: ArcadeAppBar(
        trailing: [StatChip(label: 'Lv.$level ${titleOf(level)}')],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          AppSpacing.section * 2,
        ),
        children: [
          ArcadeTitle(title: '오늘의 보상', subtitle: '다음 레벨까지 ${need - into} XP'),
          const SizedBox(height: AppSpacing.section),
          // ---- 출석 ----
          ChunkyCard(
            title: '출석 보상',
            trailing: StatChip(
              label: '$streak일 연속',
              icon: Icons.local_fire_department_rounded,
              color: AppColors.sun,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StreakStrip(streak: streak, claimedToday: claimed),
                const SizedBox(height: AppSpacing.md),
                Text(
                  '매일 들어와서 받으면 연속 출석이 이어져요. 7일째부터 매일 ${checkInXp(7)} XP!',
                  style: AppTextStyles.caption,
                ),
                const SizedBox(height: AppSpacing.md),
                ChunkyButton(
                  label: claimed
                      ? '오늘 출석 보상 받았어요'
                      : '출석 보상 받기 +${checkInXp(streak)} XP',
                  icon: claimed
                      ? Icons.check_rounded
                      : Icons.card_giftcard_rounded,
                  color: AppColors.sun,
                  loading: _claiming,
                  onPressed: claimed || _claiming ? null : _claim,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.section),
          // ---- 투표 ----
          ChunkyCard(
            title: '투표 보상',
            trailing: StatChip(
              label: '오늘 +${todayVoteXp(p, now)} XP',
              color: AppColors.lime,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('오늘 $votesToday번 투표했어요', style: AppTextStyles.heading),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '“나올 것 같아요” 1번에 ${XpEvent.vote.xp} XP (하루 $kVoteXpPerDay번까지)',
                  style: AppTextStyles.caption,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(quest.title, style: AppTextStyles.bodyS),
                    ),
                    Text(
                      questDone
                          ? '완료 +${quest.xp}'
                          : '${quest.progressOf(p.day == dayKey(now) ? p : const Progress())}/${quest.target}',
                      style: AppTextStyles.chip,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: LinearProgressIndicator(
                    value: questDone
                        ? 1
                        : (votesToday / quest.target).clamp(0, 1).toDouble(),
                    minHeight: 12,
                    color: AppColors.grape,
                    backgroundColor: AppColors.cream,
                  ),
                ),
                if (widget.room != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  ChunkyButton(
                    label: '간편 투표 하러 가기',
                    icon: Icons.star_rounded,
                    color: AppColors.lime,
                    onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => QuickVoteScreen(room: widget.room!),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 1~7일 출석 칸. 오늘까지 채운 날은 sun, 7일째는 최고 보상.
class _StreakStrip extends StatelessWidget {
  const _StreakStrip({required this.streak, required this.claimedToday});

  final int streak;
  final bool claimedToday;

  @override
  Widget build(BuildContext context) {
    // 7일이 넘으면 마지막 7칸을 계속 채운 상태로 보여 준다
    final shown = streak > 7 ? 7 : streak;
    return Row(
      children: [
        for (var d = 1; d <= 7; d++) ...[
          if (d > 1) const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: _Day(
              day: d,
              xp: checkInXp(d),
              filled: d < shown || (d == shown && claimedToday),
              today: d == shown && !claimedToday,
            ),
          ),
        ],
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.xp,
    required this.filled,
    required this.today,
  });

  final int day;
  final int xp;
  final bool filled;
  final bool today;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: filled
            ? AppColors.sun
            : (today ? AppColors.lime : AppColors.paper),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: AppColors.ink, width: AppBlock.border),
      ),
      child: Column(
        children: [
          Text('$day일', style: AppTextStyles.caption),
          Icon(
            filled ? Icons.check_rounded : Icons.local_fire_department_rounded,
            size: 18,
            color: AppColors.ink,
          ),
          FittedBox(child: Text('+$xp', style: AppTextStyles.chip)),
        ],
      ),
    );
  }
}

/// 모의고사 탭 위쪽 입구: "간편 투표" + "오늘의 보상" (출석 보상을 안 받았으면 알림 점).
class VoteRewardEntry extends ConsumerWidget {
  const VoteRewardEntry({super.key, required this.room});

  final Room room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(myProgressProvider).value;
    final waiting = p != null && !checkInClaimed(p, DateTime.now());
    void open(Widget screen) => Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));

    return Row(
      children: [
        Expanded(
          child: ChunkyButton(
            label: '간편 투표',
            icon: Icons.star_rounded,
            color: AppColors.sun,
            shadowColor: AppColors.grape,
            onPressed: () => open(QuickVoteScreen(room: room)),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Badge(
            isLabelVisible: waiting,
            label: const Text('출석'),
            backgroundColor: AppColors.pink,
            textColor: AppColors.ink,
            child: ChunkyButton(
              label: '오늘의 보상',
              icon: Icons.card_giftcard_rounded,
              color: AppColors.lime,
              shadowColor: AppColors.grape,
              onPressed: () => open(RewardsScreen(room: room)),
            ),
          ),
        ),
      ],
    );
  }
}

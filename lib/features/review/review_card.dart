import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';
import '../../core/widgets/stat_chip.dart';
import 'review_notify.dart';
import 'review_repository.dart';
import 'review_rules.dart';
import 'review_screen.dart';

/// 로비 "오늘의 복습" 카드: 오늘 할 복습 수, 복습하기, 다음 복습 날짜, 알림 켜기.
class ReviewCard extends ConsumerStatefulWidget {
  const ReviewCard({super.key});

  @override
  ConsumerState<ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<ReviewCard> {
  NotifyPermission _permission = ReviewNotify.permission;

  /// 하루 한 번, 계정마다 알림 (새로고침해도 다시 안 띄우게 기기에 날짜 기억)
  Future<void> _maybeNotify(String uid, int due, String today) async {
    if (due == 0 || _permission != NotifyPermission.granted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'reviewNotified.$uid';
      if (prefs.getString(key) == today) return;
      await prefs.setString(key, today);
      ReviewNotify.show('필기 카드 배틀', '오늘 복습할 문제가 $due개 있어요');
    } catch (_) {}
  }

  Future<void> _ask() async {
    final p = await ReviewNotify.request();
    if (!mounted) return;
    setState(() => _permission = p);
    final text = switch (p) {
      NotifyPermission.granted => '복습 알림을 켰어요. 앱을 열면 하루 한 번 알려 드려요.',
      NotifyPermission.denied => '알림이 꺼져 있어요. 앱 안의 복습 카드로 알려 드릴게요.',
      _ => '이 브라우저는 알림을 지원하지 않아요. 앱 안에서 알려 드릴게요.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(reviewSyncProvider); // 로비를 열면 풀이 기록 → 일정 맞추기
    final uid = ref.watch(uidProvider);
    final async = ref.watch(myReviewsProvider);
    final items = async.value ?? const <ReviewItem>[];
    final today = reviewDay(DateTime.now());
    final due = dueToday(items, today);
    final next = upcoming(items, today);
    final overdue = due.where((i) => i.isOverdue(today)).length;
    if (uid != null) _maybeNotify(uid, due.length, today);

    return ChunkyCard(
      title: '오늘의 복습',
      trailing: StatChip(
        label: '${due.length}문제',
        color: due.isEmpty ? AppColors.lime : AppColors.pink,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (async.isLoading && items.isEmpty)
            const Text('불러오는 중이에요', style: AppTextStyles.label)
          else if (items.isEmpty)
            const Text(
              '틀린 문제가 생기면 1일·3일·7일 뒤에 다시 풀도록 여기서 알려 드려요.',
              style: AppTextStyles.label,
            )
          else if (due.isEmpty)
            Text(
              next.isEmpty
                  ? '복습을 모두 끝냈어요!'
                  : '오늘 복습은 끝! 다음 복습: ${dayLabel(next.first.nextDay!, today)}',
              style: AppTextStyles.label,
            )
          else ...[
            Text(
              overdue > 0
                  ? '밀린 복습 $overdue개를 포함해 ${due.length}문제를 풀 차례예요.'
                  : '틀렸던 문제 ${due.length}개를 다시 풀 차례예요.',
              style: AppTextStyles.label,
            ),
            const SizedBox(height: AppSpacing.md),
            ChunkyButton(
              label: '복습하기',
              icon: Icons.replay_rounded,
              color: AppColors.sun,
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReviewScreen(items: due),
                ),
              ),
            ),
          ],
          if (next.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            for (final day in {for (final i in next) i.nextDay!}.take(3))
              Text(
                '${dayLabel(day, today)} · '
                '${next.where((i) => i.nextDay == day).length}문제',
                style: AppTextStyles.caption,
              ),
          ],
          if (_permission == NotifyPermission.notAsked) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _ask,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('브라우저 알림 켜기'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

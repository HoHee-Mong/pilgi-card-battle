import 'package:flutter/material.dart';

import '../../core/models/card.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';

/// 카드를 등록(검수 완료·방에 공유)하기 전에 정답을 한 번 더 확인하게 하는 문구.
/// 14주차 피드백 "정답·문제 오류" 대응: 체크해야 등록 버튼이 눌린다.
enum CardConfirmKind {
  /// 검수 완료로 저장 (한 장)
  verify,

  /// 초안 여러 장을 한꺼번에 검수 완료
  verifyAll,

  /// 방 문제은행에 올리기
  share,
}

/// 확인 문구에 들어가는 체크 항목. 순수 데이터라 테스트한다.
List<String> confirmChecklist(CardConfirmKind kind, {CardType? type}) {
  final common = [
    '정답이 자료(필기·강의자료)와 맞아요',
    if (type == null || type == CardType.mcq) '객관식이면 정답인 보기가 하나뿐이에요',
    '해설이 정답을 제대로 설명해요',
  ];
  return switch (kind) {
    CardConfirmKind.share => [...common, '강의자료 문장을 길게 그대로 옮기지 않았어요'],
    _ => common,
  };
}

String confirmTitle(CardConfirmKind kind, {int count = 1}) => switch (kind) {
  CardConfirmKind.verify => '등록 전에 한 번 더 확인해 주세요',
  CardConfirmKind.verifyAll => '초안 $count장을 모두 등록할까요?',
  CardConfirmKind.share => '친구들이 풀 문제로 올라가요',
};

/// [aiMade]가 false면(직접 쓴 카드) AI 안내 대신 일반 문구를 쓴다.
String confirmMessage(CardConfirmKind kind, {bool aiMade = true}) =>
    switch (kind) {
      CardConfirmKind.verify when aiMade =>
        'AI가 만든 문제는 틀릴 수 있어요. 틀린 정답이 등록되면 친구들도 틀리게 외워요.',
      CardConfirmKind.verify =>
        '틀린 정답이 등록되면 친구들도 틀리게 외워요. 자료와 맞는지 한 번 더 확인해 주세요.',
      CardConfirmKind.verifyAll =>
        '한 장씩 보지 않고 한꺼번에 등록하면 틀린 정답이 섞일 수 있어요. '
            '아래를 모두 확인했을 때만 눌러 주세요.',
      CardConfirmKind.share =>
        '문제은행에 올리면 방 친구들이 투표하고 모의고사·배틀에 나와요. '
            '틀린 문제는 친구들이 신고할 수 있어요.',
    };

/// 확인 대화상자. 모든 항목을 체크하고 확인을 누르면 true.
/// [card]를 주면 문제·정답을 같이 보여 준다.
Future<bool> confirmCardRegistration(
  BuildContext context, {
  required CardConfirmKind kind,
  QuizCard? card,
  int count = 1,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _ConfirmDialog(kind: kind, card: card, count: count),
  );
  return ok == true;
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({required this.kind, this.card, required this.count});

  final CardConfirmKind kind;
  final QuizCard? card;
  final int count;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  late final List<String> _items = confirmChecklist(
    widget.kind,
    type: widget.card?.type,
  );
  late final List<bool> _checked = List.filled(_items.length, false);

  bool get _allChecked => _checked.every((c) => c);

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(AppSpacing.page),
      child: SingleChildScrollView(
        child: ChunkyCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                confirmTitle(widget.kind, count: widget.count),
                style: AppTextStyles.titleM,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                confirmMessage(
                  widget.kind,
                  // 자료에서 만든 카드만 sourceId가 있다. 카드를 모르면 AI 안내를 유지
                  aiMade: card == null || card.sourceId.isNotEmpty,
                ),
                style: AppTextStyles.bodyS,
              ),
              if (card != null) ...[
                const SizedBox(height: AppSpacing.md),
                ChunkyCard(
                  color: AppColors.cream,
                  radius: AppRadius.button,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.question,
                        style: AppTextStyles.bodyS.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text('정답: ${card.answer}', style: AppTextStyles.heading),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      CheckboxListTile(
                        value: _checked[i],
                        onChanged: (v) =>
                            setState(() => _checked[i] = v ?? false),
                        title: Text(_items[i], style: AppTextStyles.bodyS),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeColor: AppColors.grape,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: ChunkyButton(
                      label: '다시 볼게요',
                      color: AppColors.paper,
                      onPressed: () => Navigator.pop(context, false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: ChunkyButton(
                      label: widget.kind == CardConfirmKind.share
                          ? '올리기'
                          : '등록',
                      color: AppColors.lime,
                      onPressed: _allChecked
                          ? () => Navigator.pop(context, true)
                          : null,
                    ),
                  ),
                ],
              ),
              if (!_allChecked) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '모두 체크하면 ${widget.kind == CardConfirmKind.share ? '올릴' : '등록할'} 수 있어요',
                  style: AppTextStyles.caption,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

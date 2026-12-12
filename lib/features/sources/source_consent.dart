import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chunky_button.dart';
import '../../core/widgets/chunky_card.dart';

/// 자료 사용(저작권) 동의 안내 버전. 문구를 크게 바꾸면 올려서 다시 동의받는다.
const kSourceConsentVersion = 1;

/// 동의 안내 문구 (자료 올리기 첫 화면)
const kSourceConsentLines = [
  '내가 수업에서 받은 자료나 직접 쓴 필기만 올려 주세요.',
  '올린 파일은 AI가 요약·카드를 만드는 데만 쓰고, 원본은 저장하지 않아요.',
  '강의자료·녹음의 저작권은 교수님과 원작자에게 있어요. 파일 자체를 다른 사람에게 나눠 주지 마세요.',
  '방에 공유하는 건 내가 검수한 문제 카드뿐이에요. 자료 문장을 길게 그대로 옮기지 말고 내 말로 바꿔 주세요.',
];

/// `users/{uid}.sourceConsent` 값이 지금 버전 이상인지
bool hasSourceConsent(Map<String, dynamic>? userDoc) {
  final v = userDoc?['sourceConsent'];
  return v is num && v.toInt() >= kSourceConsentVersion;
}

/// 내가 자료 사용 안내에 동의했는지 (실시간). 로그인 전이면 false.
final sourceConsentProvider = StreamProvider.autoDispose<bool>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(false);
  return FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((d) => hasSourceConsent(d.data()));
});

/// 동의 기록: `users/{uid}`에 `sourceConsent`(버전)·`sourceConsentAt`을 합쳐 쓴다.
Future<void> saveSourceConsent(String uid) =>
    FirebaseFirestore.instance.collection('users').doc(uid).set({
      'sourceConsent': kSourceConsentVersion,
      'sourceConsentAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

/// 자료 올리기 전에 보여 주는 동의 카드. 체크 후 "동의하고 계속"을 누르면 [onAgree].
class SourceConsentCard extends StatefulWidget {
  const SourceConsentCard({super.key, required this.onAgree});

  final Future<void> Function() onAgree;

  @override
  State<SourceConsentCard> createState() => _SourceConsentCardState();
}

class _SourceConsentCardState extends State<SourceConsentCard> {
  bool _checked = false;
  bool _saving = false;

  Future<void> _agree() async {
    setState(() => _saving = true);
    try {
      await widget.onAgree();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChunkyCard(
          color: AppColors.sun,
          radius: AppRadius.button,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.copyright_rounded, color: AppColors.ink),
                  SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text('자료 사용 안내', style: AppTextStyles.heading),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final line in kSourceConsentLines)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• ', style: AppTextStyles.bodyS),
                      Expanded(child: Text(line, style: AppTextStyles.bodyS)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        CheckboxListTile(
          value: _checked,
          onChanged: _saving
              ? null
              : (v) => setState(() => _checked = v ?? false),
          title: const Text('위 내용을 읽었고 동의해요', style: AppTextStyles.body),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          activeColor: AppColors.grape,
        ),
        const SizedBox(height: AppSpacing.sm),
        ChunkyButton(
          label: '동의하고 계속',
          icon: Icons.check,
          color: AppColors.lime,
          loading: _saving,
          onPressed: _checked && !_saving ? _agree : null,
        ),
      ],
    );
  }
}

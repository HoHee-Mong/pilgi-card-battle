import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/features/sources/source_consent.dart';

void main() {
  test('동의 기록이 없으면 false', () {
    expect(hasSourceConsent(null), isFalse);
    expect(hasSourceConsent({'nickname': '학생1234'}), isFalse);
  });
  test('지금 버전 이상이면 true', () {
    expect(hasSourceConsent({'sourceConsent': kSourceConsentVersion}), isTrue);
    expect(
      hasSourceConsent({'sourceConsent': kSourceConsentVersion + 1}),
      isTrue,
    );
  });
  test('옛 버전·잘못된 값이면 false', () {
    expect(
      hasSourceConsent({'sourceConsent': kSourceConsentVersion - 1}),
      isFalse,
    );
    expect(hasSourceConsent({'sourceConsent': 'yes'}), isFalse);
  });
}

import 'review_notify_stub.dart'
    if (dart.library.js_interop) 'review_notify_web.dart'
    as impl;

/// 기기 알림 권한 상태
enum NotifyPermission {
  /// 이 플랫폼·브라우저는 알림을 못 띄운다 → 앱 안 배지만
  unsupported,

  /// 아직 묻지 않음
  notAsked,
  granted,
  denied,
}

/// 오답 복습 알림.
///
/// - 웹: 브라우저 알림(Notification API). 앱(탭)이 열려 있을 때 하루 한 번 띄운다.
///   브라우저·탭이 닫혀 있으면 보낼 수 없다 (푸시 서버가 없어서).
/// - Android 등: 지금은 앱 안 배지·카드로만 알려 준다 (로컬 알림 패키지 미설치).
/// 권한을 거부해도 다른 기능은 그대로 쓸 수 있다.
abstract final class ReviewNotify {
  static NotifyPermission get permission => impl.permission();

  /// 권한 묻기 (사용자가 버튼을 눌렀을 때만 부른다)
  static Future<NotifyPermission> request() => impl.request();

  /// 권한이 있으면 알림 하나 띄우기. 실패해도 조용히 넘어간다.
  static void show(String title, String body) {
    try {
      if (permission == NotifyPermission.granted) impl.show(title, body);
    } catch (_) {}
  }
}

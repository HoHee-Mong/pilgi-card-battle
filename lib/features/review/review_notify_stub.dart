import 'review_notify.dart';

NotifyPermission permission() => NotifyPermission.unsupported;

Future<NotifyPermission> request() async => NotifyPermission.unsupported;

void show(String title, String body) {}

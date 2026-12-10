import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/models/attempt.dart';
import 'review_rules.dart';

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => ReviewRepository(FirebaseFirestore.instance),
);

/// 내 복습 일정 실시간 (로그인 계정이 바뀌면 새로 구독)
final myReviewsProvider = StreamProvider<List<ReviewItem>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(reviewRepositoryProvider).watch(uid);
});

/// 내 풀이 기록 전체 실시간 (혼자 풀기·배틀·모의고사)
final _myAttemptsProvider = StreamProvider<List<Attempt>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(reviewRepositoryProvider).watchAttempts(uid);
});

/// 풀이 기록이 바뀔 때마다 복습 일정 맞추기 (새 오답 → 일정 추가, 또 틀림 → 1일부터 다시).
/// 실패해도 앱은 그대로 쓴다.
final reviewSyncProvider = FutureProvider<int>((ref) async {
  final uid = ref.watch(uidProvider);
  final attempts = ref.watch(_myAttemptsProvider).value;
  if (uid == null || attempts == null) return 0;
  try {
    return await ref.read(reviewRepositoryProvider).sync(uid, attempts);
  } catch (_) {
    return 0;
  }
});

/// `users/{uid}/reviews/{cardId}` — 오답 복습 일정 (본인만 읽고 쓴다).
/// 풀이 기록은 A의 `users/{uid}/attempts`를 읽기만 한다.
class ReviewRepository {
  ReviewRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _reviews(String uid) =>
      _db.collection('users').doc(uid).collection('reviews');

  CollectionReference<Map<String, dynamic>> _attempts(String uid) =>
      _db.collection('users').doc(uid).collection('attempts');

  Stream<List<ReviewItem>> watch(String uid) => _reviews(uid)
      .snapshots()
      .map((s) => [for (final d in s.docs) ReviewItem.fromMap(d.id, d.data())]);

  Stream<List<Attempt>> watchAttempts(String uid) => _attempts(uid)
      .snapshots()
      .map((s) => [for (final d in s.docs) Attempt.fromMap(d.id, d.data())]);

  /// 풀이 기록을 보고 새 오답·다시 틀린 문제의 일정을 저장한다. 저장한 수를 돌려준다.
  Future<int> sync(String uid, List<Attempt> attempts) async {
    final reviews = await _reviews(uid).get();
    final existing = {
      for (final d in reviews.docs) d.id: ReviewItem.fromMap(d.id, d.data()),
    };
    final changed = syncFromAttempts(attempts, existing);
    for (var i = 0; i < changed.length; i += 400) {
      final batch = _db.batch();
      for (final item in changed.skip(i).take(400)) {
        batch.set(_reviews(uid).doc(item.cardId), item.toMap());
      }
      await batch.commit();
    }
    return changed.length;
  }

  /// 복습 한 문제 결과 저장
  Future<void> save(String uid, ReviewItem item) =>
      _reviews(uid).doc(item.cardId).set(item.toMap());

  /// 문제가 지워졌을 때 일정 끝내기 (기록은 남겨 둔다)
  Future<void> close(String uid, String cardId) =>
      _reviews(uid)
          .doc(cardId)
          .set({'done': true, 'nextDay': null}, SetOptions(merge: true));
}

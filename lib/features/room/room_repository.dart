import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/room.dart';

final roomRepositoryProvider = Provider<RoomRepository>(
  (ref) => RoomRepository(FirebaseFirestore.instance),
);

/// 방 관련 실패. [message]는 화면에 그대로 보여 줄 수 있는 문구.
class RoomException implements Exception {
  const RoomException(this.message);
  final String message;

  @override
  String toString() => 'RoomException: $message';
}

/// `rooms/{roomId}` 생성·입장·조회.
class RoomRepository {
  RoomRepository(this._db, {Random? random})
    : _random = random ?? Random.secure();

  final FirebaseFirestore _db;
  final Random _random;

  static const codeLength = 6;

  /// 헷갈리는 글자(0/O, 1/I/L) 뺀 초대 코드 문자
  static const _codeChars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const _maxCodeTries = 5;

  CollectionReference<Map<String, dynamic>> get _rooms =>
      _db.collection('rooms');

  String _randomCode() => List.generate(
    codeLength,
    (_) => _codeChars[_random.nextInt(_codeChars.length)],
  ).join();

  /// 입력한 코드를 비교용으로 정리 (공백 제거, 대문자)
  static String normalizeCode(String input) =>
      input.replaceAll(RegExp(r'\s'), '').toUpperCase();

  Future<String> _uniqueCode() async {
    for (var i = 0; i < _maxCodeTries; i++) {
      final code = _randomCode();
      final hit = await _rooms.where('code', isEqualTo: code).limit(1).get();
      if (hit.docs.isEmpty) return code;
    }
    throw const RoomException('초대 코드를 만들지 못했어요. 다시 시도해 주세요.');
  }

  /// 방을 만들고 만든 방을 돌려준다. 만든 사람이 방장이자 첫 멤버.
  /// 대기실 명단(players)에는 대기실 화면을 열 때 들어간다.
  Future<Room> createRoom({
    required String uid,
    required String nickname,
    required String subjectId,
    required String name,
  }) async {
    final code = await _uniqueCode();
    final doc = _rooms.doc();
    final room = Room(
      id: doc.id,
      code: code,
      hostId: uid,
      subjectId: subjectId,
      name: name.trim(),
      memberIds: [uid],
      memberNames: {uid: nickname},
      createdAt: DateTime.now(),
    );
    final data = room.toMap()..['createdAt'] = FieldValue.serverTimestamp();
    await doc.set(data);
    return room;
  }

  /// 초대 코드로 방을 찾는다. 없으면 null.
  Future<Room?> findByCode(String input) async {
    final code = normalizeCode(input);
    if (code.length != codeLength) return null;
    final snap = await _rooms.where('code', isEqualTo: code).limit(1).get();
    if (snap.docs.isEmpty) return null;
    final doc = snap.docs.first;
    return Room.fromMap(doc.id, doc.data());
  }

  /// 초대 코드로 입장: 멤버로 넣고 이름표를 남긴다. 이미 멤버면 닉네임만 갱신.
  /// 대기실 명단(players)에는 넣지 않는다 — 넣으면 대기실을 안 연 친구가
  /// "준비 중"으로 남아 방장이 배틀을 시작하지 못한다.
  Future<Room> joinByCode({
    required String code,
    required String uid,
    required String nickname,
  }) async {
    final room = await findByCode(code);
    if (room == null) {
      throw const RoomException('코드에 맞는 방이 없어요. 6자리 코드를 다시 확인해 주세요.');
    }
    await _rooms.doc(room.id).update({
      'memberIds': FieldValue.arrayUnion([uid]),
      'memberNames.$uid': nickname,
    });
    return Room(
      id: room.id,
      code: room.code,
      hostId: room.hostId,
      subjectId: room.subjectId,
      name: room.name,
      weeks: room.weeks,
      questionCount: room.questionCount,
      status: room.status,
      players: room.players,
      memberIds: room.isMember(uid) ? room.memberIds : [...room.memberIds, uid],
      memberNames: {...room.memberNames, uid: nickname},
      cardIds: room.cardIds,
      round: room.round,
      roundStartedAt: room.roundStartedAt,
      battleId: room.battleId,
      rematchVotes: room.rematchVotes,
      createdAt: room.createdAt,
    );
  }

  /// 방 이름 최대 글자 수 (방 만들기와 같음)
  static const maxNameLength = 20;

  /// 방 이름으로 쓸 수 있는지. 쓸 수 있으면 null, 아니면 이유.
  static String? nameProblem(String input) {
    final name = input.trim();
    if (name.isEmpty) return '방 이름을 써 주세요';
    if (name.characters.length > maxNameLength) {
      return '$maxNameLength글자까지 쓸 수 있어요';
    }
    return null;
  }

  /// 방 이름 바꾸기 (방장만)
  Future<void> rename({
    required String roomId,
    required String uid,
    required String name,
  }) async {
    final problem = nameProblem(name);
    if (problem != null) throw RoomException(problem);
    final ref = _rooms.doc(roomId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data();
      if (data == null) throw const RoomException('방이 없어졌어요.');
      if (!Room.fromMap(snap.id, data).isHost(uid)) {
        throw const RoomException('방장만 이름을 바꿀 수 있어요.');
      }
      tx.update(ref, {'name': name.trim()});
    });
  }

  /// 방 나가기: 멤버(memberIds)와 대기실 명단(players)에서 뺀다.
  /// 이름표(memberNames)는 남겨서 내가 한 투표·올린 문제의 이름이 그대로 보이게 한다.
  /// 방장이면 다른 멤버에게 방장을 넘기고, 마지막 한 명이면 방을 지운다.
  Future<void> leaveRoom({required String roomId, required String uid}) async {
    final ref = _rooms.doc(roomId);
    final wasLast = await _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data();
      if (data == null) return false;
      final room = Room.fromMap(snap.id, data);
      final next = nextHostAfter(room, uid);
      if (next == null) return true; // 나 혼자 남은 방
      tx.update(ref, {
        'memberIds': FieldValue.arrayRemove([uid]),
        'players.$uid': FieldValue.delete(),
        if (room.isHost(uid)) 'hostId': next,
      });
      return false;
    });
    if (wasLast) await _deleteAll(roomId);
  }

  /// 방 지우기 (방장만): 문제은행·투표·배틀 답·모의고사 기록까지 모두 지운다.
  /// 각자의 카드 자체는 지워지지 않는다.
  Future<void> deleteRoom({required String roomId, required String uid}) async {
    final snap = await _rooms.doc(roomId).get();
    final data = snap.data();
    if (data == null) return;
    if (!Room.fromMap(snap.id, data).isHost(uid)) {
      throw const RoomException('방장만 방을 지울 수 있어요.');
    }
    await _deleteAll(roomId);
  }

  /// 방 아래 기록들 → 방 문서 순서로 지운다.
  Future<void> _deleteAll(String roomId) async {
    final ref = _rooms.doc(roomId);
    for (final sub in roomSubcollections) {
      final docs = (await ref.collection(sub).get()).docs;
      // 배치 한 번에 최대 500개
      for (var i = 0; i < docs.length; i += 450) {
        final batch = _db.batch();
        for (final d in docs.skip(i).take(450)) {
          batch.delete(d.reference);
        }
        await batch.commit();
      }
    }
    await ref.delete();
  }

  /// `rooms/{roomId}` 아래 컬렉션 (DATA.md). 방을 지울 때 같이 지운다.
  static const roomSubcollections = ['bank', 'answers', 'mockExams', 'reports'];

  /// [leaving]이 나간 뒤 방장. 대기실에 있는 사람 먼저, 없으면 먼저 들어온 멤버.
  /// 남는 사람이 없으면 null.
  static String? nextHostAfter(Room room, String leaving) {
    if (!room.isHost(leaving)) {
      final others = room.memberIds.where((m) => m != leaving);
      return others.isEmpty ? null : room.hostId;
    }
    final inWaiting = room.players.keys.where((k) => k != leaving);
    if (inWaiting.isNotEmpty) return inWaiting.first;
    final others = room.memberIds.where((m) => m != leaving);
    return others.isEmpty ? null : others.first;
  }

  /// 이름을 바꿨을 때: 내가 멤버인 모든 방의 이름표(와 대기실 명단 이름)를 바꾼다.
  Future<void> renameEverywhere({
    required String uid,
    required String nickname,
  }) async {
    final snap = await _rooms.where('memberIds', arrayContains: uid).get();
    if (snap.docs.isEmpty) return;
    final batch = _db.batch();
    for (final doc in snap.docs) {
      final room = Room.fromMap(doc.id, doc.data());
      batch.update(doc.reference, {
        'memberNames.$uid': nickname,
        if (room.players.containsKey(uid)) 'players.$uid.nickname': nickname,
      });
    }
    await batch.commit();
  }

  /// 방 하나 실시간 구독. 문서가 없어지면 null.
  Stream<Room?> watchRoom(String roomId) {
    return _rooms.doc(roomId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : Room.fromMap(doc.id, data);
    });
  }

  /// 내가 들어간 방 목록 (최근 만든 방 먼저).
  Stream<List<Room>> watchMyRooms(String uid) {
    return _rooms.where('memberIds', arrayContains: uid).snapshots().map((
      snap,
    ) {
      final rooms = [
        for (final doc in snap.docs) Room.fromMap(doc.id, doc.data()),
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return rooms;
    });
  }
}

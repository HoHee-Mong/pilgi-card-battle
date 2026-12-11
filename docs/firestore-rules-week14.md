# 14주차 기능용 Firestore 보안 규칙 변경안 (아직 배포 안 함)

과제용 Firebase(`pilgi-card-battle`)의 보안 규칙은 레포에 파일이 없고 콘솔에만 있다.
지금 로그인된 firebase CLI 계정으로는 이 프로젝트가 보이지 않아 **배포된 규칙을 읽지 못했다.**
그래서 전체 규칙 파일 대신, 새로 생긴 경로에 필요한 부분만 정리한다.
콘솔(Firestore → 규칙)에서 기존 규칙 안에 아래 블록을 **추가**하고 "게시"하면 된다. (사용자·팀 승인 후)

> 기존 규칙이 "로그인한 사람은 모두 읽기/쓰기 가능"처럼 넓게 열려 있다면 새 기능은 규칙을 바꾸지 않아도
> 동작한다. 아래는 다른 방·다른 사람 데이터를 막기 위한 강화안이다.

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    function signedIn() { return request.auth != null; }
    function me() { return request.auth.uid; }
    function room(roomId) { return get(/databases/$(database)/documents/rooms/$(roomId)).data; }
    function isMember(roomId) { return me() in room(roomId).memberIds; }
    function isHost(roomId) { return room(roomId).hostId == me(); }
    function cardOwner(cardId) {
      return get(/databases/$(database)/documents/cards/$(cardId)).data.ownerId;
    }

    // ---- 오답 복습 일정: 본인만 ----
    match /users/{uid}/reviews/{cardId} {
      allow read, write: if signedIn() && me() == uid;
    }

    // ---- 문제 오류 신고: 같은 방 멤버만 ----
    match /rooms/{roomId}/reports/{reportId} {
      allow read: if signedIn() && isMember(roomId);

      // 신고 만들기: 본인 이름으로, 문서 ID = 카드_본인uid (중복 신고 방지),
      // 처음 상태는 received, 문제은행에 있는 카드만
      allow create: if signedIn() && isMember(roomId)
        && request.resource.data.reporterId == me()
        && reportId == request.resource.data.cardId + '_' + me()
        && request.resource.data.status == 'received'
        && request.resource.data.resolvedBy == null
        && request.resource.data.reason in
             ['wrongAnswer','wrongQuestion','wrongChoices','explanationMismatch','other']
        && request.resource.data.detail.size() <= 200
        && exists(/databases/$(database)/documents/rooms/$(roomId)/bank/$(request.resource.data.cardId));

      // 처리: 방장 또는 카드 주인만, 상태·처리 정보만 바꿀 수 있다
      allow update: if signedIn()
        && (isHost(roomId) || cardOwner(resource.data.cardId) == me())
        && request.resource.data.diff(resource.data).affectedKeys()
             .hasOnly(['status','resolvedAt','resolvedBy']);

      // 방을 지울 때(방장, 또는 마지막으로 나가는 멤버) 신고 기록도 같이 지운다. 따로 지우는 화면은 없다
      allow delete: if signedIn() && isMember(roomId);
    }

    // ---- 문제은행 출제 제외(excluded) ----
    // 기존 bank 규칙(투표: voters·voteCount만 변경)에 아래 조건을 OR로 추가:
    // excluded만 바꾸는 건 방장 또는 카드 주인만
    //   allow update: if signedIn() && isMember(roomId)
    //     && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['excluded'])
    //     && (isHost(roomId) || cardOwner(cardId) == me());
    // 그리고 기존 투표 규칙이 affectedKeys().hasOnly(['voters','voteCount'])라면
    // 일반 멤버가 excluded를 못 바꾸는 것도 함께 보장된다.
  }
}
```

## 확인할 것
- 시험 일정은 새 컬렉션이 아니라 기존 `subjects/{id}.examDate`를 쓴다 → 과목 주인만 고치는 기존 규칙 그대로면 된다.
- 새 복합 색인은 필요 없다. 신고는 방 단위 전체 목록·`cardId ==` 단일 조건만 쓰고, 복습은 내 하위 컬렉션 전체를 읽는다.
- 앱 코드도 같은 검사를 한다(중복 신고, 처리 권한). 규칙은 앱을 거치지 않은 조작을 막는 두 번째 벽이다.

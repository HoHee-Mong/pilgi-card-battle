# 데이터 구조와 공용 모델 (A·B 공통 계약)

Firebase: Auth(Google 로그인 또는 게스트=익명 + 닉네임. 게스트가 Google로 로그인하면 같은 uid에 연결되어 기록 유지), Firestore, AI Logic(`firebase_ai`, Gemini). **Storage는 쓰지 않는다**(Blaze 요금제 필요) — 자료 파일은 기기에서 바로 Gemini로 보내고 원본은 저장하지 않는다.

규칙: 필드는 **추가만** 한다. 삭제·이름 변경은 두 사람이 합의한 뒤 이 문서와 모델을 같이 고친다.

## Firestore

```
users/{uid}
  nickname: string
  createdAt: timestamp
  nicknameSet: bool                      # Google 로그인 뒤 "이름 정하기"를 끝냈는지 (B 추가)
  nicknameChanges: int                   # 이름 바꾼 횟수, 3번까지 (처음 정하기는 안 셈, B 추가)
  sourceConsent: int?                    # 자료 사용(저작권) 안내에 동의한 버전 (A 추가, 14주차). 없으면 자료 올리기 전에 동의 화면
  sourceConsentAt: timestamp?            # 동의한 때 (A 추가)

users/{uid}/attempts/{attemptId}        # 풀이 기록 (A가 쓰고, B도 배틀 결과를 여기에 쓴다)
  cardId, subjectId, concept: string
  correct: bool
  mode: "solo" | "battle" | "mock"
  at: timestamp

users/{uid}/progress/main               # 레벨·XP·연속 출석·오늘의 퀘스트 (B, P2) — 모델 `lib/core/models/progress.dart`
  xp, streak: int
  lastActive, day: string                # yyyy-MM-dd (기기 날짜)
  votes, cards, battles, mocks: int      # 오늘(day) 카운터
  claimed: [string]                      # 오늘 보상 받은 퀘스트 id. 출석 보상을 받으면 "checkin"도 들어감 (A 추가, 14주차, XpEvent.checkIn)
  # A는 카드 만들 때 ProgressRepository.record(uid, XpEvent.cardCreated),
  # 모의고사 제출 때 record(uid, XpEvent.mock)만 부르면 된다
  # 출석 보상: 보상 화면에서 record(uid, XpEvent.checkIn) — 하루 한 번, 10 + 연속 출석 하루마다 5 (최대 40)

users/{uid}/battles/{battleId}          # 내 배틀 기록 (B). 결과 화면에서 한 번만 저장, 방을 지워도 남음
  roomId, roomName: string
  at: timestamp
  myScore, rank, total, correct, bestCombo: int
  outcome: "win" | "lose" | "draw"
  opponents: [{ uid, nickname, score }]
  rounds: [{ cardId, question, answer, correct }]   # 방이 지워져도 볼 수 있게 문제 글을 같이 저장
  xp: int | null                         # 받은 XP (저장 뒤 채워짐)

users/{uid}/cardMeta/{cardId}           # 사용자별 카드 상태 (A) — 모델 `lib/core/models/card_meta.dart`
  favorite: bool
  inWrongNote: bool
  reviewedDone: bool

users/{uid}/reviews/{cardId}            # 오답 복습 일정 1·3·7일 (B, 14주차) — `lib/features/review/review_rules.dart`
  cardId, subjectId: string
  firstWrongAt, lastWrongAt: timestamp
  anchorDay: string                      # yyyy-MM-dd, 일정 기준일 (다시 틀리면 그날로)
  lastReviewedAt: timestamp?
  nextDay: string?                       # 다음 복습일 yyyy-MM-dd
  stage: int                             # 0=1일, 1=3일, 2=7일, 3=끝
  done: bool                             # 7일 복습까지 맞히면 true
  # attempts가 바뀔 때마다 앱이 동기화. 복습에서 푼 결과는 attempts(mode: solo)로 저장

subjects/{subjectId}                     # (A)
  ownerId, name: string
  examDate: timestamp?
  createdAt: timestamp

sources/{sourceId}                       # 업로드 원본 (A), 항상 비공개
  ownerId, subjectId: string
  week: int
  kind: "image" | "pdf" | "audio"
  fileName: string
  storagePath: string                    # 사용 안 함(Storage 미사용). 저장하지 않는다
  status: "processing" | "done" | "failed"   # ("uploaded"는 옛 값, 읽기만 호환)
  summary: string?                       # 핵심 요약
  transcript: [{ t: int(초), text }]?    # 녹음일 때 (P2). 녹음 파일도 저장하지 않고 15MB 안에서 바로 Gemini로 보낸다
  emphasis: [{ t: int(초), quote, concept }]?  # 교수님 강조 발언 (P2). concept는 관련 카드 개념 태그(없으면 빈 문자열)
  createdAt: timestamp

cards/{cardId}                           # (A가 생성, B는 읽기 + visibility/roomIds 갱신)
  ownerId, ownerNickname, subjectId: string
  week: int
  sourceId: string
  sourceLabel: string                    # 예: "3주차 강의자료.pdf p.12" / "3주차 녹음 23:41"
  type: "mcq" | "ox" | "short"
  question: string
  choices: [string]                      # mcq만
  answer: string                         # mcq는 정답 보기 텍스트, ox는 "O"/"X"
  explanation: string
  concept: string                        # 개념 태그
  difficulty: "easy" | "normal" | "hard"  # 난이도 (A 추가, 14주차). AI가 매기고 검수 때 수정. 없으면 normal로 읽는다
  status: "draft" | "verified"
  visibility: "private" | "room"
  roomIds: [string]
  createdAt, updatedAt: timestamp

rooms/{roomId}                           # (B)
  code: string(6)                        # 초대 코드
  hostId, subjectId, name: string
  weeks: [int]                           # 배틀 범위
  questionCount: int                     # 배틀 5 | 10
  status: "waiting" | "playing" | "finished"
  players: { uid: { nickname, score, combo, ready } }
  memberIds: [uid]                       # 들어온 적 있는 사람. "내 방 목록" arrayContains 조회용 (B 추가)
  memberNames: { uid: nickname }         # 들어온 적 있는 사람 이름표. 대기실을 나가도 남음 (투표자 이름·로비 목록용, B 추가)
  cardIds: [string]                      # 배틀 출제 순서 (bank에서 voteCount 높은 순 우선)
  round: int                             # 현재 문제 index
  roundStartedAt: timestamp
  battleId: string                       # 이번 판 ID, 시작할 때마다 새로 (배틀 기록 중복 방지, B 추가)
  rematchVotes: [uid]                    # 끝난 판에서 "다시 대결하기" 누른 사람. 대기실 모두가 누르면 새 판 (B 추가)
  createdAt: timestamp

rooms/{roomId}/bank/{cardId}             # 공동 문제은행 + 투표 (B)
  cardId, addedBy, addedByNickname: string
  week: int
  voteCount: int                         # 트랜잭션으로 증감
  voters: [uid]                          # 한 사람 1표, 다시 누르면 제거
  addedAt: timestamp
  excluded: bool?                        # 출제 제외 (B, 14주차). true면 배틀·모의고사·연습에서 빠짐. 없으면 false

rooms/{roomId}/reports/{cardId}_{uid}    # 문제 오류 신고 (B, 14주차) — `lib/features/bank/card_report.dart`
  cardId, roomId, reporterId, reporterNickname: string
  reason: "wrongAnswer" | "wrongQuestion" | "wrongChoices" | "explanationMismatch" | "other"
  detail: string                         # other면 필수
  status: "received" | "reviewPending" | "fixed" | "rejected" | "excluded"
  createdAt: timestamp
  resolvedAt: timestamp?, resolvedBy: uid?
  # 문서 ID 고정 → 같은 사람 중복 신고 불가. 상태 변경은 방장·카드 주인만
  # reviewPending·excluded → bank.excluded = true, fixed → 다시 출제 (다른 신고가 막고 있지 않으면)

rooms/{roomId}/mockExams/{examId}        # 모의고사 기록 (A)
  uid, nickname: string
  cardIds: [string]                      # voteCount 내림차순으로 뽑은 문항
  weeks: [int]
  timeLimitSec: int
  score: int, total: int
  wrongCardIds: [string]
  startedAt, submittedAt: timestamp

shares/{code}                            # 공유 족보 (족보 내보내기 → 공유 링크). 문서 ID = 6자리 코드
  ownerId, ownerNickname, subjectName: string
  scope: "myVerified" | "myAll" | "room"
  summaries: [{ week, label, summary }]  # 카드가 있는 주차의 자료 요약
  cards: [{ week, type, question, choices, answer, explanation, concept,
            sourceLabel, verified, author, votes? }]   # 보내는 순간의 카드 복사본 (원본 파일 없음)
  cardCount: int                         # 500장까지
  createdAt: timestamp
  # 받는 사람: 내 과목에 cards로 복사(검수 상태 유지) + 주차마다 sources 하나(요약), 또는 PDF로 받기
  # 보안 규칙: 로그인한 사람 누구나 읽기, 만들기는 ownerId == 본인

rooms/{roomId}/answers/{round_uid}       # (B)
  uid, round: int
  choice: string
  correct: bool
  elapsedMs: int
```

## Dart 공용 모델 (`lib/core/models/`)
- `card.dart` — `QuizCard` (A 소유). 위 `cards` 필드와 1:1, `fromMap`/`toMap`
- `subject.dart` — `Subject` (A 소유)
- `source.dart` — `StudySource` (A 소유). 클래스 이름은 cloud_firestore의 `Source`와 겹쳐서 `StudySource`
- `attempt.dart` — `Attempt` (A 소유, B도 사용)
- `room.dart` — `Room`, `RoomPlayer`, `BankEntry` (B 소유)
- `mock_exam.dart` — `MockExam` (A 소유)
- `model_utils.dart` — Timestamp·enum 변환 헬퍼 (A 소유). enum은 `name` 문자열로 저장한다
- 모든 모델: 생성자 첫 인자 `id`는 문서 ID이고 `toMap()`에는 넣지 않는다. 읽을 때는 `QuizCard.fromMap(doc.id, doc.data()!)`

## 공용 위젯 계약
- `ChunkyButton`, `ChunkyCard`, `BossSprite(hp, maxHp)` + `hit()`/`miss()` — B가 만든다. A의 모의고사·검수 화면도 이 위젯으로 만든다
- `VoteButton(roomId, cardId)` — B가 `lib/core/widgets/vote_button.dart`에 만든다. 누르면 투표/취소, 숫자 올라가는 모션 + 진동. A는 혼자 풀기·모의고사 결과 화면에서 이 위젯만 가져다 쓴다
- `BankRepository.topVoted(roomId, weeks, limit)` — B가 만든다. A의 모의고사가 문항을 뽑을 때 사용

1일차 공통 세팅에서 A가 `QuizCard`·`Attempt`를 먼저 만들어 `main`에 올린다. B는 그 전까지 `QuizCard.sample()` 더미 데이터로 작업한다.

## AI 호출 (A 소유, `lib/core/ai/`)
- `CardGenerator.fromImage(bytes)`, `fromPdf(bytes)`, `fromAudio(bytes)` → `List<QuizCard>`(draft) + `summary`
- Gemini에 JSON 스키마(responseSchema)를 넘겨 구조화된 출력만 받는다
- 프롬프트는 `lib/core/ai/prompts.dart` 한 곳에서 관리
- 제한값은 `lib/core/config.dart`(`AppLimits`): 하루 분석 20회, 녹음 약 30분(실제로는 파일 15MB로 막음), 전사 최대 120줄. 파일 크기는 `SourceFile.maxSizeBytes`(15MB)
- 녹음은 `CardGenerator.generate`에 오디오 파일을 넘기면 자동으로 녹음 모드(전사·강조 발언 포함 스키마)로 호출한다

## 점수 규칙 (B)
- 정답: `500 + 남은시간비율 * 500` (최대 1000), 오답 0
- 콤보: 연속 정답 2회부터 문제당 +100

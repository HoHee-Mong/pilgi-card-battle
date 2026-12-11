# 진행 상황 — 장선우 14주차 작업

## 2026-12-11 최종 검수 (지금 여기)
- DATA.md 갱신 ✅ / Android 빌드 ✅ / pub get·analyze·test(232)·build web ✅
- 새 기능 4개 코드 검수 ✅ — 큰 오류 없음, 한계는 `docs/DEMO_CHECKLIST.md` 1절
- 시연 순서·준비·대체 방법·화면 체크리스트 → `docs/DEMO_CHECKLIST.md` ✅
- 양승호 브랜치: 2026-11-17 이후 새 브랜치 없음 → 14주차 A 기능(카드 등록 확인 문구, 모의고사 주차 비율·유형·난이도, 간편 투표, 투표·출석 보상, 자료 동의)은 레포에 아직 없음. 충돌 예상 지점은 아래 "양승호에게 전달"
- PR #71 main에 merge 완료(사용자 승인)
- 자동 2창 화면 테스트 완료(사용자 승인, Playwright, scratchpad e2e) → 결과는 DEMO_CHECKLIST 1절. 테스트 방·과목·카드는 앱에서 지움. 게스트 2명의 개인 기록(users/{uid} 아래)은 지우는 화면이 없어 남음
- 버그 4개 수정 → PR #72 main에 merge 완료(사용자 승인): 끝난 방 결과 점수 0, 방 지울 때 신고 남음, 필터 버튼 폭, 대기실 70/30 문구. 테스트 232개 통과
- 추가 자동 테스트(2026-12-11): 오늘 복습 풀기(브라우저 시계 조작), 알림 허용·거부, AI 카드 PDF 20장·녹음 30장, 공유 링크 → 모두 정상, 새 버그 없음
- **남은 일**(모두 사용자): 보안 규칙 콘솔 반영 후 신고·방장 처리·배틀 1판 확인, 양승호에게 전달 내용 보내기, 발표 전날 오답 만들어 두기·시연 녹화, Google 로그인 직접 확인

### 다음 세션 프롬프트
필기 카드 배틀 과제판(C:\Users\qjqmf\pilgi-card-battle) 장선우 14주차 최종 검수 이어서. PR #71·#72 main에 merge 완료. main 직접 push·merge는 승인 후. 서비스판은 건드리지 마.
docs/PROGRESS.md 맨 위와 docs/DEMO_CHECKLIST.md를 읽고, 사용자의 실제 화면 테스트 결과를 받아 장선우 범위 안에서 오류를 고친 뒤 최종 보고해.
보안 규칙 배포·데이터 삭제·유료·양승호 코드 수정은 먼저 확인받아. 단계마다 PROGRESS.md 갱신 후 커밋·push.

---

# (이전) 2026-12-10 중단 시점

브랜치: `feat/b-week14`, PR #71 (열려 있음, merge 안 함). main 직접 push·merge 금지(사용자 승인 필요).

## 완료 (커밋됨)
1. **정답·문제 오류 신고** — `lib/features/bank/card_report.dart`, `card_report_sheet.dart`, `bank_screen.dart`(카드 누르면 상세 시트, 신고/처리 표시)
   - 저장: `rooms/{roomId}/reports/{cardId}_{uid}` (문서 ID 고정 → 중복 신고 방지)
   - 상태: 신고 접수 / 재검수 대기 / 수정 완료 / 신고 반려 / 출제 제외. 처리는 방장·카드 주인만
   - 재검수 대기·출제 제외 → `bank.excluded = true`, 수정 완료 → 다시 출제. 신고 접수만으로는 안 빠짐
2. **투표 편중 방지 출제** — `lib/features/bank/question_picker.dart` (`pickBalanced`, `PickRatio` 70:30 상수)
   - 배틀: `BankRepository.pickQuestions` 사용(범위 → 출제 제외 → 검수 완료 → 70/30)
   - 모의고사(양승호 코드 수정 안 함): `topVoted`가 출제 제외만 빼도록 바뀜. 70/30 적용은 양승호가 `pickBalanced`로 바꾸면 됨
   - 연습 모드: 출제 제외·미검수 제외
3. **시험 D-day** — `lib/features/room/exam_schedule.dart`, 로비에 "시험 일정" 카드. 기존 `subjects.examDate` 사용(새 컬렉션 없음). D-7 / D-Day / 종료된 시험, 등록·수정·삭제
4. **오답 복습 1·3·7일** — `lib/features/review/` (rules, repository, screen, card, notify)
   - 저장: `users/{uid}/reviews/{cardId}`. 풀이 기록(attempts)이 바뀔 때마다 일정 동기화
   - 맞힘 → 다음 단계, 틀림 → 그날 기준 1일부터 다시. 밀린 복습은 오늘 할 일로
   - 알림: 웹은 브라우저 알림(앱 열려 있을 때 하루 한 번). Android는 앱 안 카드만(로컬 알림 패키지 미설치)
   - `pubspec.yaml`에 `web` 패키지 추가 [deps]
5. 테스트 추가: question_picker, card_report, exam_schedule, review_rules → 전체 227개 통과

## 검사 결과
- flutter analyze: 문제 없음 / flutter test: 227개 통과 / flutter build web: 성공
- Android 빌드: 성공 (2026-12-11, debug APK)
- 실제 실행(2창 테스트): 안 함

## 문서
- `docs/firestore-rules-week14.md` (보안 규칙 변경안, 배포 안 함)
- `docs/DATA.md`에 reports·bank.excluded·reviews 추가 (2026-12-11)

## 남은 일 (다음 순서)
1. ~~DATA.md 갱신~~ 완료 (2026-12-11)
2. ~~Android 빌드 확인~~ 성공 (2026-12-11)
3. 실제 실행 테스트(신고→재검수→출제 제외→복구, D-day, 복습)
4. 회귀 테스트(로그인·방·배틀·모의고사 등), 시연 준비 안내
5. push → PR (merge는 사용자 승인 후)

## 사용자 승인 필요
- 보안 규칙 배포(과제용 Firebase, CLI 계정으로 프로젝트 안 보임 → 콘솔에서 직접)
- Android 로컬 알림 패키지(flutter_local_notifications) 추가 여부
- PR merge

## 양승호에게 전달
- (충돌 주의) 문제 선정: 모의고사 주차 비율·유형·난이도는 먼저 거른 뒤 `pickBalanced`에 넘기기. `topVoted`·`pickTopVoted` 인자는 그대로 둠
- (충돌 주의) 간편 투표 UI: 기존 `BankRepository.toggleVote` 재사용, `bank.excluded`는 건드리지 않기
- (충돌 주의) 투표·출석 보상: XP는 `ProgressRepository.record` 한 곳으로. `progress/main`에 필드 추가 시 DATA.md에 적기
- (충돌 주의) 로비(`lobby_screen.dart`)에 시험 일정·오늘의 복습 카드가 추가됨 → 같은 파일 수정 시 충돌 주의
- `BankEntry.excluded` 필드 추가(공용 모델), `topVoted`가 출제 제외 문제를 뺌
- 모의고사에 70/30 적용하려면 `pickBalanced(entries, count:, weeks:, usable:)` 사용 (주차·유형·난이도 필터 먼저 적용 후)
- 복습에서 푼 결과가 attempts(mode: solo)로 저장되어 오답 노트에 반영됨

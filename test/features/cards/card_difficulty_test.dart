import 'package:flutter_test/flutter_test.dart';
import 'package:pilgi_card_battle/core/ai/card_generator.dart';
import 'package:pilgi_card_battle/core/models/card.dart';

void main() {
  test('예전 카드(난이도 없음)는 보통', () {
    final map = QuizCard.sample().toMap()..remove('difficulty');
    expect(QuizCard.fromMap('x', map).difficulty, CardDifficulty.normal);
  });

  test('난이도는 저장했다가 그대로 읽힌다', () {
    final c = QuizCard.sample().copyWith(difficulty: CardDifficulty.hard);
    expect(c.toMap()['difficulty'], 'hard');
    expect(QuizCard.fromMap('x', c.toMap()).difficulty, CardDifficulty.hard);
  });

  test('AI 응답 난이도 읽기', () {
    expect(CardGenerator.parseDifficulty('easy'), CardDifficulty.easy);
    expect(CardGenerator.parseDifficulty(' HARD '), CardDifficulty.hard);
    expect(CardGenerator.parseDifficulty('쉬움'), CardDifficulty.easy);
    expect(CardGenerator.parseDifficulty(null), CardDifficulty.normal);
    expect(CardGenerator.parseDifficulty('???'), CardDifficulty.normal);
  });
}

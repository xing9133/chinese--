import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/seek_intent.dart';

void main() {
  Map<String, Object?> valid() => {
        'summary': '对未来缺乏方向，感到失落和悲观',
        'emotional_tone': '迷茫、失落、悲观',
        'semantic_query': '人生前路迷茫、失意彷徨、对未来缺乏信心的忧愁心境',
        'keywords': ['前途未卜', '人生失意', '彷徨无依', '愁苦悲凉'],
      };

  test('parses an intent without changing the user-selected mode', () {
    final intent = SeekIntent.parse(valid(), mode: 'resonance');
    expect(intent.mode, 'resonance');
    expect(SeekIntent.modeLabel(intent.mode), '心境共鸣');
    expect(intent.keywords.length, 4);
    expect(intent.semanticQuery, contains('迷茫'));
    expect(intent.toJson()['mode_label'], '心境共鸣');
  });

  test('keeps the three recommendation modes distinct', () {
    expect(SeekIntent.modeLabel('resonance'), '心境共鸣');
    expect(SeekIntent.modeLabel('comfort'), '温柔慰藉');
    expect(SeekIntent.modeLabel('encouragement'), '积极鼓励');
    expect(SeekIntent.modeInstruction('resonance'), contains('不得自动改成积极励志'));
    expect(SeekIntent.modeInstruction('encouragement'), contains('希望'));
  });

  test('rejects missing, oversized, or malformed intent fields', () {
    expect(() => SeekIntent.parse({}, mode: 'resonance'), throwsFormatException);
    expect(() => SeekIntent.parse(valid(), mode: 'unknown'), throwsFormatException);
    final long = valid()..['semantic_query'] = List.filled(161, '山').join();
    expect(() => SeekIntent.parse(long, mode: 'resonance'), throwsFormatException);
    final tooFew = valid()..['keywords'] = ['失落'];
    expect(() => SeekIntent.parse(tooFew, mode: 'resonance'), throwsFormatException);
    final malformed = valid()..['keywords'] = ['前途未卜', '前途未卜', ''];
    expect(() => SeekIntent.parse(malformed, mode: 'resonance'), throwsFormatException);
  });
}

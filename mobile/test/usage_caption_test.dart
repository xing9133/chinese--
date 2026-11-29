import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/ai_usage.dart';
import 'package:poetry_atlas/caption_ai.dart';

void main(){
  test('AI quota buckets separate embedding, vision and text',(){
    expect(AiUsage.category('query_embedding'),'embedding');
    expect(AiUsage.category('vision_seek'),'vision');
    expect(AiUsage.category('semantic_rerank'),'text');
    expect(AiUsage.defaults,{'embedding':500,'text':100,'vision':30});
  });
  test('reported token counts do not turn unknown values into zero',(){
    expect(AiUsage.tokens(null),isEmpty);
    expect(AiUsage.tokens({'prompt_tokens':12,'completion_tokens':-1,'total_tokens':'30'}),{'prompt_tokens':12});
    expect(AiUsage.tokens({'prompt_tokens':0,'completion_tokens':20,'total_tokens':20}),{'prompt_tokens':0,'completion_tokens':20,'total_tokens':20});
  });
  test('caption validation accepts only bounded nonempty strings',(){
    expect(validateCaptions({'captions':[' 清风明月 ','清风明月','岁月从容']}),['清风明月','岁月从容']);
    expect(()=>validateCaptions({'captions':[]}),throwsFormatException);
    expect(()=>validateCaptions({'captions':[123]}),throwsFormatException);
    expect(()=>validateCaptions({'captions':['a','b','c','d']}),throwsFormatException);
  });
}

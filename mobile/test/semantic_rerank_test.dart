import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/semantic_rerank.dart';

void main(){
  final rows=List<Map<String,Object?>>.generate(25,(i)=>{'id':'id$i','title':'题名$i','author':'作者','dynasty':'唐','content':'真实原文$i'});
  test('rerank is a complete permutation of first twenty-four and preserves original rows',(){
    final order=List<int>.generate(24,(i)=>23-i);
    final result=SemanticRerank.validate({'order':order,'content':'fake'},rows);
    expect(result.length,25);
    expect(identical(result.first,rows[23]),isTrue);
    expect(identical(result.last,rows.last),isTrue);
    expect(result[24],rows[24]);
    expect(rows.first['id'],'id0');
  });
  test('invalid duplicate missing noninteger or unknown indices fail closed',(){
    final input=rows.take(3).toList();
    for(final order in [[0,0,1],[0,1],[0,1,3],[0,1,2.0],[-1,0,1]]){
      expect(()=>SemanticRerank.validate({'order':order},input),throwsFormatException);
    }
    expect(()=>SemanticRerank.validate({'items':[]},input),throwsFormatException);
  });
  test('guided notes preserve source text and discard invented or non-visible quotations',(){
    final input=<Map<String,Object?>>[
      {'id':'a','content':'真实原文甲，清风明月。'},
      {'id':'b','content':'真实原文乙，春水悠悠。'},
    ];
    final result=SemanticRerank.validateGuided({'order':[1,0],'recommendations':[
      {'index':1,'quote':'春水悠悠。','reason':'思念友人','content':'编造正文'},
      {'index':0,'quote':'不存在的诗句','reason':'无关'},
    ]},input);
    expect(result.first['id'],'b');
    expect(result.first['content'],input[1]['content']);
    expect(result.first['recommended_quote'],'春水悠悠。');
    expect(result.first['ai_recommendation_reason'],'思念友人');
    expect(result.last.containsKey('recommended_quote'),isFalse);
    expect(input[1].containsKey('recommended_quote'),isFalse);
    expect(()=>SemanticRerank.validateGuided({'order':[1,0],'recommendations':[{'index':8,'quote':'无','reason':'无'}]},input),throwsFormatException);
  });
  test('guided excerpts must occur in the visible prefix',(){
    final input=<Map<String,Object?>>[{'id':'a','content':List.filled(600,'山').join()+'不可见诗句'},{'id':'b','content':'江水悠悠'}];
    final result=SemanticRerank.validateGuided({'order':[0,1],'recommendations':[{'index':0,'quote':'不可见诗句','reason':'测试'}]},input);
    expect(result.first.containsKey('recommended_quote'),isFalse);
  });
  test('payload is bounded and excludes personal metadata',(){
    final longRow={...rows.first,'content':List.filled(501,'山').join(),'journal':'private','reason':'private'};
    final p=SemanticRerank.payload([longRow,...rows.skip(1)]);
    expect(p.length,24);
    expect((p.first['content'] as String).runes.length,500);
    expect(p.first['truncated'],isTrue);
    expect(p.first.containsKey('journal'),isFalse);
    expect(p.first.containsKey('reason'),isFalse);
  });
}

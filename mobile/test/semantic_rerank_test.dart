import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/semantic_rerank.dart';

void main(){
  final rows=List<Map<String,Object?>>.generate(25,(i)=>{'id':'id$i','title':'题名$i','author':'作者','dynasty':'唐','content':'真实原文$i'});
  test('rerank is a complete permutation of first twenty and preserves original rows',(){
    final order=List<int>.generate(20,(i)=>19-i);
    final result=SemanticRerank.validate({'order':order,'content':'fake'},rows);
    expect(result.length,25);
    expect(identical(result.first,rows[19]),isTrue);
    expect(identical(result.last,rows.last),isTrue);
    expect(result[20],rows[20]);
    expect(rows.first['id'],'id0');
  });
  test('invalid duplicate missing noninteger or unknown indices fail closed',(){
    final input=rows.take(3).toList();
    for(final order in [[0,0,1],[0,1],[0,1,3],[0,1,2.0],[-1,0,1]]){
      expect(()=>SemanticRerank.validate({'order':order},input),throwsFormatException);
    }
    expect(()=>SemanticRerank.validate({'items':[]},input),throwsFormatException);
  });
  test('payload is bounded and excludes personal metadata',(){
    final longRow={...rows.first,'content':List.filled(601,'山').join(),'journal':'private','reason':'private'};
    final p=SemanticRerank.payload([longRow,...rows.skip(1)]);
    expect(p.length,20);
    expect((p.first['content'] as String).runes.length,600);
    expect(p.first['truncated'],isTrue);
    expect(p.first.containsKey('journal'),isFalse);
    expect(p.first.containsKey('reason'),isFalse);
  });
}

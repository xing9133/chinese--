import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/cloud_embedding.dart';

void main(){
  test('session cache isolates credentials and model, bounds and expires entries',(){
    final a=CloudEmbedding('test-a',CloudEmbedding.models.first),b=CloudEmbedding('test-b',CloudEmbedding.models.first);
    expect(a.cacheId(' 怀才不遇 '),a.cacheId('怀才不遇'));
    expect(a.cacheId('怀才不遇'),isNot(b.cacheId('怀才不遇')));
    expect(a.cacheId('怀才不遇'),isNot(CloudEmbedding('test-a',CloudEmbedding.models.last).cacheId('怀才不遇')));
    var now=DateTime(2026,1,1);
    final cache=EmbeddingSessionCache(capacity:1,now:()=>now);
    final v=Int8List.fromList([1,2]);
    cache.put('a',v);v[0]=0;
    expect(cache.get('a')![0],1);
    cache.get('a')![0]=9;
    expect(cache.get('a')![0],1);
    cache.put('b',v);expect(cache.get('a'),isNull);
    now=now.add(const Duration(minutes:31));expect(cache.get('b'),isNull);
    cache.put('c',v);cache.clear();expect(cache.get('c'),isNull);
  });
  test('quantization matches signed normalized upstream vector',(){
    final v=List<num>.filled(1024,0);
    v[0]=3;v[1]=-4;
    final q=CloudEmbedding.quantize(v);
    expect(q[0],76);
    expect(q[1],-102);
    expect(q.length,1024);
  });
  test('reject zero wrong dimension and non-finite vectors',(){
    expect(()=>CloudEmbedding.quantize([1]),throwsFormatException);
    expect(()=>CloudEmbedding.quantize(List<num>.filled(1024,0)),throwsFormatException);
    expect(()=>CloudEmbedding.quantize(List<num>.filled(1024,double.nan)),throwsFormatException);
  });
  test('response requires matching model and one correctly indexed vector',(){
    final v=List<num>.filled(1024,1);
    final model=CloudEmbedding.models.first;
    final obj={'model':model,'data':[{'index':0,'embedding':v}]};
    expect(CloudEmbedding.parse(obj,model).length,1024);
    expect(()=>CloudEmbedding.parse(obj,'different'),throwsFormatException);
    expect(()=>CloudEmbedding.parse({'model':model,'data':[{'index':1,'embedding':v}]},model),throwsFormatException);
    expect(()=>CloudEmbedding.parse({'model':model,'data':[]},model),throwsFormatException);
  });
}

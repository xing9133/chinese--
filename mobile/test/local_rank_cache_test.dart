import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/local_vectors.dart';

void main(){
  test('rank cache keys bind resources, vector and limit',(){
    final s={'release':'v0.8.0','count':4,'fingerprint':'f','vectorModified':1,'corpusModified':2};
    final v=Int8List.fromList([1,-2]);
    final k=LocalRankCache.key(s,v,100);
    expect(LocalRankCache.key(s,v,100),k);
    expect(LocalRankCache.key({...s,'vectorModified':3},v,100),isNot(k));
    expect(LocalRankCache.key({...s,'corpusModified':3},v,100),isNot(k));
    expect(LocalRankCache.key(s,v,30),isNot(k));
    expect(LocalRankCache.key(s,v,100,scope:'core'),isNot(k));
    expect(LocalRankCache.key(s,Int8List.fromList([1,2]),100),isNot(k));
  });
  test('cache bounds entries and copies mutable hash bytes',(){
    final c=LocalRankCache(capacity:1);
    final h=Uint8List(16)..[0]=9;
    c.put('a',[{'id':1,'score':2,'hash':h}]);
    h[0]=0;
    expect(c.get('a')!.single['hash'][0],9);
    c.get('a')!.single['hash'][0]=8;
    expect(c.get('a')!.single['hash'][0],9);
    c.put('b',[{'id':2,'score':3,'hash':h}]);
    expect(c.get('a'),isNull);
    c.clear();expect(c.get('b'),isNull);
  });
}

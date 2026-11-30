import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/hybrid_search.dart';
import 'package:poetry_atlas/vector_compatibility.dart';

void main(){
  test('keyword failure remains explicitly labelled, verified vectors retained',(){
    final result=HybridResult(HybridSearch.fuse([{'id':'a','content':'原文'}],[]),1,0,keywordWarning:'E_SQLITE');
    expect(result.keywordWarning,'E_SQLITE');
    expect(result.rows.single['retrieval'],'向量');
  });
  Map<String,Object?> poem(String id)=>{'id':id,'content':'原文'+id};
  test('RRF rewards cross-engine overlap without replacing source text',(){
    final result=HybridSearch.fuse([poem('a'),poem('b')],[poem('c'),poem('b'),poem('b')]);
    expect(result.first['id'],'b');
    expect(result.first['retrieval'],'向量 + 关键词');
    expect(result.first['content'],'原文b');
    expect(result.length,3);
  });
  test('long description favors vector-only results over accidental lexical hits',(){
    final v=List.generate(30,(i)=>poem('v'+i.toString()));
    final k=List.generate(25,(i)=>poem('k'+i.toString()));
    final weight=HybridSearch.keywordWeight('工作多年却始终没有得到领导的认可');
    expect(weight,0.35);
    expect(HybridSearch.keywordWeight('静夜思'),1.0);
    final result=HybridSearch.fuse(v,k,lexicalWeight:weight);
    expect(result.map((r)=>r['id']),v.map((r)=>r['id']));
    expect(HybridSearch.fuse(v,[v[4]],lexicalWeight:weight).first['id'],'v4');
    expect(HybridSearch.fuse([poem('z')],[poem('a')]).first['id'],'z');
  });
  test('intent-derived phrases are included before raw fragments and remain bounded',(){
    final queries=HybridSearch.lexicalQueries(
      '对未来很迷茫，对生活失去信心，对未来充满悲观',
      expanded:['前途未卜','人生失意','彷徨无依','愁苦悲凉'],
    );
    expect(queries.first,'对未来很迷茫，对生活失去信心，对未来充满悲观');
    expect(queries.take(5).toList(),containsAll(['前途未卜','人生失意','彷徨无依','愁苦悲凉']));
    expect(queries.length,lessThanOrEqualTo(8));
  });
  test('pure vector and pure keyword fallback preserve unique results',(){
    expect(HybridSearch.fuse([poem('a'),poem('a'),poem('b')],[]).map((x)=>x['id']),['a','b']);
    expect(HybridSearch.fuse([],[poem('x')]).single['retrieval'],'关键词');
    expect(HybridSearch.lexicalQueries('明月，故乡'),['明月，故乡','明月','故乡']);
  });
  test('cosine compares signed int8 and compatibility requires all three samples',(){
    final a=List<int>.filled(1024,0);a[0]=127;
    final b=List<int>.filled(1024,0);b[0]=-127;
    expect(VectorCompatibility.cosine(a,a),1);
    expect(VectorCompatibility.cosine(a,b),-1);
    expect(const CompatibilityResult([0.99,0.98,0.91]).passed,isTrue);
    expect(const CompatibilityResult([0.99,0.98,0.89]).passed,isFalse);
    expect(const CompatibilityResult([1.0]).passed,isFalse);
  });
}

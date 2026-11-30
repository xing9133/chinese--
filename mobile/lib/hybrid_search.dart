import 'dart:typed_data';
import 'local_vectors.dart';
import 'upstream_corpus.dart';
import 'search_diagnostics.dart';

class HybridResult {
  const HybridResult(this.rows,this.vectorCount,this.keywordCount,{this.vectorRows=const [],this.keywordRows=const [],this.keywordWarning,this.vectorMs=0,this.keywordMs=0,this.fusionMs=0,this.rankCacheHit=false});
  final List<Map<String,Object?>> rows;
  final int vectorCount,keywordCount;
  final List<Map<String,Object?>> vectorRows,keywordRows;
  final String? keywordWarning;
  final int vectorMs,keywordMs,fusionMs;
  final bool rankCacheHit;
}

class HybridSearch {
  static const rrfK=60;
  // Heuristic query routing, not a measured relevance probability.
  static double keywordWeight(String input)=>input.trim().runes.length>=12?0.35:1.0;
  // RRF merges ranks, not incomparable raw lexical and vector scores.
  static List<Map<String,Object?>> fuse(List<Map<String,Object?>> vectors,List<Map<String,Object?>> keywords,{int limit=30,double lexicalWeight=1.0}){
    if(limit<1||limit>50)throw const FormatException('融合结果数量无效');
    if(!lexicalWeight.isFinite||lexicalWeight<=0||lexicalWeight>1)throw const FormatException('关键词权重无效');
    final rows=<String,Map<String,Object?>>{},scores=<String,double>{};
    final origins=<String,Set<String>>{};
    final vectorOrder=<String,int>{};
    for(final entry in [(vectors,'向量',1.0),(keywords,'关键词',lexicalWeight)]){
      final seen=<String>{};
      var rank=0;
      for(final row in entry.$1){
        final id=row['id'];
        if(id is! String||id.isEmpty||!seen.add(id))continue;
        rank++;
        rows.putIfAbsent(id,()=>row);
        if(entry.$2=='向量')vectorOrder[id]=rank;
        scores[id]=(scores[id]??0)+entry.$3/(rrfK+rank);
        origins.putIfAbsent(id,()=> <String>{}).add(entry.$2);
      }
    }
    final ids=rows.keys.toList()..sort((a,b){
      final c=scores[b]!.compareTo(scores[a]!);
      if(c!=0)return c;
      final v=(vectorOrder[a]??1000000).compareTo(vectorOrder[b]??1000000);
      return v!=0?v:a.compareTo(b);
    });
    return [for(final id in ids.take(limit)) {...rows[id]!,'retrieval':origins[id]!.join(' + '),'fusion_score':scores[id]}];
  }
  static List<String> lexicalQueries(String input,{List<String> expanded=const []}){
    final q=input.trim();
    if(q.isEmpty||q.runes.length>200)throw const FormatException('查询长度无效');
    // Keep the user's original wording, useful literal fragments and a few
    // model-suggested phrases. Suggestions are bounded and never replace text.
    final queries=<String>{q};
    // Intent-derived phrases are considered before raw fragments so they are
    // not crowded out by punctuation-heavy user descriptions.
    for(final phrase in expanded){
      final value=phrase.trim();
      if(value.runes.length>=2&&value.runes.length<=16)queries.add(value);
      if(queries.length>=5)break;
    }
    for(final part in q.split(RegExp(r'[\s，。；、！？,.!?;：:]+')).map((s)=>s.trim())){
      if(part.runes.length>=2&&part.runes.length<=16)queries.add(part);
      if(queries.length>=8)break;
    }
    return queries.take(8).toList();
  }
  static Future<HybridResult> search(Int8List vector,String input,{List<String> expandedKeywords=const [],String scope='all',void Function(String)? onPhase})async{
    final watch=Stopwatch()..start();
    var rankCacheHit=false;
    final vectors=await LocalVectors.search(vector,limit:100,scope:scope,onPhase:(p){if(p=='本地向量排名缓存命中')rankCacheHit=true;onPhase?.call(p);});
    onPhase?.call('向量候选排序');
    final ranked=List<Map<String,Object?>>.of(vectors)..sort((a,b){
      double score(Map<String,Object?> r)=>(r['vector_score'] as int)/16129+((r['classic'] as int? ??0)>0?0.05:0);
      final c=score(b).compareTo(score(a));
      return c!=0?c:(a['upstream_id'] as int).compareTo(b['upstream_id'] as int);
    });
    final vectorMs=watch.elapsedMilliseconds;
    watch.reset();
    onPhase?.call('本地关键词检索');
    final keywords=<Map<String,Object?>>[];
    final seen=<String>{};
    String? warning;
    try{
      final db=await UpstreamCorpus.open();
      if(db==null)throw StateError('原始诗库不可用');
      try{
        for(final q in lexicalQueries(input,expanded:expandedKeywords)){
          for(final row in await UpstreamCorpus.browse(db,query:q,limit:20,scope:scope)){
            if(seen.add(row['id'] as String))keywords.add({...row,'verification':'本地原始诗库 · 关键词匹配'});
            if(keywords.length>=160)break;
          }
          if(keywords.length>=160)break;
        }
      }finally{await db.close();}
    }catch(e){
      // A lexical error must not discard the already hash-verified vector results.
      // Do not silently claim a full fusion or retain a partially completed lexical list.
      warning=SearchDiagnostic.from(e,'本地关键词检索').display;
      keywords.clear();
      if(ranked.isEmpty)rethrow;
    }
    final keywordMs=watch.elapsedMilliseconds;
    watch.reset();
    onPhase?.call('融合排序');
    final fused=fuse(ranked,keywords,limit:50,lexicalWeight:keywordWeight(input));
    return HybridResult(fused,ranked.length,keywords.length,vectorRows:ranked,keywordRows:keywords,keywordWarning:warning,vectorMs:vectorMs,keywordMs:keywordMs,fusionMs:watch.elapsedMilliseconds,rankCacheHit:rankCacheHit);
  }
}

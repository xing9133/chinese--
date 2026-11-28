import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'store.dart';
import 'upstream_corpus.dart';
import 'featured_rerank.dart';
import 'ai.dart';
import 'scenes.dart';
import 'package:sqflite/sqflite.dart';

class BuildCancelled implements Exception {}
class AutoBuilder {
  AutoBuilder(this.store);
  final PoetryStore store;
  bool cancelled=false;
  static bool running=false;
  Future<void> init()async{
    await store.db.execute('CREATE TABLE IF NOT EXISTS auto_scenes(topic TEXT NOT NULL, source_id TEXT NOT NULL REFERENCES source(id), quote TEXT NOT NULL, score INTEGER NOT NULL, PRIMARY KEY(topic,source_id))');
    await store.db.execute('CREATE INDEX IF NOT EXISTS auto_scenes_rank ON auto_scenes(topic,score DESC,source_id)');
  }
  Future<void> initDraft()async{
    await store.db.execute('CREATE TABLE IF NOT EXISTS auto_draft(topic TEXT NOT NULL, source_id TEXT NOT NULL REFERENCES source(id), quote TEXT NOT NULL, score INTEGER NOT NULL, PRIMARY KEY(topic,source_id))');
    await store.db.execute('CREATE TABLE IF NOT EXISTS auto_checkpoint(id INTEGER PRIMARY KEY CHECK(id=1), signature TEXT NOT NULL, done INTEGER NOT NULL)');
  }
  Future<Map<String,List<String>>> rules()async{
    final raw=jsonDecode(await rootBundle.loadString('assets/scene_rules.json')) as Map;
    return raw.map((k,v)=>MapEntry(k as String,List<String>.from(v as List)));
  }
  static int score(String quote,List<String> words,{bool classic=false}){
    final n=PoetryStore.normalized(quote).runes.length;
    if(n<4||n>120||quote.contains('□')||quote.contains('�'))return 0;
    final terms=words.where((w)=>w.runes.length>=2&&quote.contains(w)).toSet();
    if(terms.isEmpty)return 0;
    final longest=terms.map((w)=>w.runes.length).reduce((a,b)=>a>b?a:b);
    return (35+(longest*7).clamp(0,25).toInt()+((terms.length-1)*8).clamp(0,15).toInt()+(classic?10:0)+(n>=8&&n<=40?8:0)+(RegExp(r'[。！？]$').hasMatch(quote)?7:0)).clamp(0,100).toInt();
  }
  // Apply the same exclusion policy to legacy rows and imported recommendations.
  static String workIdentity(String author,String title)=>jsonEncode([author.trim(),title.trim()]);
  Future<Map<String,Set<String>>> exclusions()async{
    final result=<String,Set<String>>{};
    for(final group in sceneGroups){
      for(final scene in group.scenes){
        final keys=result.putIfAbsent(scene.name,()=> <String>{});
        for(final id in scene.ids){
          final p=classics[id];if(p==null)continue;
          keys.add('w:'+workIdentity(p.author,p.title));
          keys.add('q:'+PoetryStore.normalized(p.quote));
        }
      }
    }
    final hasPreset=(await store.db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='bundled_preset'")).isNotEmpty;
    if(hasPreset){
      final rows=await store.db.rawQuery('SELECT b.topic,b.quote,s.author,s.title FROM bundled_preset b JOIN source s ON s.id=b.source_id');
      for(final r in rows){
        final keys=result.putIfAbsent(r['topic'] as String,()=> <String>{});
        keys.add('w:'+workIdentity(r['author'] as String,r['title'] as String));
        keys.add('q:'+PoetryStore.normalized(r['quote'] as String));
      }
    }
    return result;
  }
  Future<int> pruneExisting()async{
    if(running)return 0;
    running=true;
    try{
      await init();
      final excluded=await exclusions();
      return await store.db.transaction((txn)async{
        final rows=await txn.rawQuery('SELECT a.topic,a.source_id,a.quote,s.author,s.title FROM auto_scenes a JOIN source s ON s.id=a.source_id ORDER BY a.topic,a.score DESC,a.source_id');
        int removed=0;
        final seen=<String,Set<String>>{};
        for(final row in rows){
          final topic=row['topic'] as String;
          final keys=seen.putIfAbsent(topic,()=> <String>{...?(excluded[topic])});
          final w='w:'+workIdentity(row['author'] as String,row['title'] as String);
          final q='q:'+PoetryStore.normalized(row['quote'] as String);
          if(keys.contains(w)||keys.contains(q)){
            removed+=await txn.delete('auto_scenes',where:'topic=? AND source_id=?',whereArgs:[topic,row['source_id']]);
          }else{keys.add(w);keys.add(q);}
        }
        return removed;
      });
    }finally{running=false;}
  }
  Future<int> build({required int limit,required int threshold,required void Function(int,int,int) progress,bool useFull=false,ProviderConfig? rerank})async{
    if(running)throw StateError('正在构建');
    if(limit<20||limit>100||threshold<50||threshold>100)throw const FormatException('参数无效');
    running=true;cancelled=false;
    Database? upstream;
    try{
      if(useFull){upstream=await UpstreamCorpus.open();if(upstream==null)throw StateError('请先安装完整诗库');}
      await init();
      final all=await rules();
      await initDraft();
      final sourceState=(await store.db.rawQuery('SELECT COUNT(*) AS n,MAX(id) AS last FROM source')).single;
      final exclusionMap=await exclusions();
      final exclusionSignature={for(final e in exclusionMap.entries)e.key:e.value.toList()..sort()};
      final hasPreset=(await store.db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='bundled_preset'")).isNotEmpty;
      final presetRows=hasPreset?await store.db.rawQuery('SELECT b.topic,b.source_id,b.quote,s.author,s.title FROM bundled_preset b JOIN source s ON s.id=b.source_id ORDER BY b.topic,b.source_id'):<Map<String,Object?>>[];
      final signature=jsonEncode([6,limit,threshold,exclusionSignature,presetRows,rerank==null?null:[FeaturedRerank.version,rerank.base,rerank.model],upstream==null?sourceState:[UpstreamCorpus.tag,await File(await UpstreamCorpus.path()).length(),await File(await UpstreamCorpus.path()+'.sha256').readAsString()],all]);
      final checkpoint=await store.db.query('auto_checkpoint',where:'id=1');
      var done=0;
      if(checkpoint.isNotEmpty&&checkpoint.single['signature']==signature){
        done=checkpoint.single['done'] as int;
      }else{
        await store.db.transaction((txn)async{
          await txn.delete('auto_draft');await txn.delete('auto_checkpoint');
          await txn.insert('auto_checkpoint',{'id':1,'signature':signature,'done':0});
        });
      }
      final output=(await store.db.query('auto_draft')).toList();
      progress(done,all.length,output.length);
      for(final entry in all.entries.skip(done)){
        if(cancelled)throw BuildCancelled();
        final terms=entry.value.where((w)=>w.runes.length>=2).toSet().toList();
        final excludedWorks=<String>{};
        final excludedQuotes=<String>{};
        String workIdentity(String author,String title)=>jsonEncode([author.trim(),title.trim()]);
        for(final group in sceneGroups){for(final scene in group.scenes){if(scene.name!=entry.key)continue;for(final id in scene.ids){final p=classics[id];if(p==null)continue;excludedWorks.add(workIdentity(p.author,p.title));excludedQuotes.add(PoetryStore.normalized(p.quote));}}}
        for(final row in presetRows.where((r)=>r['topic']==entry.key)){excludedWorks.add(workIdentity(row['author'] as String,row['title'] as String));excludedQuotes.add(PoetryStore.normalized(row['quote'] as String));}
        final pool=<Map<String,Object?>>[];
        String last='';
        int upstreamLast=0;
        final selected=<Map<String,Object?>>[];
        if(terms.isNotEmpty){
          final clause=List.filled(terms.length,'instr(content,?)>0').join(' OR ');
          while(true){
            if(cancelled)throw BuildCancelled();
            final rows=upstream!=null?await UpstreamCorpus.scan(upstream,terms,upstreamLast):await store.db.rawQuery('SELECT id,author,title,dynasty,content,EXISTS(SELECT 1 FROM anthology_origin a WHERE a.id=source.id) AS classic FROM source WHERE id>? AND ($clause) ORDER BY id LIMIT 300',[last,...terms]);
            if(rows.isEmpty)break;
            last=rows.last['id'] as String;
            if(upstream!=null)upstreamLast=rows.last['upstream_id'] as int;
            for(final row in rows){
              if(excludedWorks.contains(workIdentity(row['author'] as String,row['title'] as String)))continue;
              final body=row['content'] as String;
              String best='';int bestScore=0;
              for(final m in RegExp(r'[^。！？；\n]+[。！？；]?').allMatches(body)){
                final q=m.group(0)!.trim();
                if(excludedQuotes.contains(PoetryStore.normalized(q)))continue;
                final s=score(q,terms,classic:row['classic']==1);
                if(s>bestScore){best=q;bestScore=s;}
              }
              if(bestScore>=threshold)pool.add({'topic':entry.key,'source_id':row['id'],'quote':best,'score':bestScore,'author':row['author'],'title':row['title'],'dynasty':row['dynasty'],'content':body});
            }
            pool.sort((a,b){final s=(b['score'] as int).compareTo(a['score'] as int);return s!=0?s:(a['source_id'] as String).compareTo(b['source_id'] as String);});
            if(pool.length>limit*8)pool.removeRange(limit*8,pool.length);
            await Future<void>.delayed(Duration.zero);
          }
        }
        final candidates=rerank==null?pool:await FeaturedRerank.rank(store,rerank,entry.key,pool.take(FeaturedRerank.batchSize).toList());
        if(cancelled)throw BuildCancelled();
        final authors=<String,int>{},seen=<String>{},works=<String>{},seenIds=<String>{};
        int added=0;
        for(final row in candidates){
          final author=row['author'] as String;
          final quote=PoetryStore.normalized(row['quote'] as String);
          final work=workIdentity(author,row['title'] as String);
          if((authors[author]??0)>=(limit~/5)||seen.contains(quote)||works.contains(work)||!seenIds.add(row['source_id'] as String))continue;
          seen.add(quote);works.add(work);authors[author]=(authors[author]??0)+1;
          selected.add(row);
          output.add({for(final key in ['topic','source_id','quote','score'])key:row[key]});
          if(++added>=limit)break;
        }
        if(cancelled)throw BuildCancelled();
        await store.db.transaction((txn)async{
          final batch=txn.batch();
          for(final row in selected){
            batch.insert('source',{'id':row['source_id'],for(final key in ['author','title','dynasty','content'])key:row[key]},conflictAlgorithm:ConflictAlgorithm.ignore);
          }
          for(final row in output.where((r)=>r['topic']==entry.key))batch.insert('auto_draft',row);
          await batch.commit(noResult:true);
          await txn.update('auto_checkpoint',{'done':done+1},where:'id=1');
        });
        progress(++done,all.length,output.length);
      }
      if(cancelled)throw BuildCancelled();
      if(output.isEmpty)throw StateError('无合格结果，保留旧库');
      await store.db.transaction((txn)async{
        await txn.delete('auto_scenes');
        await txn.execute('INSERT INTO auto_scenes(topic,source_id,quote,score) SELECT topic,source_id,quote,score FROM auto_draft');
        await txn.delete('auto_checkpoint');await txn.delete('auto_draft');
      });
      return output.length;
    }finally{try{await upstream?.close();}finally{running=false;}}
  }
  Future<void> replace(List<Map<String,Object?>> rows)async{
    await store.db.transaction((txn)async{
      await txn.delete('auto_scenes');
      final batch=txn.batch();
      for(final row in rows)batch.insert('auto_scenes',row);
      await batch.commit(noResult:true);
    });
  }
  Future<int> importFile(String path)async{
    if(running)throw StateError('正在构建');
    running=true;
    try{
      await init();
      final file=File(path);
      if(await file.length()>15*1024*1024)throw const FormatException('文件过大');
      final obj=jsonDecode(await file.readAsString());
      if(obj is! Map||obj['format']!='poetryatlas-auto-scenes'||obj['version']!=1||obj['records'] is! List)throw const FormatException('格式无效');
      final raw=obj['records'] as List;
      if(raw.isEmpty||raw.length>15000)throw const FormatException('数量无效');
      final topics=await rules();
      final excluded=await exclusions();
      final importedKeys=<String,Set<String>>{};
      final rows=<Map<String,Object?>>[];
      final seen=<String>{};
      for(final item in raw){
        if(item is! Map)throw const FormatException('记录无效');
        final t=item['topic'],id=item['source_id'],q=item['quote'],s=item['score'];
        if(t is! String||!topics.containsKey(t)||id is! String||q is! String||s is! int||s<50||s>100||PoetryStore.normalized(q).runes.length<4||q.length>500)throw const FormatException('字段无效');
        final source=await store.db.query('source',columns:['content','author','title'],where:'id=?',whereArgs:[id],limit:1);
        if(source.isEmpty||!(source.single['content'] as String).contains(q))throw const FormatException('缺少匹配原文，请先导入原文JSONL');
        final keys=importedKeys.putIfAbsent(t,()=> <String>{...?(excluded[t])});
        final w='w:'+workIdentity(source.single['author'] as String,source.single['title'] as String);
        final quoteKey='q:'+PoetryStore.normalized(q);
        if(keys.contains(w)||keys.contains(quoteKey))continue;
        if(seen.add(jsonEncode([t,id]))){keys.add(w);keys.add(quoteKey);rows.add({'topic':t,'source_id':id,'quote':q,'score':s});}
      }
      if(rows.isEmpty)throw StateError('导入内容均已收录，保留旧推荐');
      await replace(rows);return rows.length;
    }finally{running=false;}
  }
  Future<List<Map<String,Object?>>> browse(String topic,int offset)async{
    await init();
    return store.db.rawQuery('SELECT s.*,a.quote,a.score FROM auto_scenes a JOIN source s ON s.id=a.source_id WHERE a.topic=? ORDER BY a.score DESC,a.source_id LIMIT 50 OFFSET ?',[topic,offset]);
  }
}

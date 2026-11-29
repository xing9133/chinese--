import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'seed_poems.dart';
import 'store.dart';
import 'scenes.dart';
import 'asset_manifest.dart';

/// Separate from curated excerpts and user-generated recommendations.
class BundledPreset {
  static const asset='assets/bundled_preset.json';
  static int count=0;
  static int distinctExcerpts=0;
  static int priorityCount=0;
  static Map<String,int> _priorityCounts=const {};
  static int priorityFor(String topic)=>_priorityCounts[topic]??0;
  static Map<String,int> _topicCounts=const {};
  static int topicCount(String topic)=>_topicCounts[topic]??0;
  static Future<void> refreshStats(PoetryStore store)async{
    final rows=await store.db.rawQuery('SELECT topic,COUNT(*) AS n FROM bundled_preset GROUP BY topic');
    _topicCounts=Map.unmodifiable({for(final row in rows)row['topic'] as String:row['n'] as int});
    count=_topicCounts.values.fold<int>(0,(a,b)=>a+b);
    final priorityRows=await store.db.rawQuery('SELECT topic,COUNT(*) AS n FROM bundled_preset WHERE priority=1 GROUP BY topic');
    _priorityCounts=Map.unmodifiable({for(final row in priorityRows)row['topic'] as String:row['n'] as int});
    priorityCount=_priorityCounts.values.fold<int>(0,(a,b)=>a+b);
    distinctExcerpts=Sqflite.firstIntValue(await store.db.rawQuery('SELECT COUNT(*) FROM (SELECT DISTINCT source_id,quote FROM bundled_preset)'))??0;
  }
  static String excerptId(String sourceId,String quote)=>'preset_'+sha256.convert(utf8.encode(jsonEncode([sourceId,quote]))).toString();
  static Future<void> install(PoetryStore store)async{
    await store.db.execute('CREATE TABLE IF NOT EXISTS bundled_preset(topic TEXT NOT NULL,source_id TEXT NOT NULL REFERENCES source(id),quote TEXT NOT NULL,score INTEGER NOT NULL,PRIMARY KEY(topic,source_id))');
    final columns=await store.db.rawQuery('PRAGMA table_info(bundled_preset)');
    if(!columns.any((r)=>r['name']=='priority'))await store.db.execute('ALTER TABLE bundled_preset ADD COLUMN priority INTEGER NOT NULL DEFAULT 0');
    await store.db.execute('CREATE TABLE IF NOT EXISTS bundled_preset_state(id INTEGER PRIMARY KEY CHECK(id=1), digest TEXT NOT NULL, count INTEGER NOT NULL)');
    final installed=await store.db.query('bundled_preset_state',where:'id=1');
    final manifest=await PoetryAssetManifest.load();
    final expected=manifest?.digest(asset);
    if(expected!=null&&installed.isNotEmpty&&installed.single['digest']==expected){
      final actual=Sqflite.firstIntValue(await store.db.rawQuery('SELECT COUNT(*) FROM bundled_preset'))??0;
      if(actual==installed.single['count']){await refreshStats(store);return;}
    }
    final raw=await rootBundle.loadString(asset);
    final bytes=utf8.encode(raw);
    if(bytes.length>30*1024*1024)throw const FormatException('内置推荐包过大');
    final digest=sha256.convert(bytes).toString();
    if(expected!=null&&expected!=digest)throw const FormatException('内置推荐包与构建清单不匹配');
    if(installed.isNotEmpty&&installed.single['digest']==digest){
      final actual=Sqflite.firstIntValue(await store.db.rawQuery('SELECT COUNT(*) FROM bundled_preset'))??0;
      if(actual==installed.single['count']){await refreshStats(store);return;}
    }
    final obj=jsonDecode(raw);
    if(obj is! Map||obj['format']!='poetryatlas-bundled-preset'||obj['version']!=1||obj['mode']!='automatic_unreviewed'||obj['originals'] is! List||obj['records'] is! List)throw const FormatException('内置推荐包格式错误');
    final originals=obj['originals'] as List,records=obj['records'] as List;
    if(originals.length>7500||records.length>7500)throw const FormatException('内置推荐数量超限');
    final sources=<String,Map<String,Object?>>{};
    for(final r in originals){
      if(r is! Map)throw const FormatException('原文格式错误');
      final a=r['author'],t=r['title'],d=r['dynasty'],c=r['content'];
      if(a is! String||t is! String||d is! String||c is! String||[a,t,d,c].any((v)=>v.trim().isEmpty)||c.length>500000)throw const FormatException('原文无效');
      final p=SeedPoem(d,a,t,c);
      if(r['id']!=p.id||sources.containsKey(p.id))throw const FormatException('原文指纹错误');
      sources[p.id]=p.row;
    }
    final topics={for(final g in sceneGroups)for(final s in g.scenes)s.name};
    final seen=<String>{};
    final perTopic=<String,int>{};
    final validated=<Map<String,Object?>>[];
    final priorityQuotes=<String>{for(final p in classics.values)PoetryStore.normalized(p.quote)};
    for(final r in records){
      if(r is! Map)throw const FormatException('关联无效');
      final t=r['topic'],id=r['source_id'],q=r['quote'],s=r['score'];
      if(t is! String||!topics.contains(t)||id is! String||q is! String||q.length>500||PoetryStore.normalized(q).runes.length<4||s is! int||s<50||s>100||!sources.containsKey(id)||!(sources[id]!['content'] as String).contains(q)||!seen.add(jsonEncode([t,id])))throw const FormatException('关联原文核验失败');
      perTopic[t]=(perTopic[t]??0)+1;
      if(perTopic[t]!>50)throw const FormatException('主题数量超限');
      final flag=r['priority']??0;
      if(flag is! int||(flag!=0&&flag!=1))throw const FormatException('优先精选标记无效');
      // An imported personal pack may overlap a bundled priority quote; keep the full recommendation, not a duplicate priority entry.
      final priority=flag==1&&priorityQuotes.add(PoetryStore.normalized(q))?1:0;
      validated.add({'topic':t,'source_id':id,'quote':q,'score':s,'priority':priority});
    }
    await store.db.transaction((txn)async{
      await txn.execute('CREATE TABLE IF NOT EXISTS bundled_preset(topic TEXT NOT NULL,source_id TEXT NOT NULL REFERENCES source(id),quote TEXT NOT NULL,score INTEGER NOT NULL,PRIMARY KEY(topic,source_id))');
      // A development placeholder must not erase previously installed content.
      if(validated.isEmpty&&((Sqflite.firstIntValue(await txn.rawQuery('SELECT COUNT(*) FROM bundled_preset'))??0)>0))return;
      await txn.delete('bundled_preset');
      final batch=txn.batch();
      for(final r in sources.values)batch.insert('source',r,conflictAlgorithm:ConflictAlgorithm.ignore);
      for(final r in validated)batch.insert('bundled_preset',r);
      await batch.commit(noResult:true);
      await txn.insert('bundled_preset_state',{'id':1,'digest':digest,'count':validated.length},conflictAlgorithm:ConflictAlgorithm.replace);
    });
    await refreshStats(store);
  }
  static Future<List<Map<String,Object?>>> browse(PoetryStore store,String topic)=>store.db.rawQuery('SELECT s.*,p.quote,p.score,p.priority FROM bundled_preset p JOIN source s ON s.id=p.source_id WHERE p.topic=? ORDER BY p.priority DESC,p.score DESC,p.source_id',[topic]);
}

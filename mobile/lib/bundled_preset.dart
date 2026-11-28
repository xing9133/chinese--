import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'seed_poems.dart';
import 'store.dart';
import 'scenes.dart';

/// Separate from curated excerpts and user-generated recommendations.
class BundledPreset {
  static const asset='assets/bundled_preset.json';
  static int count=0;
  static Future<void> install(PoetryStore store)async{
    final raw=await rootBundle.loadString(asset);
    if(utf8.encode(raw).length>30*1024*1024)throw const FormatException('内置推荐包过大');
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
    for(final r in records){
      if(r is! Map)throw const FormatException('关联无效');
      final t=r['topic'],id=r['source_id'],q=r['quote'],s=r['score'];
      if(t is! String||!topics.contains(t)||id is! String||q is! String||q.length>500||PoetryStore.normalized(q).runes.length<4||s is! int||s<50||s>100||!sources.containsKey(id)||!(sources[id]!['content'] as String).contains(q)||!seen.add(jsonEncode([t,id])))throw const FormatException('关联原文核验失败');
      perTopic[t]=(perTopic[t]??0)+1;
      if(perTopic[t]!>50)throw const FormatException('主题数量超限');
      validated.add({'topic':t,'source_id':id,'quote':q,'score':s});
    }
    await store.db.transaction((txn)async{
      await txn.execute('CREATE TABLE IF NOT EXISTS bundled_preset(topic TEXT NOT NULL,source_id TEXT NOT NULL REFERENCES source(id),quote TEXT NOT NULL,score INTEGER NOT NULL,PRIMARY KEY(topic,source_id))');
      await txn.delete('bundled_preset');
      final batch=txn.batch();
      for(final r in sources.values)batch.insert('source',r,conflictAlgorithm:ConflictAlgorithm.ignore);
      for(final r in validated)batch.insert('bundled_preset',r);
      await batch.commit(noResult:true);
    });
    count=validated.length;
  }
  static Future<List<Map<String,Object?>>> browse(PoetryStore store,String topic)=>store.db.rawQuery('SELECT s.*,p.quote,p.score FROM bundled_preset p JOIN source s ON s.id=p.source_id WHERE p.topic=? ORDER BY p.score DESC,p.source_id',[topic]);
}

import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'seed_poems.dart';
import 'store.dart';

const anthologyAssets=[
  'assets/anthology_01.json','assets/anthology_02.json',
  'assets/anthology_03.json','assets/anthology_04.json',
];
const anthologyTags=['唐诗三百首','水墨唐诗'];

class AnthologyWork {
  const AnthologyWork(this.poem,this.upstreamId,this.file,this.blob,this.tags);
  final SeedPoem poem;
  final String upstreamId,file,blob;
  final List<String> tags;
}

List<AnthologyWork> parseAnthology(String raw){
  final pack=jsonDecode(raw);
  if(pack is! Map||pack['format']!='poetryatlas-anthology'||pack['version']!=1||pack['records'] is! List)throw const FormatException('选本格式无效');
  String field(Map item,String key,{bool empty=false}){
    final v=item[key];
    if(v is! String||(!empty&&v.trim().isEmpty)||v.length>500000)throw const FormatException('选本字段无效');
    return v;
  }
  return (pack['records'] as List).map((raw){
    if(raw is! Map)throw const FormatException('选本记录无效');
    final dynasty=field(raw,'dynasty'),author=field(raw,'author'),title=field(raw,'title'),body=field(raw,'content');
    final id=field(raw,'source_id',empty:true),file=field(raw,'source_file'),blob=field(raw,'source_blob');
    final tags=raw['tags'];
    if(!RegExp(r'^[a-f0-9]{40}$').hasMatch(blob)||tags is! List||tags.isEmpty||tags.any((t)=>!anthologyTags.contains(t)))throw const FormatException('选本来源无效');
    return AnthologyWork(SeedPoem(dynasty,author,title,body),id,file,blob,List<String>.from(tags));
  }).toList();
}

Future<int> installAnthology(PoetryStore store)async{
  final works=<AnthologyWork>[];
  for(final asset in anthologyAssets){
    works.addAll(parseAnthology(await rootBundle.loadString(asset)));
  }
  await store.db.transaction((txn)async{
    await txn.execute('CREATE TABLE IF NOT EXISTS anthology_origin(id TEXT NOT NULL REFERENCES source(id), tag TEXT NOT NULL, source_file TEXT NOT NULL, source_blob TEXT NOT NULL, upstream_id TEXT NOT NULL, PRIMARY KEY(id,tag,source_file,source_blob))');
    final batch=txn.batch();
    for(final work in works){
      batch.insert('source',work.poem.row,conflictAlgorithm:ConflictAlgorithm.ignore);
      for(final tag in work.tags){
        batch.insert('anthology_origin',{'id':work.poem.id,'tag':tag,'source_file':work.file,'source_blob':work.blob,'upstream_id':work.upstreamId},conflictAlgorithm:ConflictAlgorithm.ignore);
      }
    }
    await batch.commit(noResult:true);
  });
  return works.map((w)=>w.poem.id).toSet().length;
}

Future<List<Map<String,Object?>>> anthologyBrowse(PoetryStore store,{String? tag,String query='',int offset=0})async{
  if(tag!=null&&!anthologyTags.contains(tag))throw const FormatException('未知选本');
  final q=query.trim();
  if(q.length>300||offset<0)throw const FormatException('无效搜索条件');
  return store.db.rawQuery("""
    SELECT s.* FROM source s
    WHERE EXISTS(SELECT 1 FROM anthology_origin o WHERE o.id=s.id AND (? IS NULL OR o.tag=?))
    AND (?='' OR instr(s.author,?)>0 OR instr(s.title,?)>0 OR instr(s.content,?)>0)
    ORDER BY s.author,s.title,s.id LIMIT 50 OFFSET ?
  """,[tag,tag,q,q,q,q,offset]);
}

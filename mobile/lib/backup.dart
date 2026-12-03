import 'dart:convert';
import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'store.dart';
import 'notes.dart';
import 'writing_study.dart';
import 'writing_drafts.dart';
import 'writing_review.dart';

const maxBackupBytes=50*1024*1024;
const optionalProvenance={'source_work','source_edition','source_location','source_url','license','verification'};
const backupColumns=<String,List<String>>{
  'source':['id','title','author','dynasty','content'],
  'favorites':['id','note','saved_at'],
  'excerpt_favorites':['id','title','author','dynasty','quote','saved_at','source_work','source_edition','source_location','source_url','license','verification'],
  'journal':['day','title','body','poem_title','author','dynasty','quote','scope','updated_at'],
  'ai_notes':['cache_key','payload','model','usage','created_at'],
  'writing_study':writingColumns,
  'writing_revisions':revisionColumns,
};

Future<List<int>> exportPersonal(PoetryStore store) async {
  final data=await store.db.transaction((txn)async{
    final result=<String,Object?>{'format':'poetryatlas-personal','version':1};
    // Include full originals referenced by favorites or full-poem cached notes only.
    result['source']=await txn.rawQuery("""
      SELECT s.* FROM source s WHERE s.id IN (SELECT id FROM favorites)
      OR ('poem:v1:'||s.id) IN (SELECT cache_key FROM ai_notes)
    """);
    for(final table in backupColumns.keys.where((t)=>t!='source')){
      result[table]=await txn.query(table,columns:backupColumns[table],orderBy:table=='ai_notes'?'seq ASC':null);
    }
    return result;
  });
  final bytes=utf8.encode(jsonEncode(data));
  if(bytes.length>maxBackupBytes)throw const FormatException('备份超过50 MiB');
  return bytes;
}

Map<String,List<Map<String,Object?>>> parsePersonal(List<int> bytes){
  if(bytes.isEmpty||bytes.length>maxBackupBytes)throw const FormatException('备份大小无效');
  final raw=jsonDecode(utf8.decode(bytes));
  if(raw is! Map||raw['format']!='poetryatlas-personal'||raw['version']!=1)throw const FormatException('备份版本无效');
  final result=<String,List<Map<String,Object?>>>{};
  for(final entry in backupColumns.entries){
    final items=['writing_study','writing_revisions'].contains(entry.key)&&!raw.containsKey(entry.key)?<dynamic>[]:raw[entry.key];
    if(items is! List||items.length>100000)throw const FormatException('备份记录无效');
    result[entry.key]=items.map<Map<String,Object?>>((item){
      if(item is! Map)throw const FormatException('备份记录无效');
      final row=<String,Object?>{};
      for(final column in entry.value){
        final value=item[column];
        if(entry.key=='writing_revisions'&&column=='plan'&&!item.containsKey(column)){row[column]='';continue;}
        if(entry.key=='excerpt_favorites'&&optionalProvenance.contains(column)&&value==null){row[column]=null;continue;}
        if(value is! String||value.length>500000)throw const FormatException('备份字段无效');
        row[column]=value;
      }
      if(entry.key=='writing_study')return validateWritingRow(row);
      if(entry.key=='writing_revisions'){
        final valid=validateRevision(row);
        if((valid['review'] as String).isNotEmpty){
          valid['review']=jsonEncode(validateEssayReview(jsonDecode(valid['review'] as String),valid['body'] as String,hasPrompt:(valid['prompt'] as String).trim().isNotEmpty));
        }
        return valid;
      }
      final id=row['id'];
      if((entry.key=='source'||entry.key=='favorites')&&(id is! String||!RegExp(r'^[a-f0-9]{64}$').hasMatch(id)))throw const FormatException('诗词ID无效');
      if(entry.key=='source'&&(row['content'] as String).trim().isEmpty)throw const FormatException('原文为空');
      if(entry.key=='journal'){
        final day=row['day'] as String;
        final parsed=DateTime.tryParse(day);
        if(parsed==null||parsed.toIso8601String().substring(0,10)!=day||(row['title'] as String).length>120||(row['body'] as String).length>10000||!['','full','excerpt'].contains(row['scope']))throw const FormatException('日记无效');
      }
      if(entry.key=='ai_notes'){
        final cacheKey=row['cache_key'] as String;
        if(!(RegExp(r'^poem:v1:[a-f0-9]{64}$').hasMatch(cacheKey)||cacheKey.startsWith('excerpt:v1:')||cacheKey.startsWith('excerpt:v2:')))throw const FormatException('赏析键无效');
        row['payload']=jsonEncode(validateNotes(jsonDecode(row['payload'] as String)));
        final usage=jsonDecode(row['usage'] as String);
        if(usage is! Map)throw const FormatException('用量无效');
        row['usage']=jsonEncode({for(final k in ['prompt_tokens','completion_tokens','total_tokens'])if(usage[k] is int&&usage[k]>=0)k:usage[k]});
      }
      return row;
    }).toList();
  }
  return result;
}

Future<Map<String,int>> restorePersonal(PoetryStore store,String path)async{
  final file=File(path);
  if(await file.length()>maxBackupBytes)throw const FormatException('备份超过50 MiB');
  final data=parsePersonal(await file.readAsBytes());
  return store.db.transaction((txn)async{
    final counts=<String,int>{};
    final existingNotes=(await txn.query('ai_notes',columns:['cache_key'],distinct:true)).map((r)=>r['cache_key']).toSet();
    for(final table in backupColumns.keys){
      int added=0;
      for(final row in data[table]!){
        if(table=='ai_notes'&&existingNotes.contains(row['cache_key']))continue;
        if(table=='source'){
          final old=await txn.query(table,where:'id=?',whereArgs:[row['id']],limit:1);
          if(old.isNotEmpty){
            if(backupColumns[table]!.any((k)=>(old.first[k] as String).trim().replaceAll(RegExp(r'\s+'),' ')!=(row[k] as String).trim().replaceAll(RegExp(r'\s+'),' ')))throw const FormatException('原诗ID冲突，恢复已取消');
            continue;
          }
        }
        // IDs for saved works; content-based deduplication for append-only records.
        final columns=table=='journal'?backupColumns[table]!.where((c)=>c!='updated_at').toList():table=='ai_notes'?['cache_key','payload','model','created_at']:['id'];
        final exists=await txn.query(table,columns:[columns.first],where:columns.map((c)=>'$c=?').join(' AND '),whereArgs:columns.map((c)=>row[c]).toList(),limit:1);
        if(exists.isNotEmpty)continue;
        if(table=='ai_notes'&&(row['cache_key'] as String).startsWith('poem:v1:')){
          final id=(row['cache_key'] as String).substring(8);
          if((await txn.query('source',columns:['id'],where:'id=?',whereArgs:[id],limit:1)).isEmpty)throw const FormatException('赏析缺少原诗');
        }
        await txn.insert(table,row,conflictAlgorithm:ConflictAlgorithm.abort);
        added++;
      }
      counts[table]=added;
    }
    return counts;
  });
}

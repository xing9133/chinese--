import 'dart:convert';
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:crypto/crypto.dart';

const revisionColumns=['id','draft_id','title','prompt','body','created_at','review','review_model','plan'];
const maxWritingPlanLength=100000;
String newDraftId()=>List.generate(16,(_)=>Random.secure().nextInt(256).toRadixString(16).padLeft(2,'0')).join();
String revisionId(String draft,String title,String prompt,String body,String time,{String plan=''})=>
  sha256.convert(utf8.encode(jsonEncode([draft,title,prompt,body,time,if(plan.isNotEmpty)plan]))).toString();

Map<String,Object?> validateRevision(Map<String,Object?> row){
  String field(String key,int max,{bool empty=false}){
    final v=row[key];
    if(v is! String||v.length>max||(!empty&&v.trim().isEmpty))throw const FormatException('作文记录字段无效');
    return v;
  }
  final id=field('id',64),draft=field('draft_id',32),title=field('title',120),prompt=field('prompt',2000,empty:true),body=field('body',12000),
    time=field('created_at',80),review=field('review',50000,empty:true),model=field('review_model',200,empty:true);
  final plan=row.containsKey('plan')?field('plan',maxWritingPlanLength,empty:true):'';
  if(!RegExp(r'^[a-f0-9]{32}||DateTime.tryParse(time)==null||
    id!=revisionId(draft,title,prompt,body,time,plan:plan)||review.isEmpty!=model.isEmpty)throw const FormatException('作文记录标识无效');
  if(review.isNotEmpty){
    // Imported feedback is untrusted text, never executed. Full schema is validated on display.
    final parsed=jsonDecode(review);
    if(parsed is! Map)throw const FormatException('批改记录无效');
  }
  return {for(final k in revisionColumns)k:k=='plan'?plan:row[k]};
}
class DraftStore{
  const DraftStore(this.db);
  final Database db;
  static Future<void> create(Database db)async{
    await db.execute('CREATE TABLE IF NOT EXISTS writing_revisions(id TEXT PRIMARY KEY,draft_id TEXT NOT NULL,title TEXT NOT NULL,prompt TEXT NOT NULL,body TEXT NOT NULL,created_at TEXT NOT NULL,review TEXT NOT NULL,review_model TEXT NOT NULL,plan TEXT NOT NULL DEFAULT \'\')');
    // Existing installations already have this table; add the column without replacing any rows.
    final columns=(await db.rawQuery('PRAGMA table_info(writing_revisions)')).map((r)=>r['name']).toSet();
    if(!columns.contains('plan'))await db.execute("ALTER TABLE writing_revisions ADD COLUMN plan TEXT NOT NULL DEFAULT ''");
    await db.execute('CREATE INDEX IF NOT EXISTS writing_revision_group ON writing_revisions(draft_id,created_at DESC,id)');
  }
  Future<List<Map<String,Object?>>> rows({String? draft})=>db.query('writing_revisions',where:draft==null?null:'draft_id=?',whereArgs:draft==null?null:[draft],orderBy:'created_at DESC,id DESC');
  Future<Map<String,Object?>> save(String draft,String title,String prompt,String body,{String plan=''})async{
    title=title.trim();
    return db.transaction((txn)async{
      final old=await txn.query('writing_revisions',where:'draft_id=?',whereArgs:[draft],orderBy:'created_at DESC,id DESC',limit:1);
      if(old.isNotEmpty&&old.first['title']==title&&old.first['prompt']==prompt&&old.first['body']==body&&old.first['plan']==plan)return old.first;
      final time=DateTime.now().toUtc().toIso8601String();
      final row=validateRevision({'id':revisionId(draft,title,prompt,body,time,plan:plan),'draft_id':draft,'title':title,'prompt':prompt,'body':body,'created_at':time,'review':'','review_model':'','plan':plan});
      await txn.insert('writing_revisions',row,conflictAlgorithm:ConflictAlgorithm.ignore);
      return row;
    });
  }
  Future<void> saveReview(Map<String,Object?> revision,String review,String model)async{
    final row=validateRevision({...revision,'review':review,'review_model':model});
    if(await db.update('writing_revisions',{'review':row['review'],'review_model':row['review_model']},where:'id=?',whereArgs:[row['id']])!=1)throw StateError('作文版本已不存在');
  }
  Future<void> deleteDraft(String draft)async{await db.delete('writing_revisions',where:'draft_id=?',whereArgs:[draft]);}
}).hasMatch(draft)||DateTime.tryParse(time)==null||
    id!=revisionId(draft,title,prompt,body,time,plan:plan)||review.isEmpty!=model.isEmpty)throw const FormatException('作文记录标识无效');
  if(review.isNotEmpty){
    // Imported feedback is untrusted text, never executed. Full schema is validated on display.
    final parsed=jsonDecode(review);
    if(parsed is! Map)throw const FormatException('批改记录无效');
  }
  return {for(final k in revisionColumns)k:k=='plan'?plan:row[k]};
}
class DraftStore{
  const DraftStore(this.db);
  final Database db;
  static Future<void> create(Database db)async{
    await db.execute('CREATE TABLE IF NOT EXISTS writing_revisions(id TEXT PRIMARY KEY,draft_id TEXT NOT NULL,title TEXT NOT NULL,prompt TEXT NOT NULL,body TEXT NOT NULL,created_at TEXT NOT NULL,review TEXT NOT NULL,review_model TEXT NOT NULL,plan TEXT NOT NULL DEFAULT \'\')');
    // Existing installations already have this table; add the column without replacing any rows.
    final columns=(await db.rawQuery('PRAGMA table_info(writing_revisions)')).map((r)=>r['name']).toSet();
    if(!columns.contains('plan'))await db.execute("ALTER TABLE writing_revisions ADD COLUMN plan TEXT NOT NULL DEFAULT ''");
    await db.execute('CREATE INDEX IF NOT EXISTS writing_revision_group ON writing_revisions(draft_id,created_at DESC,id)');
  }
  Future<List<Map<String,Object?>>> rows({String? draft})=>db.query('writing_revisions',where:draft==null?null:'draft_id=?',whereArgs:draft==null?null:[draft],orderBy:'created_at DESC,id DESC');
  Future<Map<String,Object?>> save(String draft,String title,String prompt,String body,{String plan=''})async{
    title=title.trim();
    return db.transaction((txn)async{
      final old=await txn.query('writing_revisions',where:'draft_id=?',whereArgs:[draft],orderBy:'created_at DESC,id DESC',limit:1);
      if(old.isNotEmpty&&old.first['title']==title&&old.first['prompt']==prompt&&old.first['body']==body&&old.first['plan']==plan)return old.first;
      final time=DateTime.now().toUtc().toIso8601String();
      final row=validateRevision({'id':revisionId(draft,title,prompt,body,time,plan:plan),'draft_id':draft,'title':title,'prompt':prompt,'body':body,'created_at':time,'review':'','review_model':'','plan':plan});
      await txn.insert('writing_revisions',row,conflictAlgorithm:ConflictAlgorithm.ignore);
      return row;
    });
  }
  Future<void> saveReview(Map<String,Object?> revision,String review,String model)async{
    final row=validateRevision({...revision,'review':review,'review_model':model});
    if(await db.update('writing_revisions',{'review':row['review'],'review_model':row['review_model']},where:'id=?',whereArgs:[row['id']])!=1)throw StateError('作文版本已不存在');
  }
  Future<void> deleteDraft(String draft)async{await db.delete('writing_revisions',where:'draft_id=?',whereArgs:[draft]);}
}

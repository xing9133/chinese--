import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

const writingColumns=['id','kind','target','title','content','note','updated_at'];
const writingKinds=['essay','material','excerpt','progress','note','language','practice'];
String writingId(String kind,String target,[String content='']) =>
  sha256.convert(utf8.encode(jsonEncode([kind,target,kind=='excerpt'?content:'']))).toString();

Map<String,Object?> validateWritingRow(Map<String,Object?> row){
  String field(String key,int max,{bool empty=false}){
    final v=row[key];
    if(v is! String||v.length>max||(!empty&&v.trim().isEmpty))throw const FormatException('写作记录字段无效');
    return v;
  }
  final kind=field('kind',20),target=field('target',100),title=field('title',200),
    content=field('content',12000,empty:true),note=field('note',10000,empty:true),
    updated=field('updated_at',80),id=field('id',64);
  if(!writingKinds.contains(kind)||!RegExp(r'^[a-z0-9-]+$').hasMatch(target)||
    id!=writingId(kind,target,content)||DateTime.tryParse(updated)==null)throw const FormatException('写作记录标识无效');
  if(kind=='progress'){
    final index=int.tryParse(content);
    if(index==null||index<0||index>1000||note.isNotEmpty)throw const FormatException('阅读位置无效');
  }else if(kind=='excerpt'){
    if(content.trim().isEmpty)throw const FormatException('摘抄为空');
  }else if(kind=='practice'){
    if(!target.startsWith('lang-')||content.trim().isEmpty||content.length>3000||note.isNotEmpty)throw const FormatException('语言练习无效');
  }else if(kind=='note'){
    if(note.trim().isEmpty||content.isNotEmpty)throw const FormatException('笔记无效');
  }else if(content.isNotEmpty||note.isNotEmpty){
    throw const FormatException('收藏字段无效');
  }
  return {'id':id,'kind':kind,'target':target,'title':title,'content':content,'note':note,'updated_at':updated};
}

class WritingStudyStore {
  const WritingStudyStore(this.db);
  final Database db;
  static Future<void> create(Database db)async{
    await db.execute('CREATE TABLE IF NOT EXISTS writing_study(id TEXT PRIMARY KEY, kind TEXT NOT NULL, target TEXT NOT NULL, title TEXT NOT NULL, content TEXT NOT NULL, note TEXT NOT NULL, updated_at TEXT NOT NULL)');
    await db.execute('CREATE INDEX IF NOT EXISTS writing_study_kind ON writing_study(kind,updated_at)');
  }
  Future<List<Map<String,Object?>>> rows({String? kind})=>db.query('writing_study',where:kind==null?null:'kind=?',whereArgs:kind==null?null:[kind],orderBy:'updated_at DESC,id');
  Future<Map<String,Object?>?> get(String kind,String target,[String content=''])async{
    final rows=await db.query('writing_study',where:'id=?',whereArgs:[writingId(kind,target,content)],limit:1);
    return rows.isEmpty?null:rows.single;
  }
  Future<void> save(String kind,String target,String title,{String content='',String note=''})async{
    final row=validateWritingRow({'id':writingId(kind,target,content),'kind':kind,'target':target,'title':title,
      'content':content,'note':note,'updated_at':DateTime.now().toUtc().toIso8601String()});
    await db.insert('writing_study',row,conflictAlgorithm:ConflictAlgorithm.replace);
  }
  Future<void> delete(String id)async{await db.delete('writing_study',where:'id=?',whereArgs:[id]);}
}

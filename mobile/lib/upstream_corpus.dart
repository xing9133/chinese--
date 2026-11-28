import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'seed_poems.dart';
import 'poem_editions.dart';

/// Read-only upstream corpus; personal data stays in the existing local DB.
class UpstreamCorpus {
  static const releaseBase='https://github.com/palemoky/chinese-poetry-api/releases/download/v0.8.0';
  static const archive='poetry.db.gz';
  static const tag='v0.8.0';
  static Future<String> directory()async{
    final dir=Directory(p.join(await getDatabasesPath(),'upstream'));
    await dir.create(recursive:true);return dir.path;
  }
  static Future<String> path()async=>p.join(await directory(),'poetry-v080.db');
  static Future<Database?> open()async{
    final file=await path();
    if(!await File(file).exists())return null;
    return openDatabase(file,readOnly:true,singleInstance:false);
  }
  static String checksum(String text){
    final matches=RegExp(r'^([a-fA-F0-9]{64})[ \t]+\*?poetry\.db\.gz[ \t]*\r?$',multiLine:true).allMatches(text).toList();
    if(matches.length!=1)throw const FormatException('上游校验文件无效');
    return matches.single.group(1)!.toLowerCase();
  }
  static Future<int> validate(Database db)async{
    for(final suffix in ['hans','hant']){
      final rows=await db.rawQuery('SELECT p.id,p.title,p.content,p.anthology,a.name AS author,d.name AS dynasty FROM poems_zh_$suffix p LEFT JOIN authors_zh_$suffix a ON a.id=p.author_id LEFT JOIN dynasties_zh_$suffix d ON d.id=p.dynasty_id LIMIT 1');
      if(rows.isEmpty)throw const FormatException('上游诗库为空');
      adapt(rows.single);
    }
    final check=await db.rawQuery('PRAGMA quick_check(1)');
    if(check.length!=1||check.single.values.first!='ok')throw const FormatException('SQLite完整性检查失败');
    return Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM poems_zh_hans'))??0;
  }
  static Map<String,Object?> adapt(Map<String,Object?> row){
    final raw=row['content'];
    final parts=jsonDecode(raw as String);
    if(parts is! List||parts.isEmpty||parts.any((v)=>v is! String))throw const FormatException('上游正文格式无效');
    final body=parts.cast<String>().join('\n');
    final title=row['title'] as String;
    final author=(row['author'] as String?)??'佚名';
    final dynasty=(row['dynasty'] as String?)??'未知';
    if(body.trim().isEmpty||title.trim().isEmpty)throw const FormatException('空诗词');
    return {...SeedPoem(dynasty,author,title,body).row,'classic':(row['anthology'] as int? ??0)>0?1:0,'upstream_id':row['id']};
  }
  static Future<List<Map<String,Object?>>> browse(Database db,{String query='',bool traditional=false,int offset=0,int limit=50})async{
    if(query.length>300||offset<0||limit<1||limit>500)throw const FormatException('搜索参数无效');
    final s=traditional?'hant':'hans';
    final q=query.trim();
    final aliases=traditional?<PoemEdition>[]:PoemEdition.matchingQuery(q);
    final extra=<String>[for(final e in aliases)...[e.author,e.title]];
    final aliasClause=aliases.isEmpty?'':' OR '+List.filled(aliases.length,'(a.name=? AND p.title=?)').join(' OR ');
    final where=q.isEmpty?'':'WHERE (instr(p.title,?)>0 OR instr(p.content,?)>0 OR instr(a.name,?)>0 OR instr(d.name,?)>0$aliasClause)';
    final rank=q.isEmpty?'p.id':'(CASE WHEN p.title=? THEN 100 ELSE 0 END + CASE WHEN instr(p.title,?)>0 THEN 25 ELSE 0 END + CASE WHEN a.name=? THEN 20 ELSE 0 END + CASE WHEN instr(p.content,?)>0 THEN 10 ELSE 0 END + CASE WHEN p.anthology>0 THEN 5 ELSE 0 END) DESC,p.id';
    final rows=await db.rawQuery('SELECT p.id,p.title,p.content,p.anthology,a.name AS author,d.name AS dynasty FROM poems_zh_$s p LEFT JOIN authors_zh_$s a ON a.id=p.author_id LEFT JOIN dynasties_zh_$s d ON d.id=p.dynasty_id $where ORDER BY $rank LIMIT ? OFFSET ?',[if(q.isNotEmpty)...[q,q,q,q,...extra,q,q,q,q],limit,offset]);
    return rows.map(adapt).toList();
  }
  static Future<Map<String,Object?>?> findExcerpt(Database db,String author,String needle,{String? title})async{
    final matches=<String,Map<String,Object?>>{};
    for(final s in ['hans','hant']){
      final rows=await db.rawQuery('SELECT p.id,p.title,p.content,p.anthology,a.name AS author,d.name AS dynasty FROM poems_zh_$s p JOIN authors_zh_$s a ON a.id=p.author_id LEFT JOIN dynasties_zh_$s d ON d.id=p.dynasty_id WHERE a.name=? ${title==null?'':'AND p.title=?'}',[author,if(title!=null)title]);
      for(final raw in rows){
        final row=adapt(raw);
        final norm=(row['content'] as String).replaceAll(RegExp(r'[\s\p{P}]',unicode:true),'');
        if(norm.contains(needle))matches[row['id'] as String]=row;
        if(matches.length>1)return null;
      }
    }
    return matches.length==1?matches.values.single:null;
  }
  static Future<List<Map<String,Object?>>> scan(Database db,List<String> terms,int after)async{
    if(terms.isEmpty)return [];
    final where=List.filled(terms.length,'instr(p.content,?)>0').join(' OR ');
    final rows=await db.rawQuery('SELECT p.id,p.title,p.content,p.anthology,a.name AS author,d.name AS dynasty FROM poems_zh_hans p LEFT JOIN authors_zh_hans a ON a.id=p.author_id LEFT JOIN dynasties_zh_hans d ON d.id=p.dynasty_id WHERE p.id>? AND ($where) ORDER BY p.id LIMIT 300',[after,...terms]);
    return rows.map(adapt).toList();
  }
}

class UpstreamInstaller {
  bool cancelled=false;
  HttpClient? client;
  void cancel(){cancelled=true;client?.close(force:true);}
  Future<HttpClientResponse> get(Uri uri)async{
    for(var i=0;i<6;i++){
      if(cancelled)throw StateError('已取消');
      if(uri.scheme!='https'||uri.userInfo.isNotEmpty||!['github.com','release-assets.githubusercontent.com','objects.githubusercontent.com'].contains(uri.host))throw const FormatException('不可信下载跳转');
      final req=await client!.getUrl(uri);req.followRedirects=false;
      final res=await req.close().timeout(const Duration(seconds:60));
      if([301,302,303,307,308].contains(res.statusCode)){
        final location=res.headers.value('location');await res.timeout(const Duration(seconds:60)).drain<void>();
        if(location==null)throw const FormatException('无效跳转');
        uri=uri.resolve(location);continue;
      }
      if(res.statusCode!=200)throw HttpException('HTTP '+res.statusCode.toString());
      return res;
    }
    throw const FormatException('下载跳转过多');
  }
  Future<int> install(void Function(String,int,int?) progress)async{
    cancelled=false;
    client=HttpClient()..connectionTimeout=const Duration(seconds:30)..autoUncompress=false;
    final dir=await UpstreamCorpus.directory();
    final temp=await Directory(dir).createTemp('install-');
    try{
      final response=await get(Uri.parse(UpstreamCorpus.releaseBase+'/checksums.txt'));
      final bytes=<int>[];
      await for(final chunk in response.timeout(const Duration(seconds:60))){
        if(bytes.length+chunk.length>65536)throw const FormatException('校验文件过大');
        bytes.addAll(chunk);
      }
      final expected=UpstreamCorpus.checksum(utf8.decode(bytes));
      final target=File(await UpstreamCorpus.path());
      final marker=File(target.path+'.sha256');
      if(await target.exists()&&await marker.exists()&&(await marker.readAsString()).trim()==expected){
        final db=await UpstreamCorpus.open();
        try{return await UpstreamCorpus.validate(db!);}finally{await db?.close();}
      }
      final archive=File(p.join(temp.path,'poetry.db.gz'));
      final res=await get(Uri.parse(UpstreamCorpus.releaseBase+'/'+UpstreamCorpus.archive));
      final sink=archive.openWrite();
      var n=0;
      try{
        await for(final chunk in res.timeout(const Duration(seconds:60))){
          if(cancelled)throw StateError('已取消');
          n+=chunk.length;if(n>1024*1024*1024)throw const FormatException('压缩文件过大');
          sink.add(chunk);await sink.flush();
          progress('下载',n,res.contentLength>0?res.contentLength:null);
        }
      }finally{await sink.close();}
      if((await sha256.bind(archive.openRead()).first).toString()!=expected)throw const FormatException('SHA-256不匹配');
      final unpacked=File(p.join(temp.path,'poetry.db'));
      final out=unpacked.openWrite();
      var size=0;
      try{
        await for(final chunk in archive.openRead().transform(gzip.decoder)){
          if(cancelled)throw StateError('已取消');
          size+=chunk.length;if(size>4*1024*1024*1024)throw const FormatException('解压文件过大');
          out.add(chunk);await out.flush();progress('解压',size,null);
        }
      }finally{await out.close();}
      progress('校验数据库',0,null);
      final db=await openDatabase(unpacked.path,readOnly:true,singleInstance:false);
      late int count;
      try{count=await UpstreamCorpus.validate(db);}finally{await db.close();}
      if(cancelled)throw StateError('已取消');
      // Fixed-release file; never replace an installed corpus in place.
      if(await target.exists())throw StateError('已有数据库但校验标记不一致，请保留旧库并检查资源');
      // Publish marker first; a crash before the database rename is retryable.
      await marker.writeAsString(expected,flush:true);
      await unpacked.rename(target.path);
      return count;
    }finally{client?.close(force:true);client=null;await temp.delete(recursive:true);}
  }
}

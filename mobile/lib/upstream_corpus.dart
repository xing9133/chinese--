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
  static const scopes={'all','poetry','core','balanced'};
  static String scopeLabel(String scope)=>switch(scope){
    'core'=>'经典选本限定',
    'poetry'=>'诗词曲全范围',
    'balanced'=>'经典优先 · 诗词曲',
    _=>'完整古典文献库',
  };
  static String scopePredicate(String scope){
    if(!scopes.contains(scope))throw const FormatException('检索范围无效');
    if(scope=='all')return '';
    const poetry='(p.type_id BETWEEN 10 AND 39 OR p.type_id BETWEEN 50 AND 59 OR p.type_id BETWEEN 70 AND 79)';
    return scope=='core'?'$poetry AND p.anthology>0':poetry;
  }
  static Future<List<Map<String,Object?>>> browse(Database db,{String query='',bool traditional=false,int offset=0,int limit=50,String scope='all'})async{
    if(query.length>300||offset<0||limit<1||limit>500)throw const FormatException('搜索参数无效');
    final s=traditional?'hant':'hans';
    final q=query.trim();
    final aliases=traditional?<PoemEdition>[]:PoemEdition.matchingQuery(q);
    final extra=<String>[for(final e in aliases)...[e.author,e.title]];
    final aliasClause=aliases.isEmpty?'':' OR '+List.filled(aliases.length,'(a.name=? AND p.title=?)').join(' OR ');
    final scopeSql=scopePredicate(scope);
    final conditions=[if(scopeSql.isNotEmpty)scopeSql,if(q.isNotEmpty)'(instr(p.title,?)>0 OR instr(p.content,?)>0 OR instr(a.name,?)>0 OR instr(d.name,?)>0$aliasClause)'];
    final where=conditions.isEmpty?'':'WHERE '+conditions.join(' AND ');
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
  // Fixed upstream v0.8.0 gzip asset size, verified against release metadata.
  static const archiveBytes=507948722;
  static bool _installing=false;
  bool cancelled=false;
  HttpClient? client;
  void cancel(){cancelled=true;client?.close(force:true);}
  static bool validRange(String? header,int offset,int total){
    final match=RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(header??'');
    if(match==null||offset<0||offset>=total)return false;
    return int.tryParse(match.group(1)!)==offset&&
      int.tryParse(match.group(2)!)==total-1&&
      int.tryParse(match.group(3)!)==total;
  }
  Future<HttpClientResponse> get(Uri uri,{int offset=0})async{
    for(var i=0;i<6;i++){
      if(cancelled)throw StateError('已取消');
      if(uri.scheme!='https'||uri.userInfo.isNotEmpty||!['github.com','release-assets.githubusercontent.com','objects.githubusercontent.com'].contains(uri.host))throw const FormatException('不可信下载跳转');
      final req=await client!.getUrl(uri);req.followRedirects=false;
      req.headers.set(HttpHeaders.acceptEncodingHeader,'identity');
      if(offset>0)req.headers.set(HttpHeaders.rangeHeader,'bytes=$offset-');
      final res=await req.close().timeout(const Duration(seconds:60));
      if([301,302,303,307,308].contains(res.statusCode)){
        final location=res.headers.value('location');await res.timeout(const Duration(seconds:60)).drain<void>();
        if(location==null)throw const FormatException('无效跳转');
        uri=uri.resolve(location);continue;
      }
      if(res.statusCode!=200&&!(offset>0&&res.statusCode==206))throw HttpException('HTTP '+res.statusCode.toString());
      return res;
    }
    throw const FormatException('下载跳转过多');
  }
  Future<void> downloadAsset(File archive,void Function(String,int,int?) progress,{String asset=UpstreamCorpus.archive,int expectedBytes=archiveBytes})async{
    var offset=await archive.exists()?await archive.length():0;
    if(offset>expectedBytes){await archive.delete();offset=0;}
    if(offset==expectedBytes)return;
    final res=await get(Uri.parse(UpstreamCorpus.releaseBase+'/'+asset),offset:offset);
    final encoding=res.headers.value(HttpHeaders.contentEncodingHeader);
    if(encoding!=null&&encoding.toLowerCase()!='identity')throw const FormatException('下载内容编码不匹配');
    final append=res.statusCode==206;
    if(append&&!validRange(res.headers.value(HttpHeaders.contentRangeHeader),offset,expectedBytes))throw const FormatException('续传范围无效');
    // If the server ignores Range, restart safely rather than append a full body.
    if(!append)offset=0;
    if(res.contentLength>=0&&res.contentLength!=expectedBytes-offset)throw const FormatException('下载长度不匹配');
    var n=offset;
    final sink=archive.openWrite(mode:append?FileMode.append:FileMode.write);
    final watch=Stopwatch()..start();
    var buffered=0;
    progress(append?'继续下载':'下载',n,expectedBytes);
    try{
      await for(final chunk in res.timeout(const Duration(seconds:60))){
        if(cancelled)throw StateError('已取消');
        if(n+chunk.length>expectedBytes)throw const FormatException('压缩文件超出预期长度');
        sink.add(chunk);n+=chunk.length;buffered+=chunk.length;
        if(buffered>=1024*1024){await sink.flush();buffered=0;}
        if(watch.elapsedMilliseconds>=200){progress(append?'继续下载':'下载',n,expectedBytes);watch.reset();}
      }
    }finally{await sink.close();}
    if(n!=expectedBytes)throw const FormatException('下载尚未完整，可再次继续');
    progress('下载',n,expectedBytes);
  }
  Future<int> install(void Function(String,int,int?) progress)async{
    if(_installing)throw StateError('已有诗库安装任务');
    _installing=true;
    cancelled=false;
    Directory? temp;
    try{
      client=HttpClient()..connectionTimeout=const Duration(seconds:30)..autoUncompress=false;
      final dir=await UpstreamCorpus.directory();
      final response=await get(Uri.parse(UpstreamCorpus.releaseBase+'/checksums.txt'));
      final bytes=<int>[];
      await for(final chunk in response.timeout(const Duration(seconds:60))){
        if(bytes.length+chunk.length>65536)throw const FormatException('校验文件过大');
        bytes.addAll(chunk);
      }
      if(cancelled)throw StateError('已取消');
      final expected=UpstreamCorpus.checksum(utf8.decode(bytes));
      final target=File(await UpstreamCorpus.path());
      final marker=File(target.path+'.sha256');
      if(await target.exists()){
        if(!await marker.exists()||(await marker.readAsString()).trim()!=expected)throw StateError('已有数据库但校验标记不一致，旧库已保留');
        final db=await UpstreamCorpus.open();
        try{return await UpstreamCorpus.validate(db!);}finally{await db?.close();}
      }
      // Partial is keyed by the published digest; never reuse bytes from another release.
      final archive=File(p.join(dir,'poetry-$expected.gz.part'));
      await downloadAsset(archive,progress);
      if(cancelled)throw StateError('已取消');
      progress('校验压缩包',0,null);
      if((await sha256.bind(archive.openRead()).first).toString()!=expected){
        await archive.delete();
        throw const FormatException('SHA-256不匹配，损坏下载已清除');
      }
      if(cancelled)throw StateError('已取消');
      temp=await Directory(dir).createTemp('install-');
      final unpacked=File(p.join(temp.path,'poetry.db'));
      final out=unpacked.openWrite();
      final watch=Stopwatch()..start();
      var size=0,buffered=0;
      try{
        await for(final chunk in archive.openRead().transform(gzip.decoder)){
          if(cancelled)throw StateError('已取消');
          size+=chunk.length;if(size>4*1024*1024*1024)throw const FormatException('解压文件过大');
          out.add(chunk);buffered+=chunk.length;
          if(buffered>=4*1024*1024){await out.flush();buffered=0;}
          if(watch.elapsedMilliseconds>=200){progress('解压',size,null);watch.reset();}
        }
      }finally{await out.close();}
      progress('校验数据库',0,null);
      final db=await openDatabase(unpacked.path,readOnly:true,singleInstance:false);
      late int count;
      try{count=await UpstreamCorpus.validate(db);}finally{await db.close();}
      if(cancelled)throw StateError('已取消');
      if(await target.exists())throw StateError('已有数据库，旧库已保留');
      await marker.writeAsString(expected,flush:true);
      await unpacked.rename(target.path);
      try{await archive.delete();}on FileSystemException{/* installation already committed */}
      return count;
    }finally{
      client?.close(force:true);client=null;
      try{if(temp!=null)await temp.delete(recursive:true);}on FileSystemException{/* leave temporary file for manual recovery */}
      finally{_installing=false;}
    }
  }
}

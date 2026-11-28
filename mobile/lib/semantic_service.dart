import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'seed_poems.dart';
import 'store.dart';
import 'upstream_corpus.dart';

class SemanticSearchResult {
  const SemanticSearchResult(this.rows,this.candidateCount);
  final List<Map<String,Object?>> rows;
  final int candidateCount;
  int get rejected=>candidateCount-rows.length;
}

/// Reuses a compatible upstream hybrid retrieval service, not an on-device model.
/// A successful response alone does not attest to the remote model identity.
class SemanticService {
  static const storage=FlutterSecureStorage(aOptions:AndroidOptions(encryptedSharedPreferences:true));
  static const defaultBase='https://poetry.palemoky.com';
  static Future<String> load()async=>await storage.read(key:'semantic_server_v1')??defaultBase;
  static Uri endpoint(String base,String query,{int limit=30}){
    final u=Uri.parse(base.trim());
    if(u.scheme!='https'||u.host.isEmpty||u.userInfo.isNotEmpty||u.hasQuery||u.hasFragment||query.trim().isEmpty||query.trim().runes.length>200||limit<1||limit>50)throw const FormatException('语义接口参数无效');
    return u.replace(path:u.path.replaceFirst(RegExp(r'/+$'),'')+'/api/v1/poems/semantic',queryParameters:{'q':query.trim(),'lang':'zh-Hans','limit':'$limit'});
  }
  static Future<void> save(String base)async{
    endpoint(base,'测试');await storage.write(key:'semantic_server_v1',value:base.trim());
  }
  static List<Map<String,Object?>> parse(String raw){
    final obj=jsonDecode(raw);
    if(obj is! Map||obj['data'] is! List)throw const FormatException('语义接口格式无效');
    final rows=<Map<String,Object?>>[];
    final seen=<String>{};
    for(final item in (obj['data'] as List).take(50)){
      if(item is! Map)continue;
      final title=item['title'],parts=item['content'],a=item['author'],d=item['dynasty'];
      final author=a is Map?a['name']:null,dynasty=d is Map?d['name']:null;
      if(title is! String||author is! String||dynasty is! String||parts is! List||parts.isEmpty||parts.any((p)=>p is! String))continue;
      final body=parts.cast<String>().join('\n');
      if(title.trim().isEmpty||author.trim().isEmpty||body.trim().isEmpty||body.length>500000)continue;
      final poem=SeedPoem(dynasty,author,title,body);
      if(seen.add(poem.id))rows.add(poem.row);
    }
    if(rows.isEmpty&&(obj['data'] as List).isNotEmpty)throw const FormatException('语义接口未返回有效作品');
    return rows;
  }
  static Future<int> probe(String base)async=>(await _fetch(base,'离别之后思念故乡和亲人',limit:3)).length;
  static Future<List<Map<String,Object?>>> _fetch(String base,String query,{int limit=30})async{
    final uri=endpoint(base,query,limit:limit);
    final client=HttpClient()..connectionTimeout=const Duration(seconds:15);
    try{
      final req=await client.getUrl(uri);req.followRedirects=false;
      final response=await req.close().timeout(const Duration(seconds:60));
      if(response.statusCode==503)throw StateError('服务未启用语义检索');
      if(response.statusCode==429)throw StateError('服务限流，请稍后手动重试');
      if(response.statusCode==502)throw StateError('向量嵌入服务不可用（HTTP 502）');
      if(response.statusCode==400)throw StateError('服务拒绝查询参数（HTTP 400）');
      if(response.statusCode==404)throw StateError('服务器没有此语义接口（HTTP 404）');
      if(response.statusCode!=200)throw StateError('语义服务请求失败（HTTP ${response.statusCode}）');
      final bytes=<int>[];
      await for(final chunk in response.timeout(const Duration(seconds:60))){
        if(bytes.length+chunk.length>8*1024*1024)throw const FormatException('响应过大');
        bytes.addAll(chunk);
      }
      return parse(utf8.decode(bytes));
    }finally{client.close(force:true);}
  }
  static Future<SemanticSearchResult> search(PoetryStore store,String base,String query,{int limit=30})async{
      final candidates=await _fetch(base,query,limit:limit);
      final verified=<Map<String,Object?>>[];
      final db=await UpstreamCorpus.open();
      try{
        for(final row in candidates){
          final id=row['id'] as String;
          final local=await store.db.query('source',where:'id=?',whereArgs:[id],limit:1);
          Map<String,Object?>? match;
          if(local.isNotEmpty&&['title','author','dynasty','content'].every((k)=>local.single[k]==row[k]))match=local.single;
          if(match==null&&db!=null){
            final items=await db.rawQuery('SELECT p.id,p.title,p.content,p.anthology,a.name AS author,d.name AS dynasty FROM poems_zh_hans p JOIN authors_zh_hans a ON a.id=p.author_id LEFT JOIN dynasties_zh_hans d ON d.id=p.dynasty_id WHERE p.title=? AND a.name=?',[row['title'],row['author']]);
            for(final raw in items){
              final candidate=UpstreamCorpus.adapt(raw);
              if(candidate['id']==id){match=candidate;break;}
            }
          }
          if(match!=null)verified.add({...match,'verification':'语义服务候选 · 本地全文指纹核验'});
        }
      }finally{await db?.close();}
      return SemanticSearchResult(verified,candidates.length);
  }
}

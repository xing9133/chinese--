import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'ai_usage.dart';
import 'store.dart';
import 'search_diagnostics.dart';

class CloudEmbedding {
  static const endpoint='https://api.siliconflow.cn/v1/embeddings';
  static const models=['BAAI/bge-m3','Pro/BAAI/bge-m3'];
  static const dimensions=1024;
  static final cache=EmbeddingSessionCache();
  String cacheId(String text)=>sha256.convert(utf8.encode(jsonEncode([endpoint,model,key.trim(),text.trim()]))).toString();
  Int8List? cached(String text)=>cache.get(cacheId(text));
  static const _storage=FlutterSecureStorage(aOptions:AndroidOptions(encryptedSharedPreferences:true));
  final String key,model;
  const CloudEmbedding(this.key,this.model);
  void validate(){
    if(key.trim().isEmpty||key.length>4096||key.contains(RegExp(r'[\r\n]'))||!models.contains(model))throw const FormatException('请检查独立Embedding密钥和BGE-M3模型');
  }
  static Future<CloudEmbedding?> load()async{
    final raw=await _storage.read(key:'cloud_embedding_v1');
    if(raw==null)return null;
    final obj=jsonDecode(raw) as Map;
    return CloudEmbedding(obj['key'] as String,obj['model'] as String);
  }
  Future<void> save()async{
    validate();
    cache.clear();
    await _storage.write(key:'cloud_embedding_v1',value:jsonEncode({'key':key.trim(),'model':model}));
  }
  static Future<void> clear()async{cache.clear();await _storage.delete(key:'cloud_embedding_v1');}
  static Int8List quantize(List<num> vector){
    if(vector.length!=dimensions||vector.any((v)=>!v.isFinite))throw const FormatException('向量维数或数值无效');
    // Mirror upstream float32 conversion before L2 normalization.
    final v=Float32List.fromList(vector.map((x)=>x.toDouble()).toList());
    var sum=0.0;
    for(final x in v){sum+=x*x;}
    final norm=math.sqrt(sum);
    if(!norm.isFinite||norm==0)throw const FormatException('零向量或非法范数');
    return Int8List.fromList(v.map((x)=>(x/norm*127).round().clamp(-127,127).toInt()).toList());
  }
  static Int8List parse(Object? obj,String requestedModel){
    if(obj is! Map||obj['data'] is! List)throw const FormatException('Embedding响应结构不匹配');
    if(obj['model']!=requestedModel)throw const FormatException('Embedding模型标识不匹配');
    final data=obj['data'] as List;
    if(data.length!=1||data.single is! Map)throw const FormatException('应只返回一个查询向量');
    final row=data.single as Map;
    final vector=row['embedding'];
    if(row['index']!=0||vector is! List||vector.any((x)=>x is! num))throw const FormatException('Embedding向量结构不匹配');
    if(vector.length!=dimensions)throw const FormatException('Embedding向量不是1024维');
    return quantize(vector.cast<num>());
  }
  Future<Int8List> embed(PoetryStore store,String query,{bool forceNetwork=false})async{
    validate();
    final text=query.trim();
    if(text.isEmpty||text.runes.length>200)throw const FormatException('查询须为1–200字符');
    final cacheKey=cacheId(text);
    if(!forceNetwork){final hit=cache.get(cacheKey);if(hit!=null)return hit;}
    final id=await AiUsage.reserve(store,'query_embedding',model);
    final client=HttpClient()..connectionTimeout=const Duration(seconds:15);
    try{
      final obj=await (()async{
        final req=await client.postUrl(Uri.parse(endpoint));
        req.followRedirects=false;
        req.headers.set(HttpHeaders.authorizationHeader,'Bearer ${key.trim()}');
        req.headers.contentType=ContentType('application','json',charset:'utf-8');
        req.add(utf8.encode(jsonEncode({'model':model,'input':text,'encoding_format':'float'})));
        final res=await req.close();
        if(res.statusCode!=200)throw SearchDiagnostic.http(res.statusCode);
        final bytes=<int>[];
        await for(final chunk in res){
          if(bytes.length+chunk.length>512*1024)throw const FormatException('向量响应过大');
          bytes.addAll(chunk);
        }
        return jsonDecode(utf8.decode(bytes));
      })().timeout(const Duration(seconds:60),onTimeout:(){client.close(force:true);throw const SearchDiagnostic('E_TIMEOUT','硅基流动请求超时，请检查网络后重试');});
      final vector=parse(obj,model);
      await store.db.update('ai_requests',{'state':'response',...AiUsage.tokens((obj as Map)['usage'])},where:'id=?',whereArgs:[id]);
      cache.put(cacheKey,vector);
      return vector;
    }catch(e){
      // Preserve the original error even if writing the usage log fails.
      try{await store.db.update('ai_requests',{'state':'unknown'},where:'id=?',whereArgs:[id]);}catch(_){/* reserved attempt remains counted */}
      throw SearchDiagnostic.from(e,'云端Embedding');
    }finally{client.close(force:true);}
  }
}

// Memory only: no query text, credentials, or embeddings saved to disk or backups.
class EmbeddingSessionCache{
  EmbeddingSessionCache({this.capacity=64,this.ttl=const Duration(minutes:30),DateTime Function()? now}):_now=now??DateTime.now;
  final int capacity;
  final Duration ttl;
  final DateTime Function() _now;
  final _rows=<String,(DateTime,Int8List)>{};
  Int8List? get(String key){
    final row=_rows.remove(key);
    if(row==null)return null;
    final age=_now().difference(row.$1);
    if(age.isNegative||age>=ttl)return null;
    _rows[key]=row;
    return Int8List.fromList(row.$2);
  }
  void put(String key,Int8List vector){
    if(capacity<=0)return;
    _rows.remove(key);
    _rows[key]=(_now(),Int8List.fromList(vector));
    while(_rows.length>capacity){_rows.remove(_rows.keys.first);}
  }
  void clear()=>_rows.clear();
}

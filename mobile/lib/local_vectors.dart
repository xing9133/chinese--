import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'upstream_corpus.dart';

class LocalVectors {
  static const archiveName='poetry-vectors.db.zst';
  static const archiveBytes=198328887;
  static const _channel=MethodChannel('poetryatlas/vectors');
  static bool _busy=false;
  static final _rankCache=LocalRankCache();
  final downloader=UpstreamInstaller();
  bool get cancelled=>downloader.cancelled;
  void cancel()=>downloader.cancel();
  static Future<String> path()async=>p.join(await UpstreamCorpus.directory(),'vectors-v080.db');
  static String checksum(String text){
    final matches=RegExp(r'^([a-fA-F0-9]{64})[ \t]+\*?poetry-vectors\.db\.zst[ \t]*\r?$',multiLine:true).allMatches(text).toList();
    if(matches.length!=1)throw const FormatException('向量校验文件无效');
    return matches.single.group(1)!.toLowerCase();
  }
  static Uint8List textHash(String title,String author,List<String> parts){
    final text=title+'\n'+author+'\n'+parts.join();
    return Uint8List.fromList(sha256.convert(utf8.encode(String.fromCharCodes(text.runes.take(1500)))).bytes.take(16).toList());
  }
  static bool hashMatches(List<int> a,List<int> b)=>a.length==16&&b.length==16&&List.generate(16,(i)=>a[i]==b[i]).every((x)=>x);
  static Future<Map?> _state()async{
    try{
      final file=File(await path()),corpus=File(await UpstreamCorpus.path());
      final marker=File(file.path+'.verified.json'),cm=File(corpus.path+'.sha256');
      if(!await file.exists()||!await marker.exists()||!await corpus.exists()||!await cm.exists())return null;
      final raw=jsonDecode(await marker.readAsString());
      if(raw is! Map||raw['release']!=UpstreamCorpus.tag||raw['count'] is! int||(raw['count'] as int)<=0||raw['fingerprint'] is! String||
        raw['corpusDigest']!=(await cm.readAsString()).trim()||raw['vectorSize']!=await file.length()||raw['corpusSize']!=await corpus.length()||
        raw['vectorModified']!=(await file.lastModified()).millisecondsSinceEpoch||raw['corpusModified']!=(await corpus.lastModified()).millisecondsSinceEpoch)return null;
      return raw;
    }catch(_){return null;}
  }
  static Future<int> ready()async=>(await _state())?['count'] as int? ??0;
  static Future<String?> fingerprint()async=>(await _state())?['fingerprint'] as String?;
  Future<int> install(void Function(String,int,int?) progress)async{
    if(_busy)throw StateError('已有向量库任务');
    _busy=true;
    Directory? temp;
    try{
      downloader.cancelled=false;
      final corpus=File(await UpstreamCorpus.path()),cm=File(corpus.path+'.sha256');
      if(!await corpus.exists()||!await cm.exists())throw StateError('请先安装完整原始诗库');
      final installed=await ready();
      if(installed>0)return installed;
      _rankCache.clear();
      final target=File(await path());
      if(await target.exists())throw StateError('旧向量库校验标记不一致，请删除后重装');
      final dir=await UpstreamCorpus.directory();
      downloader.client=HttpClient()..connectionTimeout=const Duration(seconds:30)..autoUncompress=false;
      final res=await downloader.get(Uri.parse(UpstreamCorpus.releaseBase+'/checksums.txt'));
      final bytes=<int>[];
      await for(final chunk in res.timeout(const Duration(seconds:60))){
        if(bytes.length+chunk.length>65536)throw const FormatException('校验文件过大');
        bytes.addAll(chunk);
      }
      final checks=utf8.decode(bytes),expected=checksum(checks),corpusDigest=UpstreamCorpus.checksum(checks);
      if((await cm.readAsString()).trim()!=corpusDigest)throw StateError('原始诗库版本不匹配');
      final partial=File(p.join(dir,'vectors-'+expected+'.zst.part'));
      await downloader.downloadAsset(partial,progress,asset:archiveName,expectedBytes:archiveBytes);
      progress('校验压缩包',0,null);
      if((await sha256.bind(partial.openRead()).first).toString()!=expected){
        await partial.delete();throw const FormatException('向量压缩包SHA-256不匹配');
      }
      if(cancelled)throw StateError('已取消');
      temp=await Directory(dir).createTemp('vector-install-');
      final unpacked=File(p.join(temp.path,'vectors.db'));
      progress('原生Zstandard解压',0,null);
      await _channel.invokeMethod<int>('decompress',{'src':partial.path,'dst':unpacked.path});
      if(cancelled)throw StateError('已取消');
      progress('全库ID及原文哈希核验',0,null);
      final verified=await _channel.invokeMapMethod<String,dynamic>('verify',{'vector':unpacked.path,'corpus':corpus.path});
      if(verified==null||verified['count'] is! int||verified['fingerprint'] is! String)throw const FormatException('向量元数据无效');
      if(cancelled)throw StateError('已取消');
      final marker=File(target.path+'.verified.json');
      final state={'release':UpstreamCorpus.tag,...verified,'vectorDigest':expected,'corpusDigest':corpusDigest,
        'vectorSize':await unpacked.length(),'corpusSize':await corpus.length(),
        'vectorModified':(await unpacked.lastModified()).millisecondsSinceEpoch,'corpusModified':(await corpus.lastModified()).millisecondsSinceEpoch};
      await marker.writeAsString(jsonEncode(state),flush:true);
      await unpacked.rename(target.path);
      try{await partial.delete();}on FileSystemException{/* already installed */}
      return verified['count'] as int;
    }finally{
      downloader.client?.close(force:true);downloader.client=null;
      try{if(temp!=null)await temp.delete(recursive:true);}on FileSystemException{/* preserve failed temporary file */}
      finally{_busy=false;}
    }
  }
  static Future<void> remove()async{
    if(_busy)throw StateError('向量库正在使用');
    _busy=true;
    try{
      _rankCache.clear();
      final file=File(await path()),marker=File(file.path+'.verified.json');
      if(await marker.exists())await marker.delete();
      if(await file.exists())await file.delete();
    }finally{_busy=false;}
  }
  static Future<List<Map<String,Object?>>> search(Int8List vector,{int limit=30,String scope='all',void Function(String)? onPhase})async{
    if(_busy)throw StateError('向量库正在使用');
    if(vector.length!=1024||limit<1||limit>100||!UpstreamCorpus.scopes.contains(scope))throw const FormatException('向量检索参数无效');
    _busy=true;
    try{
      final state=await _state();
      if(state==null)throw StateError('请先安装并核验向量库');
      final cacheKey=LocalRankCache.key(state,vector,limit,scope:scope);
      final cached=_rankCache.get(cacheKey);
      onPhase?.call(cached==null?'Android原生向量扫描':'本地向量排名缓存命中');
      final hits=cached??await _channel.invokeListMethod<dynamic>('rank',{'vector':await path(),'query':Uint8List.view(vector.buffer,vector.offsetInBytes,vector.lengthInBytes),
        'count':state['count'],'fingerprint':state['fingerprint'],'limit':limit,'scope':scope,if(scope!='all')'corpus':await UpstreamCorpus.path()});
      if(hits==null)throw const FormatException('向量结果无效');
      onPhase?.call('候选作品原文核验');
      final db=await UpstreamCorpus.open();
      if(db==null)throw StateError('原始诗库不可用');
      try{
        // Fetch candidate originals in one bounded SQL query, not 100 bridge round trips.
        final ids=<int>[];
        for(final hit in hits){
          if(hit is! Map||hit['id'] is! int||hit['hash'] is! Uint8List||hit['score'] is! int)throw const FormatException('向量候选格式无效');
          ids.add(hit['id'] as int);
        }
        if(ids.isEmpty)return [];
        if(ids.length>limit||ids.toSet().length!=ids.length)throw const FormatException('向量候选数量无效');
        // Android CursorWindow is bounded. Hydrate short batches, reducing the
        // chance of large candidate payloads failing as a single platform message.
        final byId=<Object?,Map<String,Object?>>{};
        for(var start=0;start<ids.length;start+=10){
          final chunk=ids.skip(start).take(10).toList();
          final found=await db.rawQuery("SELECT p.id,p.title,p.content,p.anthology,a.name AS author,d.name AS dynasty FROM poems_zh_hans p LEFT JOIN authors_zh_hans a ON a.id=p.author_id LEFT JOIN dynasties_zh_hans d ON d.id=p.dynasty_id WHERE p.id IN ("+List.filled(chunk.length,'?').join(',')+")",chunk);
          for(final row in found){byId[row['id']]=row;}
        }
        final rows=<Map<String,Object?>>[];
        for(final hit in hits){
          final row=byId[(hit as Map)['id']];
          if(row==null)throw const FormatException('向量作品ID不匹配');
          final parts=(jsonDecode(row['content'] as String) as List).cast<String>();
          if(!hashMatches(textHash(row['title'] as String,(row['author'] as String?)??'',parts),hit['hash'] as Uint8List))throw const FormatException('向量作品原文哈希不匹配');
          rows.add({...UpstreamCorpus.adapt(row),'verification':'BGE-M3本地向量 · 原文哈希核验','vector_score':hit['score']});
        }
        // Cache only after every returned candidate has passed original-text checks.
        if(cached==null)_rankCache.put(cacheKey,hits);
        return rows;
      }finally{await db.close();}
    }finally{_busy=false;}
  }
}

// Bounded session cache stores only rank IDs, scores and 16-byte hashes, not poems
// or user descriptions. Every reuse still validates the resource marker and originals.
class LocalRankCache {
  LocalRankCache({this.capacity=4});
  final int capacity;
  final _items=<String,List<dynamic>>{};
  static String key(Map state,Int8List vector,int limit,{String scope='all'})=>sha256.convert(utf8.encode(jsonEncode([
    state['release'],state['count'],state['fingerprint'],state['vectorDigest'],state['corpusDigest'],
    state['vectorSize'],state['corpusSize'],state['vectorModified'],state['corpusModified'],limit,scope,
    base64Encode(Uint8List.view(vector.buffer,vector.offsetInBytes,vector.lengthInBytes))
  ]))).toString();
  static List<dynamic> copy(List<dynamic> rows)=>[for(final row in rows)
    {'id':(row as Map)['id'],'score':row['score'],'hash':Uint8List.fromList(row['hash'] as Uint8List)}];
  List<dynamic>? get(String key){
    final rows=_items.remove(key);
    if(rows==null)return null;
    _items[key]=rows;
    return copy(rows);
  }
  void put(String key,List<dynamic> rows){
    if(capacity<=0)return;
    _items.remove(key);_items[key]=copy(rows);
    while(_items.length>capacity){_items.remove(_items.keys.first);}
  }
  void clear()=>_items.clear();
}

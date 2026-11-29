import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';
import 'cloud_embedding.dart';
import 'local_vectors.dart';
import 'store.dart';
import 'upstream_corpus.dart';

class VectorSample {
  const VectorSample(this.text,this.vector);
  final String text;
  final Int8List vector;
}
class CompatibilityResult {
  const CompatibilityResult(this.scores);
  final List<double> scores;
  bool get passed=>scores.length==3&&scores.every((s)=>s>=0.90);
}
class VectorCompatibility {
  static const storage=FlutterSecureStorage(aOptions:AndroidOptions(encryptedSharedPreferences:true));
  static double cosine(List<int> a,List<int> b){
    if(a.length!=1024||b.length!=1024)throw const FormatException('向量长度不匹配');
    var dot=0,aa=0,bb=0;
    for(var i=0;i<a.length;i++){dot+=a[i]*b[i];aa+=a[i]*a[i];bb+=b[i]*b[i];}
    if(aa==0||bb==0)throw const FormatException('零向量');
    return dot/math.sqrt(aa*bb);
  }
  static Future<String> status(String model)async{
    final fingerprint=await LocalVectors.fingerprint();
    if(fingerprint==null)return 'untested';
    final raw=await storage.read(key:'vector_compatibility_v1:'+model);
    if(raw==null)return 'untested';
    try{
      final data=jsonDecode(raw);
      final when=DateTime.parse(data['date'] as String);
      final age=DateTime.now().difference(when);
      if(data['fingerprint']!=fingerprint||age.isNegative||age.inDays>=7)return 'untested';
      return data['passed']==true?'passed':'failed';
    }catch(_){return 'untested';}
  }
  static Future<List<VectorSample>> samples()async{
    if(await LocalVectors.ready()==0)throw StateError('请先安装并核验完整诗库及向量库');
    final poems=await UpstreamCorpus.open();
    if(poems==null)throw StateError('原始诗库不可用');
    Database? vectors;
    try{
      vectors=await openDatabase(await LocalVectors.path(),readOnly:true,singleInstance:false);
      final out=<VectorSample>[];
      // Use three distinct public-domain documents, matching upstream title/author/body concatenation.
      for(final pair in [('李白','静夜思'),('王维','相思'),('杜甫','春望')]){
        final rows=await poems.rawQuery("SELECT p.id,p.title,p.content,a.name AS author FROM poems_zh_hans p JOIN authors_zh_hans a ON a.id=p.author_id WHERE a.name=? AND p.title=? ORDER BY p.id LIMIT 10",[pair.$1,pair.$2]);
        var matched=false;
        for(final r in rows){
          final parts=(jsonDecode(r['content'] as String) as List).cast<String>();
          final title=r['title'] as String,author=r['author'] as String;
          final text=title+'\n'+author+'\n'+parts.join();
          if(text.runes.length>200||text!=text.trim())continue;
          final items=await vectors.query('vectors',columns:['vector','text_hash'],where:'id=?',whereArgs:[r['id']],limit:1);
          if(items.length!=1)continue;
          final blob=items.single['vector'],hash=items.single['text_hash'];
          if(blob is! Uint8List||blob.length!=1024||hash is! Uint8List||!LocalVectors.hashMatches(LocalVectors.textHash(title,author,parts),hash))continue;
          out.add(VectorSample(text,Int8List.view(blob.buffer,blob.offsetInBytes,blob.lengthInBytes)));
          matched=true;break;
        }
        if(!matched)throw StateError('兼容性检测样本缺失：'+pair.$2);
      }
      return out;
    }finally{await vectors?.close();await poems.close();}
  }
  static Future<CompatibilityResult> check(PoetryStore store,CloudEmbedding config,List<VectorSample> samples)async{
    final fp=await LocalVectors.fingerprint();
    if(fp==null||samples.length!=3)throw StateError('本地向量库不可用');
    final scores=<double>[];
    for(final sample in samples){scores.add(cosine(await config.embed(store,sample.text,forceNetwork:true),sample.vector));}
    if(await LocalVectors.fingerprint()!=fp)throw StateError('检测期间向量库发生变化');
    final result=CompatibilityResult(scores);
    await storage.write(key:'vector_compatibility_v1:'+config.model,value:jsonEncode({'fingerprint':fp,'passed':result.passed,'date':DateTime.now().toIso8601String()}));
    return result;
  }
}

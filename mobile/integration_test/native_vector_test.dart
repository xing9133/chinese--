import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:poetry_atlas/local_vectors.dart';
import 'package:poetry_atlas/upstream_corpus.dart';
import 'package:poetry_atlas/hybrid_search.dart';

const channel=MethodChannel('poetryatlas/vectors');
const release=MethodChannel('poetryatlas/release');

void main(){
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android native channels: zstd, full fingerprint, signed rank, rejection, installed version',(tester)async{
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Text('Native test fixture only'))));
    final info=await release.invokeMapMethod<String,dynamic>('appInfo');
    expect(info?['name'],isNotEmpty);
    expect(info?['code'],isA<int>());
    final dir=await Directory(await UpstreamCorpus.directory()).createTemp('native-test-');
    try{
      final z=File(p.join(dir.path,'hello.zst'));
      // Valid Zstandard frame containing five bytes: hello. Not a corpus asset.
      await z.writeAsBytes([0x28,0xb5,0x2f,0xfd,0x20,0x05,0x29,0,0,0x68,0x65,0x6c,0x6c,0x6f],flush:true);
      final output=File(p.join(dir.path,'hello.txt'));
      final size=await channel.invokeMethod<int>('decompress',{'src':z.path,'dst':output.path});
      expect(size,5);
      expect(await output.readAsString(),'hello');
      final invalid=File(p.join(dir.path,'invalid.zst'));
      await invalid.writeAsBytes([1,2,3]);
      final badOutput=File(p.join(dir.path,'invalid.txt'));
      await expectLater(channel.invokeMethod<int>('decompress',{'src':invalid.path,'dst':badOutput.path}),throwsA(isA<PlatformException>()));
      expect(await badOutput.exists(),isFalse);

      final corpus=p.join(dir.path,'fixture-corpus.db'),vector=p.join(dir.path,'fixture-vectors.db');
      final db=await openDatabase(corpus,singleInstance:false);
      final vb=await openDatabase(vector,singleInstance:false);
      final digest=BytesBuilder();
      try{
        await db.execute('CREATE TABLE authors_zh_hans(id INTEGER PRIMARY KEY,name TEXT)');
        await db.execute('CREATE TABLE poems_zh_hans(id INTEGER PRIMARY KEY,title TEXT,content TEXT,author_id INTEGER, dynasty_id INTEGER, anthology INTEGER, type_id INTEGER)');
        await db.insert('authors_zh_hans',{'id':1,'name':'测试作者'});
        await db.execute('CREATE TABLE dynasties_zh_hans(id INTEGER PRIMARY KEY,name TEXT)');
        await db.insert('dynasties_zh_hans',{'id':1,'name':'测试朝代'});
        await vb.execute('CREATE TABLE meta(key TEXT PRIMARY KEY,value TEXT NOT NULL)');
        await vb.execute('CREATE TABLE vectors(id INTEGER PRIMARY KEY,text_hash BLOB NOT NULL,vector BLOB NOT NULL)');
        for(final id in [1,2,3,4]){
          final title='测试作品$id',parts=['用于原生接口测试的文本$id','并非真实诗库'];
          await db.insert('poems_zh_hans',{'id':id,'title':title,'content':jsonEncode(parts),'author_id':1,'dynasty_id':1,'anthology':id==4?1:0,'type_id':id==2?60:10});
          final hash=LocalVectors.textHash(title,'测试作者',parts);
          final data=ByteData(8)..setUint64(0,id,Endian.big);
          digest.add(data.buffer.asUint8List());digest.add(hash);
          final values=Int8List(1024);
          values[0]=id==1||id==2?127:id==3?-127:0;
          if(id==4)values[1]=127;
          await vb.insert('vectors',{'id':id,'text_hash':hash,'vector':Uint8List.view(values.buffer)});
        }
        final fp=sha256.convert(digest.toBytes()).toString();
        final meta={'format_version':'1','text_version':'1','model':'bge-m3','dims':'1024','quantization':'int8','complete':'1','poem_count':'4','fingerprint':fp};
        for(final e in meta.entries){await vb.insert('meta',{'key':e.key,'value':e.value});}
      }finally{await vb.close();await db.close();}
      final fp=sha256.convert(digest.toBytes()).toString();
      final verified=await channel.invokeMapMethod<String,dynamic>('verify',{'vector':vector,'corpus':corpus});
      expect(verified?['count'],4);
      expect(verified?['fingerprint'],fp);
      final q=Uint8List(1024)..[0]=127;
      final args={'vector':vector,'query':q,'count':4,'fingerprint':fp,'limit':4};
      final hits=(await channel.invokeListMethod<dynamic>('rank',args))!.cast<Map>();
      expect(hits.map((r)=>r['id']).toList(),[1,2,4,3]);
      expect(hits.map((r)=>r['score']).toList(),[16129,16129,0,-16129]);
      final core=(await channel.invokeListMethod<dynamic>('rank',{...args,'scope':'core','corpus':corpus}))!.cast<Map>();
      expect(core.map((r)=>r['id']).toList(),[4]);
      final poetic=(await channel.invokeListMethod<dynamic>('rank',{...args,'scope':'poetry','corpus':corpus}))!.cast<Map>();
      expect(poetic.map((r)=>r['id']).toList(),[1,4,3]);
      final balanced=(await channel.invokeListMethod<dynamic>('rank',{...args,'scope':'balanced','corpus':corpus,'limit':2}))!.cast<Map>();
      expect(balanced.map((r)=>r['id']).toList(),[1,4]);
      final limited=(await channel.invokeListMethod<dynamic>('rank',{...args,'limit':2}))!.cast<Map>();
      expect(limited.map((r)=>r['id']).toList(),[1,2]);
      await expectLater(channel.invokeListMethod<dynamic>('rank',{...args,'fingerprint':'bad'}),throwsA(isA<PlatformException>()));
      await expectLater(channel.invokeListMethod<dynamic>('rank',{...args,'query':Uint8List(1024)}),throwsA(isA<PlatformException>()));
      // Exercise the real Dart-to-Kotlin-to-SQLite pipeline, not just channels.
      // This fixture must never overwrite installed resources on a real device.
      final cp=File(await UpstreamCorpus.path()),vp=File(await LocalVectors.path());
      final cm=File(cp.path+'.sha256'),vm=File(vp.path+'.verified.json');
      for(final f in [cp,vp,cm,vm]){expect(await f.exists(),isFalse,reason:'Requires clean emulator, never overwrite real resources');}
      try{
        await File(corpus).copy(cp.path);
        await File(vector).copy(vp.path);
        await cm.writeAsString('integration-fixture-only');
        await vm.writeAsString(jsonEncode({'release':UpstreamCorpus.tag,'count':4,'fingerprint':fp,
          'corpusDigest':'integration-fixture-only','corpusSize':await cp.length(),'vectorSize':await vp.length(),
          'corpusModified':(await cp.lastModified()).millisecondsSinceEpoch,'vectorModified':(await vp.lastModified()).millisecondsSinceEpoch}));
        expect(await LocalVectors.ready(),4);
        final phases=<String>[];
        final results=await HybridSearch.search(Int8List.view(q.buffer),'测试作品1',onPhase:phases.add);
        expect(results.vectorCount,4);
        expect(results.keywordWarning,isNull);
        expect(results.keywordCount,1);
        expect(results.rows.first['title'],'测试作品1');
        expect(results.rows.first['retrieval'],'向量 + 关键词');
        expect(results.rows.first['content'],'用于原生接口测试的文本1\n并非真实诗库');
        expect(phases,containsAllInOrder(['Android原生向量扫描','候选作品原文核验','向量候选排序','本地关键词检索','融合排序']));
        expect(results.rankCacheHit,isFalse);
        final natural=await HybridSearch.search(Int8List.view(q.buffer),'一段没有任何原文字词匹配的自然语言描述');
        expect(natural.rankCacheHit,isTrue);
        expect(natural.keywordWarning,isNull);
        expect(natural.keywordCount,0);
        expect(natural.vectorCount,4);
        expect(natural.rows.first['title'],'测试作品1');
        expect(natural.rows.every((r)=>r['retrieval']=='向量'),isTrue);
        final restricted=await HybridSearch.search(Int8List.view(q.buffer),'测试作品2',scope:'core');
        expect(restricted.rankCacheHit,isFalse);
        expect(restricted.keywordCount,0);
        expect(restricted.rows.map((r)=>r['upstream_id']).toList(),[4]);
        // The artificial vector deliberately encodes the expected test order;
        // this tests transport and lookup, not semantic quality.
      }finally{for(final f in [vm,cm,vp,cp]){if(await f.exists())await f.delete();}}
      final edited=await openDatabase(corpus,singleInstance:false);
      try{await edited.update('poems_zh_hans',{'content':'["已修改文本"]'},where:'id=?',whereArgs:[1]);}finally{await edited.close();}
      await expectLater(channel.invokeMapMethod<String,dynamic>('verify',{'vector':vector,'corpus':corpus}),throwsA(isA<PlatformException>()));
    }finally{await dir.delete(recursive:true);}
  },timeout:const Timeout(Duration(minutes:5)));
}

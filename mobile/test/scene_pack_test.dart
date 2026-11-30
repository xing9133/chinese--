import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/scene_pack.dart';
import 'package:poetry_atlas/scenes.dart';
import 'package:poetry_atlas/seed_poems.dart';
import 'package:poetry_atlas/store.dart';

void main(){
  test('bundled pack has 150 topics, 367 excerpts and no empty or thin topics',(){
    final original=SceneCatalog.baseline();
    final pack=applyScenePack(original,File(bundledScenePack).readAsStringSync());
    final catalog=pack.catalog;
    final topics=catalog.groups.expand((g)=>g.scenes).toList();
    expect(catalog.groups.length,15);
    expect(topics.length,150);
    expect(topics.every((s)=>s.ids.map((id)=>[catalog.excerpts[id]!.author,catalog.excerpts[id]!.title].join('|')).toSet().length>=3),isTrue);
    expect(catalog.excerpts.length,367);
    expect(topics.fold<int>(0,(n,s)=>n+s.ids.length),1250);
    expect(topics.every((s)=>s.ids.length>=4&&s.ids.toSet().length==s.ids.length&&s.ids.every(catalog.excerpts.containsKey)),isTrue);
    expect(original.excerpts.length,127);
    final covered=catalog.excerpts.values.where((e)=>seedPoems.any((p)=>p.author==e.author&&p.title==e.title&&PoetryStore.normalized(p.content).contains(PoetryStore.normalized(e.quote))));
    expect(covered.length,287);
  });
  test('legacy v1 remains compatible while Ming-Qing records require verified PD provenance in v2',(){
    final base=SceneCatalog.baseline();
    final topic=base.groups.first.scenes.first.name;
    final legacy={'format':'poetryatlas-scene-pack','version':1,'id':'legacy-pack','records':[],'links':[]};
    expect(()=>applyScenePack(base,jsonEncode(legacy)),returnsNormally);
    final oldMing={...legacy,'records':[{'id':'legacy_ming','dynasty':'明','author':'测试作者','title':'测试作品','quote':'旧版测试摘句','topics':[topic]}]};
    expect(applyScenePack(base,jsonEncode(oldMing)).catalog.excerpts['legacy_ming']!.hasVerifiedProvenance,isFalse);

    final missing={'format':'poetryatlas-scene-pack','version':2,'id':'missing-provenance','records':[
      {'id':'ming_missing','dynasty':'明','author':'测试作者','title':'测试作品','quote':'测试摘句内容','topics':[topic]}
    ],'links':[]};
    expect(()=>applyScenePack(base,jsonEncode(missing)),throwsFormatException);

    final restricted={'format':'poetryatlas-scene-pack','version':2,'id':'restricted-provenance','records':[
      {'id':'qing_restricted','dynasty':'清','author':'测试作者','title':'测试作品','quote':'测试摘句内容','topics':[topic],
       'source_work':'测试总集','source_edition':'测试版本','source_location':'卷一','license':'non-commercial','verification':'two-source-checked'}
    ],'links':[]};
    expect(()=>applyScenePack(base,jsonEncode(restricted)),throwsFormatException);

    final verified={'format':'poetryatlas-scene-pack','version':2,'id':'verified-ming-qing','records':[
      {'id':'ming_verified','dynasty':'明','author':'测试作者','title':'测试作品','quote':'测试摘句内容','topics':[topic],
       'source_work':'测试总集','source_edition':'测试版本','source_location':'卷一','license':'PD','verification':'two-source-checked'}
    ],'links':[]};
    final pack=applyScenePack(base,jsonEncode(verified));
    expect(pack.catalog.excerpts['ming_verified']!.hasVerifiedProvenance,isTrue);
    expect(pack.catalog.excerpts['ming_verified']!.sourceWork,'测试总集');
  });
  test('reject ID collisions, unknown themes and missing references atomically',(){
    final base=SceneCatalog.baseline();
    final raw={'format':'poetryatlas-scene-pack','version':1,'id':'test','records':[],'links':[{'id':'dingfengbo','topics':['unknown']}]};
    expect(()=>applyScenePack(base,jsonEncode(raw)),throwsFormatException);
    expect(()=>applyScenePack(base,jsonEncode({...raw,'links':[{'id':'missing','topics':['人生如梦']}]})),throwsFormatException);
    expect(()=>applyScenePack(base,jsonEncode({...raw,'links':[],'records':[{'id':'dingfengbo','dynasty':'宋','author':'苏轼','title':'定风波','quote':'原文','topics':['人生如梦']}]})),throwsFormatException);
    expect(()=>applyScenePack(base,jsonEncode({...raw,'links':[],'groups':[{'name':'新分类','topics':['空主题']}]})),throwsFormatException);
    expect(()=>applyScenePack(base,jsonEncode({...raw,'links':[],'records':[{'id':'duplicate_quote','dynasty':'宋','author':'苏轼','title':'定风波','quote':'回首向来萧瑟处 归去 也无风雨也无晴','topics':['人生如梦']}]})),throwsFormatException);
    expect(base.excerpts.length,127);
  });
}

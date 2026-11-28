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

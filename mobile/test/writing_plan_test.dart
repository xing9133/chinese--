import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/material_library.dart';
import 'package:poetry_atlas/poetry_transfer.dart';
import 'package:poetry_atlas/writing_plan.dart';
import 'package:poetry_atlas/writing_plan_ai.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late WritingPlanLibrary lib;
  setUpAll(()async{
    final essays=await EssayLibrary.load();
    lib=WritingPlanLibrary(essays,TransferLibrary.fromEssays(essays),MaterialLibrary.fromEssays(essays));
  });
  test('all original pilot topics have writing plans and grounded poems',(){
    for(final topic in lib.essays.topics){
      expect(writingAngles[topic],isNotNull,reason:topic);
      expect(lib.poemMatches(topic),isNotEmpty,reason:topic);
      expect(lib.essayMatches(topic),isNotEmpty,reason:topic);
    }
  });
  test('offline suggestions expose evidence, handle unknown prompts',(){
    final hits=lib.analyze('如何将书本知识转化为实际能力？');
    expect(hits.first.topic,'知行合一');
    expect(hits.first.evidence,contains('书本知识'));
    expect(lib.analyze(''),isEmpty);
    expect(lib.analyze('量子纠缠与半导体'),isEmpty);
  });
  test('joint recommendations use existing exact topic guidance',(){
    const topic='坚持与变通';
    expect(lib.poemMatches(topic).any((p)=>p.card.id=='youshan'),isTrue);
    final materials=lib.materialMatches(topic);
    expect(materials.any((m)=>m.card.id=='gun-yu'),isTrue);
    expect(materials.every((m)=>m.use.topic==topic&&m.card.source.url.startsWith('https://')),isTrue);
    expect(lib.materialMatches('不存在的立意'),isEmpty);
    expect(lib.poemMatches(''),isEmpty);
  });
  test('AI result rejects invented topic, unsupported evidence, duplicates',(){
    const prompt='坚持目标还是改变方法？';
    const raw='{"angles":[{"topic":"不存在","evidence":"坚持目标","claim":"论点","boundary":"边界"},{"topic":"坚持初心","evidence":"原文没有此句","claim":"论点","boundary":"边界"},{"topic":"坚持与变通","evidence":"改变方法","claim":"方法可以修正","boundary":"不等于放弃目标"},{"topic":"坚持与变通","evidence":"坚持目标","claim":"重复","boundary":"边界"}]}';
    final rows=parseWritingAngles(raw,prompt,{'坚持与变通','坚持初心'});
    expect(rows.length,1);
    expect(rows.single.evidence,'改变方法');
    expect(rows.single.topic,'坚持与变通');
    expect(()=>parseWritingAngles('not json',prompt,{}),throwsFormatException);
  });
  test('poetry-person writing examples link to existing source cards',(){
    final linked=transferForms.where((f)=>f.materialId.isNotEmpty);
    expect(linked.length,3);
    final ids=lib.materials!.cards.map((c)=>c.id).toSet();
    expect(linked.every((f)=>ids.contains(f.materialId)),isTrue);
    final ensembleLinks=transferEnsembles.expand((e)=>e.materialIds).toList();
    expect(ensembleLinks.length,10);
    expect(ensembleLinks.every(ids.contains),isTrue);
  });
  test('material validation failure can degrade independently',(){
    final partial=WritingPlanLibrary(lib.essays,lib.poems,null);
    expect(partial.materialMatches('坚持与变通'),isEmpty);
    expect(partial.poemMatches('坚持与变通'),isNotEmpty);
  });
}

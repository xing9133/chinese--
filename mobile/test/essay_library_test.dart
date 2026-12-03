import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/scene_pack.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  final catalog=applyScenePack(SceneCatalog.baseline(),File('assets/scenes_expansion.json').readAsStringSync()).catalog;
  final sources=['assets/essays_pilot.json','assets/essays_rc16_2a.json','assets/essays_rc16_2b.json','assets/essays_rc16_4.json','assets/essays_rc16_5.json','assets/essays_rc16_6.json','assets/essays_rc16_7.json','assets/essays_rc16_8.json','assets/essays_rc16_9.json']
    .map((path)=>jsonDecode(File(path).readAsStringSync()) as Map).toList();
  final combined=Map<String,dynamic>.from(sources.first);
  combined['essays']=sources.expand((s)=>s['essays'] as List).toList();
  final raw=jsonEncode(combined);
  test('pilot contains full original essays, theme-linked exact quotes and complete learning notes',(){
    final lib=EssayLibrary.parse(raw,catalog);
    expect(lib.topics.length,10);
    expect(lib.essays.length,30);
    expect(lib.forTopic('遭遇挫折').map((e)=>e.genre).toSet(),EssayLibrary.genres.toSet());
    expect(lib.forTopic('坚持初心').length,3);
    expect(lib.forTopic('怀才不遇').length,3);
    expect(lib.forTopic('勤奋学习').length,3);
    expect(lib.essays.first.materials.single.kind,'古史传说');
    expect(lib.essays.singleWhere((e)=>e.id=='setback-philosophy-01').materials.single.kind,'历史事例');
    expect(lib.forTopic('责任担当').map((e)=>e.genre).toSet(),EssayLibrary.genres.toSet());
    for(final topic in lib.topics){
      expect(lib.forTopic(topic).map((e)=>e.genre).toSet(),EssayLibrary.genres.toSet());
    }
    for(final e in lib.essays){
      expect(e.hanCount,greaterThan(1000));
      expect(e.refs.length,greaterThanOrEqualTo(2));
      expect(e.structure,isNotEmpty);
      expect(e.transfer,isNotEmpty);
      expect(e.exercise,isNotEmpty);
    }
  });
  test('RC18.4 rewritten essays preserve ids, poem links and source-backed arguments',(){
    final lib=EssayLibrary.parse(raw,catalog);
    final revised=lib.essays.where((e)=>e.topic=='遭遇挫折'||e.topic=='坚持初心').toList();
    expect(revised.length,6);
    expect(revised.every((e)=>e.hanCount>1000),isTrue);
    expect(revised.expand((e)=>e.refs).length,13);
    expect(revised.singleWhere((e)=>e.id=='principle-argument-01').materials.map((m)=>m.name),containsAll(['宋濂求学经历','屠呦呦与青蒿素研究']));
    expect(revised.singleWhere((e)=>e.id=='principle-philosophy-01').materials.single.name,'陶渊明辞彭泽令');
    expect(revised.singleWhere((e)=>e.id=='setback-narrative-01').body,endsWith('小姑娘还想听下一个故事。我翻过一页，继续读了下去。'));
    expect(revised.singleWhere((e)=>e.id=='principle-narrative-01').body,endsWith('听着最后那一点余音自然消失。'));
    expect(lib.essays.expand((e)=>e.materials.map((m)=>m.name)).toSet().length,11);
  });
  test('RC18.4.2 retains six further essays and links existing material provenance',(){
    final lib=EssayLibrary.parse(raw,catalog);
    final revised=lib.essays.where((e)=>e.topic=='怀才不遇'||e.topic=='勤奋学习').toList();
    expect(revised.length,6);
    expect(revised.every((e)=>e.hanCount>1000),isTrue);
    expect(revised.expand((e)=>e.refs).length,14);
    expect(revised.singleWhere((e)=>e.id=='unrecognized-argument-01').materials.map((m)=>m.name),containsAll(['宋濂求学经历','廉颇晚年求用与赵王遣使']));
    expect(revised.singleWhere((e)=>e.id=='study-argument-01').materials.map((m)=>m.name),containsAll(['宋濂求学经历','屠呦呦与青蒿素研究']));
    expect(revised.singleWhere((e)=>e.id=='study-philosophy-01').materials.map((m)=>m.name),containsAll(['宋濂求学经历','徐霞客考察与游记']));
    expect(revised.singleWhere((e)=>e.id=='unrecognized-narrative-01').body,contains('班级阅读活动'));
    expect(revised.singleWhere((e)=>e.id=='study-narrative-01').body,contains('若每种折法多做几座桥'));
    expect(lib.essays.expand((e)=>e.materials.map((m)=>m.name)).toSet().length,11);
  });
  test('RC18.4.3 preserves duty and homeland essays and source links',(){
    final lib=EssayLibrary.parse(raw,catalog);
    final revised=lib.essays.where((e)=>e.topic=='责任担当'||e.topic=='家国情怀').toList();
    expect(revised.length,6);
    expect(revised.every((e)=>e.hanCount>1000),isTrue);
    expect(revised.expand((e)=>e.refs).length,12);
    expect(revised.singleWhere((e)=>e.id=='duty-narrative-01').body,contains('新的署名条'));
    expect(revised.singleWhere((e)=>e.id=='homeland-philosophy-01').materials.single.name,'林觉民《与妻书》');
    expect(lib.essays.expand((e)=>e.materials.map((m)=>m.name)).toSet().length,11);
  });
  test('RC18.4.6 checks all 30 essays and exact quotation punctuation',(){
    final lib=EssayLibrary.parse(raw,catalog);
    expect(lib.essays.map((e)=>e.id).toSet().length,30);
    expect(lib.essays.expand((e)=>e.refs).length,63);
    expect(lib.essays.map((e)=>e.body).toSet().length,30);
    for(final e in lib.essays){
      expect(e.hanCount,greaterThan(1000));
      for(final r in e.refs){expect(e.body,contains(r.source.quote));}
      for(final m in RegExp('“([^”]+)”').allMatches(e.body)){
        expect(e.refs.map((r)=>r.source.quote),contains(m.group(1)));
      }
    }
  });
  test('bundled loader merges the nine offline essay packs',()async{
    final lib=await EssayLibrary.load();
    expect(lib.essays.length,30);
    for(final topic in ['遭遇挫折','坚持初心','怀才不遇','勤奋学习','责任担当','家国情怀','友情','感恩','人生选择','珍惜当下']){
      expect(lib.forTopic(topic).length,3);
    }
  });
  test('rejects short text, unknown citations and invented direct quotes',(){
    Map fixture()=>jsonDecode(raw) as Map;
    final short=fixture();short['essays'][0]['body']='短文';
    expect(()=>EssayLibrary.parse(jsonEncode(short),catalog),throwsFormatException);
    final bad=fixture();bad['essays'][0]['refs'][0]['id']='missing';
    expect(()=>EssayLibrary.parse(jsonEncode(bad),catalog),throwsFormatException);
    final invalid=fixture();invalid['essays'][0]['material_sources'][0]['url']='http://example.com';
    expect(()=>EssayLibrary.parse(jsonEncode(invalid),catalog),throwsFormatException);
    final fabricated=fixture();fabricated['essays'][0]['body']+='“伪造诗句”';
    expect(()=>EssayLibrary.parse(jsonEncode(fabricated),catalog),throwsFormatException);
  });
}

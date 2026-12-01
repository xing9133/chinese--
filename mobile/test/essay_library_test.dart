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

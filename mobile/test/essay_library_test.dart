import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/scene_pack.dart';

void main(){
  final catalog=applyScenePack(SceneCatalog.baseline(),File('assets/scenes_expansion.json').readAsStringSync()).catalog;
  final raw=File('assets/essays_pilot.json').readAsStringSync();
  test('pilot contains full original essays, theme-linked exact quotes and complete learning notes',(){
    final lib=EssayLibrary.parse(raw,catalog);
    expect(lib.topics.length,10);
    expect(lib.essays.length,3);
    expect(lib.forTopic('遭遇挫折').map((e)=>e.genre).toSet(),EssayLibrary.genres.toSet());
    expect(lib.forTopic('坚持初心'),isEmpty);
    expect(lib.essays.first.materials.single.kind,'古史传说');
    expect(lib.essays.last.materials.single.kind,'历史事例');
    for(final e in lib.essays){
      expect(e.hanCount,greaterThan(1000));
      expect(e.refs.length,greaterThanOrEqualTo(2));
      expect(e.structure,isNotEmpty);
      expect(e.transfer,isNotEmpty);
      expect(e.exercise,isNotEmpty);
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

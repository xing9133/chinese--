import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/material_library.dart';
import 'package:poetry_atlas/material_page.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late EssayLibrary essays;
  late MaterialLibrary lib;
  setUpAll(()async{
    essays=await EssayLibrary.load();
    lib=MaterialLibrary.fromEssays(essays);
  });
  test('all source cards inherit essay provenance and have unique guided examples',(){
    expect(lib.cards.length,11);
    expect(lib.cards.map((c)=>c.id).toSet().length,11);
    expect(lib.cards.expand((c)=>c.guide.uses).length,33);
    expect(lib.search(kind:'古史传说').length,1);
    expect(lib.search(kind:'当代事例').single.id,'tu-youyou');
    for(final c in lib.cards){
      expect(c.essays,isNotEmpty);
      expect(c.essays.every((e)=>e.materials.any((m)=>identical(m,c.source))),isTrue);
      expect(c.guide.uses.every((u)=>u.paragraph.length>30),isTrue);
      expect(c.source.url,startsWith('https://'));
    }
  });
  test('search combines text, category and cross-topic filters',(){
    expect(lib.search(query:'廉颇').single.id,'lian-po');
    expect(lib.search(query:'史记 廉颇',kind:'历史事例').single.id,'lian-po');
    expect(lib.search(topic:'坚持初心').map((c)=>c.id),containsAll(['sima-qian','tao-yuan-ming']));
    expect(lib.search(query:'青蒿素',kind:'古史传说'),isEmpty);
    expect(lib.search(query:'不存在的关键词'),isEmpty);
  });
  test('missing provenance is rejected rather than inventing a source',(){
    expect(()=>MaterialLibrary.fromEssays(EssayLibrary(essays.topics,[])),throwsFormatException);
  });
  testWidgets('browse, filter, see detail and open linked essay offline',(tester)async{
    String? opened;
    await tester.pumpWidget(MaterialApp(home:MaterialBrowser(library:lib,openEssay:(_,essay)=>opened=essay.id)));
    await tester.enterText(find.byType(TextField),'廉颇');
    await tester.pumpAndSettle();
    expect(find.text('找到 1 组素材'),findsOneWidget);
    await tester.tap(find.text('廉颇晚年求用与赵王遣使'));
    await tester.pumpAndSettle();
    expect(find.text('素材详解'),findsOneWidget);
    final related=find.text('被看见之前');
    await tester.scrollUntilVisible(related,300,scrollable:find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first);
    await tester.tap(related);
    expect(opened,'unrecognized-philosophy-01');
  });
}

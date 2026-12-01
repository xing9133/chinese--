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
  test('essay provenance is preserved and standalone sources have guidance',(){
    expect(lib.cards.length,27);
    expect(lib.cards.map((c)=>c.id).toSet().length,27);
    expect(lib.cards.expand((c)=>c.guide.uses).length,65);
    expect(lib.search(kind:'古史传说').length,1);
    expect(lib.search(kind:'当代事例').map((c)=>c.id),containsAll(['tu-youyou','blue-led']));
    expect(lib.cards.where((c)=>c.essays.isEmpty).length,16);
    for(final c in lib.cards){
      if(c.essays.isEmpty){expect(c.poems,isNotEmpty);}else{
        expect(c.essays.every((e)=>e.materials.any((m)=>m.name==c.source.name&&m.source==c.source.source&&m.url==c.source.url&&m.kind==c.source.kind&&m.note==c.source.note)),isTrue);
      }
      expect(c.guide.uses.every((u)=>u.paragraph.length>30),isTrue);
      expect(c.source.url,startsWith('https://'));
    }
  });
  test('search combines text, category and cross-topic filters',(){
    expect(lib.search(query:'廉颇').map((c)=>c.id),containsAll(['lian-po','lin-xiang-ru-reconcile']));
    expect(lib.search(query:'史记 廉颇',kind:'历史事例').map((c)=>c.id),containsAll(['lian-po','lin-xiang-ru-reconcile']));
    expect(lib.search(query:'庖丁',kind:'寓言典故').single.id,'pao-ding');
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
    await tester.enterText(find.byType(TextField),'廉颇晚年求用');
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

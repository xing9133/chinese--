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
    expect(lib.cards.length,100);
    expect(lib.cards.map((c)=>c.id).toSet().length,100);
    expect(lib.cards.expand((c)=>c.guide.uses).length,220);
    expect(lib.search(kind:'古史传说').length,1);
    expect(lib.search(kind:'当代事例').map((c)=>c.id),containsAll(['tu-youyou','blue-led']));
    expect(lib.cards.where((c)=>c.essays.isEmpty).length,89);
    for(final c in lib.cards){
      if(c.essays.isEmpty){expect(c.poems,isNotEmpty);}else{
        expect(c.essays.every((e)=>e.materials.any((m)=>m.name==c.source.name&&m.source==c.source.source&&m.url==c.source.url&&m.kind==c.source.kind&&m.note==c.source.note)),isTrue);
      }
      expect(c.guide.uses.every((u)=>u.paragraph.length>30),isTrue);
      expect(c.source.url,startsWith('https://'));
    }
  });
  test('multi-case examples reference real cards and have distinct paragraphs',(){
    expect(lib.syntheses.length,30);
    expect(lib.searchSyntheses(topic:'诚信').map((s)=>s.id),contains('synth-trust'));
    expect(lib.searchSyntheses(query:'陶渊明 沈从文',topic:'人生选择').single.id,'synth-choice');
    expect(lib.searchSyntheses(query:'不存在的组合关键词'),isEmpty);
    final ids=lib.cards.map((c)=>c.id).toSet();
    expect(lib.syntheses.every((s)=>s.materialIds.length>=2&&s.materialIds.length<=3&&s.materialIds.every(ids.contains)&&s.technique.isNotEmpty),isTrue);
    final paragraphs=[...lib.cards.expand((c)=>c.guide.uses.map((u)=>u.paragraph)),...lib.syntheses.map((s)=>s.paragraph)];
    expect(paragraphs.toSet().length,250);
    expect(lib.syntheses.singleWhere((s)=>s.id=='synth-choice').materialIds.length,2);
    final shen=lib.cards.singleWhere((c)=>c.id=='shen-cong-wen-costume');
    expect(shen.guide.uses.first.paragraph,contains('从文字中寻人间烟火'));
  });
  test('search combines text, category and cross-topic filters',(){
    expect(lib.search(query:'廉颇').map((c)=>c.id),containsAll(['lian-po','lin-xiang-ru-reconcile']));
    expect(lib.search(query:'史记 廉颇',kind:'历史事例').map((c)=>c.id),containsAll(['lian-po','lin-xiang-ru-reconcile']));
    expect(lib.search(query:'庖丁',kind:'寓言典故').single.id,'pao-ding');
    expect(lib.search(query:'数学机械化',kind:'当代事例').map((c)=>c.id),contains('wu-wen-jun-method'));
    expect(lib.search(query:'服饰研究',kind:'近现代事例').map((c)=>c.id),contains('shen-cong-wen-costume'));
    expect(lib.search(topic:'传承与创新').map((c)=>c.id),containsAll(['fan-jin-shi-dunhuang','wang-xuan-typesetting','wu-wen-jun-method']));
    expect(lib.search(topic:'坚持初心').map((c)=>c.id),containsAll(['sima-qian','tao-yuan-ming']));
    expect(lib.search(query:'青蒿素',kind:'古史传说'),isEmpty);
    expect(lib.search(query:'不存在的关键词'),isEmpty);
    expect(lib.search(query:'藤壶',kind:'近现代事例').map((c)=>c.id),contains('darwin-barnacles'));
    expect(lib.search(query:'师说',kind:'古代文献').map((c)=>c.id),contains('han-yu-teacher'));
    expect(lib.search(topic:'文化传承').map((c)=>c.id),contains('national-rare-books'));
    expect(lib.search(topic:'尊重生命').map((c)=>c.id),containsAll(['feng-zi-kai-life','goodall-chimp']));
    expect(lib.search(query:'木拱桥',topic:'文化传承').map((c)=>c.id),contains('unesco-wood-bridges'));
    expect(lib.search(topic:'诚信').map((c)=>c.id),containsAll(['ji-bu-promise','shang-yang-promise']));
    expect(lib.search(query:'引力波').map((c)=>c.id),contains('ligo-collaboration'));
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

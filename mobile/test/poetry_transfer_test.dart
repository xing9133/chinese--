import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/poetry_transfer.dart';

void main(){
  final lib=TransferLibrary.fromEssays(const EssayLibrary([],[]));
  test('all guided excerpts match source, contain multiple distinct uses',(){
    expect(lib.cards.length,35);
    expect(lib.cards.expand((c)=>c.guide.uses).length,72);
    expect(lib.cards.map((c)=>c.id).toSet().length,lib.cards.length);
    for(final c in lib.cards){
      expect(c.original,contains(c.source.quote));
      expect(c.guide.uses.length,greaterThanOrEqualTo(2));
      expect(c.guide.uses.map((u)=>u.topic).toSet().length,c.guide.uses.length);
      for(final u in c.guide.uses){
        expect(u.bridge.trim(),isNotEmpty);
        expect(u.example.trim(),isNotEmpty);
        expect(u.caution.trim(),isNotEmpty);
      }
    }
  });
  test('writing forms are linked to the matching poem and topic',(){
    expect(transferForms.length,12);
    expect(transferForms.map((f)=>f.id).toSet().length,12);
    expect(transferForms.map((f)=>f.text).toSet().length,12);
    for(final f in transferForms){
      final c=lib.cards.singleWhere((c)=>c.id==f.poemId);
      expect(c.guide.uses.any((u)=>u.topic==f.topic),isTrue);
      expect(lib.formsFor(f.poemId,f.topic),contains(f));
      expect(f.technique,isNotEmpty);
    }
    for(final k in ['诗词开篇','诗词结尾','诗意化用','诗词人物论证']){
      expect(transferForms.where((f)=>f.kind==k).length,3);
    }
    expect(lib.formsFor('not-found','诚信'),isEmpty);
    expect(lib.search('',topic:'终身学习').map((m)=>m.card.id),containsAll(['guicui','fuchun']));
    expect(lib.search('',topic:'科学精神').map((m)=>m.card.id),contains('moshi'));
  });
  test('all ten original essay topics have curated guides',(){
    expect(lib.topics,containsAll(['遭遇挫折','坚持初心','怀才不遇','勤奋学习','责任担当','家国情怀','友情','感恩','人生选择','珍惜当下']));
  });
  test('prompt matching shows actual term and no fabricated scores',(){
    final m=lib.search('当熟悉的方法失效，如何在坚持中学会变通？');
    expect(m.first.card.id,'youshan');
    expect(m.first.use.topic,'坚持与变通');
    expect(m.first.matched,contains('变通'));
    expect(lib.search('如何学以致用').first.card.id,'dongye');
    expect(lib.search('如何承担自己的职责').first.card.id,'guo');
  });
  test('unmatched and empty query remain empty',(){
    expect(lib.search('量子纠缠和半导体'),isEmpty);
    expect(lib.search('  '),isEmpty);
    expect(lib.search('',topic:'不存在的主题'),isEmpty);
  });
  test('topic filtering and related cards are consistent and deduplicated',(){
    final m=lib.search('',topic:'遭遇挫折');
    expect(m.length,greaterThan(1));
    expect(m.every((x)=>x.use.topic=='遭遇挫折'),isTrue);
    final related=lib.related(m.first.card,'遭遇挫折');
    expect(related.every((x)=>x.card.id!=m.first.card.id),isTrue);
    final mixed=lib.search('逆境中的梦想和信念');
    expect(mixed.map((x)=>x.card.id).toSet().length,mixed.length);
  });
}

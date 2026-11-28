import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/featured_rerank.dart';
import 'package:poetry_atlas/auto_builder.dart';
import 'package:poetry_atlas/poem_editions.dart';

void main(){
  final candidates=<Map<String,Object?>>[
    {'source_id':'a','quote':'床前看月光，疑是地上霜。','score':66},
    {'source_id':'b','quote':'举头望山月，低头思故乡。','score':70},
  ];
  test('rerank retains source and rejects low scores',(){
    final result=FeaturedRerank.validate({'items':[{'index':0,'score':91,'quote':'not a source quote'},{'index':1,'score':74}]},candidates);
    expect(result.length,1);
    expect(result.single['source_id'],'a');
    expect(result.single['quote'],candidates.first['quote']);
    expect(result.single['score'],91);
    expect(candidates.first['score'],66);
  });
  test('reject duplicate, unknown, noninteger or out-of-range response fields',(){
    for(final items in [
      [{'index':0,'score':90},{'index':0,'score':80}],
      [{'index':2,'score':90}],
      [{'index':0,'score':101}],
      [{'index':0,'score':90.5}],
    ]){
      expect(()=>FeaturedRerank.validate({'items':items},candidates),throwsFormatException);
    }
    expect(FeaturedRerank.validate({'items':[]},candidates),isEmpty);
  });
  test('edition queries match both attested versions of Jing Ye Si',(){
    for(final q in ['床前明月光','床前看月光','举头望山月','举头望明月']){
      final editions=PoemEdition.matchingQuery(q);
      expect(editions.any((e)=>e.title=='静夜思'&&e.author=='李白'),isTrue);
    }
    expect(PoemEdition.matchingQuery('明月'),isEmpty);
  });
  test('work identity ignores outer whitespace but preserves author',(){
    expect(AutoBuilder.workIdentity('李白 ',' 静夜思'),AutoBuilder.workIdentity('李白','静夜思'));
    expect(AutoBuilder.workIdentity('李白','静夜思'),isNot(AutoBuilder.workIdentity('杜甫','静夜思')));
  });
}

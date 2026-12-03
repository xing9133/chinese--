import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/language_training.dart';
import 'package:poetry_atlas/writing_progress.dart';

StudyEssay essay(String id,String topic)=>StudyEssay(id:id,topic:topic,genre:'议论性散文',title:id,body:'正文',thesis:'立意',refs:[],structure:[],transfer:[],exercise:'练习',materials:[]);
void main(){
  final essays=EssayLibrary(['友情','成长'],[essay('a','友情'),essay('b','成长')]);
  const lessons=[
    LanguageLesson('lang-a','开篇训练','A','成长','示例','技巧','任务',['一','二']),
    LanguageLesson('lang-b','开篇训练','B','友情','示例','技巧','任务',['一','二']),
    LanguageLesson('lang-c','结尾训练','C','成长','示例','技巧','任务',['一','二']),
    LanguageLesson('lang-d','修改训练','D','友情','示例','技巧','任务',['一','二']),
  ];
  WritingProgress build(List<Map<String,Object?>> study,{List<Map<String,Object?>> revisions=const []})=>WritingProgress(essays:essays,lessons:lessons,study:study,revisions:revisions,materialIds:{'m1'});
  test('empty records have valid ratios and diverse recommendations',(){
    final p=build([]);
    expect(p.bookmarks,0);
    expect(p.practicedCount,0);
    expect(p.categories.every((c)=>c.ratio==0),isTrue);
    expect(p.recommendations.map((l)=>l.category).toSet().length,3);
  });
  test('deduplicates valid targets and counts revisions separately',(){
    final p=build([
      {'kind':'progress','target':'a'},{'kind':'progress','target':'a'},{'kind':'progress','target':'missing'},
      {'kind':'material','target':'m1'},{'kind':'material','target':'missing'},
      {'kind':'practice','target':'lang-a'},{'kind':'practice','target':'lang-a'},
      {'kind':'practice','target':'lang-removed'},
    ],revisions:[{'draft_id':'x','review':'{}','plan':'提纲'},{'draft_id':'x','review':'','plan':''}]);
    expect(p.bookmarks,1);
    expect(p.savedMaterials,1);
    expect(p.practicedCount,1);
    expect(p.draftCount,1);
    expect(p.versionCount,2);
    expect(p.reviewedVersions,1);
    expect(p.plannedVersions,1);
    expect(p.recommendations.any((l)=>l.id=='lang-a'),isFalse);
  });
  test('recent topic breaks category ties and all saved means no recommendations',(){
    final p=build([{'kind':'progress','target':'a'}]);
    expect(p.recommendations.first.id,'lang-b');
    final done=build([for(final l in lessons){'kind':'practice','target':l.id}]);
    expect(done.recommendations,isEmpty);
  });
}

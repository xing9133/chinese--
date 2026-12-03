import 'essay_library.dart';
import 'language_training.dart';

/// Counts saved learning activity, not reading completion or writing ability.
class CategoryProgress {
  const CategoryProgress(this.category,this.saved,this.total);
  final String category;
  final int saved,total;
  double get ratio=>total==0?0.0:saved/total;
}

class WritingProgress {
  WritingProgress({required EssayLibrary essays,required List<LanguageLesson> lessons,
    required List<Map<String,Object?>> study,required List<Map<String,Object?>> revisions,
    required Set<String> materialIds}){
    final essayIds=essays.essays.map((e)=>e.id).toSet();
    final lessonIds=lessons.map((l)=>l.id).toSet();
    Set<String> targets(String kind,Set<String> allowed)=>study
      .where((r)=>r['kind']==kind&&allowed.contains(r['target']))
      .map((r)=>r['target'] as String).toSet();
    bookmarks=targets('progress',essayIds).length;
    essayTotal=essayIds.length;
    savedMaterials=targets('material',materialIds).length;
    savedEssays=targets('essay',essayIds).length;
    final practiced=targets('practice',lessonIds);
    practicedCount=practiced.length;
    lessonTotal=lessonIds.length;
    excerptCount=study.where((r)=>r['kind']=='excerpt').length;
    draftCount=revisions.map((r)=>r['draft_id']).whereType<String>().toSet().length;
    versionCount=revisions.length;
    reviewedVersions=revisions.where((r)=>r['review'] is String&&(r['review'] as String).isNotEmpty).length;
    plannedVersions=revisions.where((r)=>r['plan'] is String&&(r['plan'] as String).isNotEmpty).length;
    categories=List.unmodifiable([
      for(final c in languageCategories)CategoryProgress(c,
        lessons.where((l)=>l.category==c&&practiced.contains(l.id)).length,
        lessons.where((l)=>l.category==c).length),
    ]);
    final ranked=categories.where((c)=>c.saved<c.total).toList()
      ..sort((a,b){final n=a.ratio.compareTo(b.ratio);return n!=0?n:languageCategories.indexOf(a.category).compareTo(languageCategories.indexOf(b.category));});
    final recentTopics=<String>{};
    for(final row in study.take(30)){
      if(row['kind']!='progress'&&row['kind']!='essay'&&row['kind']!='practice')continue;
      for(final e in essays.essays){if(e.id==row['target'])recentTopics.add(e.topic);}
      for(final l in lessons){if(l.id==row['target'])recentTopics.add(l.topic);}
    }
    final next=<LanguageLesson>[];
    // One unfinished lesson per least-covered category; recent topics break ties within that category.
    for(final c in ranked){
      final candidates=lessons.where((l)=>l.category==c.category&&!practiced.contains(l.id)).toList();
      if(candidates.isEmpty)continue;
      final related=candidates.where((l)=>recentTopics.contains(l.topic));
      next.add(related.isEmpty?candidates.first:related.first);
      if(next.length==3)break;
    }
    recommendations=List.unmodifiable(next);
  }
  late final int bookmarks,essayTotal,savedMaterials,savedEssays,practicedCount,lessonTotal,
    excerptCount,draftCount,versionCount,reviewedVersions,plannedVersions;
  late final List<CategoryProgress> categories;
  late final List<LanguageLesson> recommendations;
}

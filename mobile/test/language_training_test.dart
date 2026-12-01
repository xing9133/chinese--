import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/language_training.dart';
import 'package:poetry_atlas/writing_study.dart';
import 'package:poetry_atlas/backup.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late LanguageLibrary library;
  setUpAll(()async{library=LanguageLibrary(await EssayLibrary.load());});
  test('all lesson ids, categories, source links and prompts are valid',(){
    library.validate();
    expect(library.lessons.length,204);
    for(final c in languageCategories){
      expect(library.search('',category:c).length,c=='范文细读'?30:29);
    }
    expect(library.search('陆游',category:'诗词融入').length,greaterThanOrEqualTo(2));
    expect(library.search('',category:'范文细读').map((l)=>l.essayId).toSet(),library.essays.essays.map((e)=>e.id).toSet());
    expect(library.search('量子纠缠'),isEmpty);
    expect(library.search('',category:'诗词融入').every((l)=>l.poem!=null),isTrue);
    expect(library.lessons.map((l)=>l.topic).toSet().length,40);
  });
  test('close reading uses actual essay text, not copied content',(){
    for(final l in library.search('',category:'范文细读')){
      final essay=library.essayFor(l)!;
      expect(essay.body.split('\n\n'),contains(library.exampleFor(l)));
      expect(l.example,isEmpty);
    }
  });
  test('revision lessons have a distinct before and after',(){
    for(final l in library.search('',category:'修改训练')){
      expect(l.before,isNotEmpty);
      expect(l.before,isNot(l.example));
    }
  });
  test('practice and favorite records use stable independent IDs and backup',(){
    const id='lang-open-scene',time='2026-01-01T00:00:00Z';
    Map<String,Object?> row(String kind,String content)=>{'id':writingId(kind,id,content),'kind':kind,'target':id,'title':'练习','content':content,'note':'','updated_at':time};
    final practice=row('practice','我的仿写');
    expect(validateWritingRow(practice)['id'],practice['id']);
    expect(writingId('practice',id,'修改'),practice['id']);
    expect(row('language','')['id'],isNot(practice['id']));
    expect(()=>validateWritingRow(row('practice','')),throwsFormatException);
    expect(()=>validateWritingRow(row('practice',List.filled(3001,'字').join())),throwsFormatException);
    final backup=<String,Object?>{'format':'poetryatlas-personal','version':1,for(final t in backupColumns.keys)t:[]};
    backup['writing_study']=[practice,row('language','')];
    expect(parsePersonal(utf8.encode(jsonEncode(backup)))['writing_study']!.length,2);
  });
}

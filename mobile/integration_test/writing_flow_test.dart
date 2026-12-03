import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:poetry_atlas/store.dart';
import 'package:poetry_atlas/writing_drafts.dart';
import 'package:poetry_atlas/writing_study.dart';
import 'package:poetry_atlas/backup.dart';
import 'package:poetry_atlas/essay_library.dart';
import 'package:poetry_atlas/essay_page.dart';
import 'package:poetry_atlas/writing_draft_page.dart';

Future<Database> fixture(String path)async{
  final db=await openDatabase(path,singleInstance:false);
  await db.execute('CREATE TABLE source(id TEXT PRIMARY KEY,title TEXT,author TEXT,dynasty TEXT,content TEXT)');
  await db.execute('CREATE TABLE favorites(id TEXT PRIMARY KEY,note TEXT,saved_at TEXT)');
  await PoetryStore.createNotesTable(db);
  await PoetryStore.createJournalTable(db);
  await WritingStudyStore.create(db);
  return db;
}
void main(){
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('RC18.6 writing migration, backup round trip and editor workflow',(tester)async{
    final dir=await Directory.systemTemp.createTemp('writing-rc186-');
    Database? oldDb,newDb;
    try{
      final old=await fixture(p.join(dir.path,'old.db'));oldDb=old;
      await old.execute('CREATE TABLE writing_revisions(id TEXT PRIMARY KEY,draft_id TEXT NOT NULL,title TEXT NOT NULL,prompt TEXT NOT NULL,body TEXT NOT NULL,created_at TEXT NOT NULL,review TEXT NOT NULL,review_model TEXT NOT NULL)');
      const draft='0123456789abcdef0123456789abcdef',title='旧作文',prompt='坚持与变通',body='坚持需要审视方法。',time='2026-01-01T00:00:00.000Z';
      final legacyId=revisionId(draft,title,prompt,body,time);
      await old.insert('writing_revisions',{'id':legacyId,'draft_id':draft,'title':title,'prompt':prompt,'body':body,'created_at':time,'review':'','review_model':''});
      await DraftStore.create(old);await DraftStore.create(old);
      final drafts=DraftStore(old);
      expect((await drafts.rows()).single['plan'],'');
      expect((await drafts.rows()).single['id'],legacyId);
      final saved=await drafts.save(draft,title,prompt,body,plan:'中心论点：审视方法');
      expect(saved['id'],isNot(legacyId));
      expect((await drafts.save(draft,title,prompt,body,plan:'中心论点：审视方法'))['id'],saved['id']);
      await WritingStudyStore(old).save('practice','lang-open-scene','开篇练习',content:'练习正文');
      final bytes=await exportPersonal(PoetryStore(old));
      final file=File(p.join(dir.path,'backup.json'));await file.writeAsBytes(bytes);
      final fresh=await fixture(p.join(dir.path,'new.db'));newDb=fresh;
      await DraftStore.create(fresh);
      final counts=await restorePersonal(PoetryStore(fresh),file.path);
      expect(counts['writing_revisions'],2);
      expect(counts['writing_study'],1);
      expect((await restorePersonal(PoetryStore(fresh),file.path))['writing_revisions'],0);
      expect((await DraftStore(fresh).rows()).map((r)=>r['plan']),contains('中心论点：审视方法'));
      final altered=jsonDecode(utf8.decode(bytes)) as Map;
      (altered['writing_revisions'] as List).firstWhere((r)=>r['plan']!='')['plan']='被篡改';
      expect(()=>parsePersonal(utf8.encode(jsonEncode(altered))),throwsFormatException);
      await tester.pumpWidget(MaterialApp(home:EssayPage(store:PoetryStore(fresh))));
      await tester.pumpAndSettle();
      expect(find.text('高考作文学习工作台'),findsOneWidget);
      expect((await EssayLibrary.load()).essays.length,30);
      await tester.pumpWidget(MaterialApp(home:DraftEditor(store:PoetryStore(fresh),initial:saved)));
      await tester.pumpAndSettle();
      expect(find.text('本次写作提纲与选用素材'),findsOneWidget);
      await tester.tap(find.text('本次写作提纲与选用素材'));
      await tester.pumpAndSettle();
      expect(find.text('中心论点：审视方法'),findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }finally{
      await oldDb?.close();await newDb?.close();await dir.delete(recursive:true);
    }
  },timeout:const Timeout(Duration(minutes:5)));
}

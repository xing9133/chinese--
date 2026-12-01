import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'seed_poems.dart';
import 'upstream_corpus.dart';
import 'poem_editions.dart';
import 'writing_study.dart';
import 'writing_drafts.dart';

class PoetryStore {
  PoetryStore(this.db);
  final Database db;

  static Future<PoetryStore> open() async {
    final db = await openDatabase(p.join(await getDatabasesPath(), 'poetryatlas.db'),
      version: 5,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 4) await createJournalTable(db);
        if (oldVersion < 3) await createNotesTable(db);
        if (oldVersion < 2) await db.execute('CREATE TABLE daily_poem(day TEXT PRIMARY KEY, id TEXT NOT NULL REFERENCES source(id))');
        if (oldVersion < 5) {
          final columns=(await db.rawQuery('PRAGMA table_info(excerpt_favorites)')).map((r)=>r['name'] as String).toSet();
          for(final column in ['source_work','source_edition','source_location','source_url','license','verification']){
            if(!columns.contains(column))await db.execute('ALTER TABLE excerpt_favorites ADD COLUMN $column TEXT');
          }
        }
      },
      onCreate: (db, version) async {
        await db.execute('CREATE TABLE source(id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL, dynasty TEXT NOT NULL, content TEXT NOT NULL)');
        await db.execute('CREATE TABLE daily_poem(day TEXT PRIMARY KEY, id TEXT NOT NULL REFERENCES source(id))');
        await db.execute('CREATE INDEX source_title_author ON source(title,author)');
        await createNotesTable(db);
        await createJournalTable(db);
        await db.execute('CREATE TABLE favorites(id TEXT PRIMARY KEY REFERENCES source(id), note TEXT NOT NULL DEFAULT \'\', saved_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)');
      });
    await db.execute('CREATE INDEX IF NOT EXISTS source_author_title ON source(author,title)');
    await WritingStudyStore.create(db);
    await DraftStore.create(db);
    final store=PoetryStore(db);
    await store.installSeed();
    return store;
  }

  Future<void> installSeed()async{
    await db.transaction((txn)async{
      final batch=txn.batch();
      for(final poem in seedPoems){
        batch.insert('source',poem.row,conflictAlgorithm:ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult:true);
    });
  }
  Future<Map<String,Object?>?> curatedFull(String author,String title,String quote)async{
    final needle=normalized(quote);
    if(needle.runes.length<4||needle.runes.length>200||author.isEmpty)return null;
    final matching=seedPoems.where((p)=>p.author==author&&p.title==title&&normalized(p.content).contains(needle)).toList();
    if(matching.length!=1)return null;
    final rows=await db.query('source',where:'id=?',whereArgs:[matching.single.id],limit:1);
    if(rows.isEmpty)return null;
    final row=rows.single;
    return row['author']==author&&row['title']==title&&normalized(row['content'] as String).contains(needle)?row:null;
  }

  static Future<void> createJournalTable(Database db) async {
    await db.execute('CREATE TABLE IF NOT EXISTS journal(id INTEGER PRIMARY KEY, day TEXT NOT NULL, title TEXT NOT NULL, body TEXT NOT NULL, poem_title TEXT NOT NULL, author TEXT NOT NULL, dynasty TEXT NOT NULL, quote TEXT NOT NULL, scope TEXT NOT NULL, updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)');
    await db.execute('CREATE INDEX IF NOT EXISTS journal_day ON journal(day DESC,id DESC)');
  }
  Future<int> saveJournal({int? id,required String day,required String title,required String body,Map<String,Object?>? poem}) async {
    final parsed=DateTime.tryParse(day);
    if(parsed==null||parsed.toIso8601String().substring(0,10)!=day||title.length>120||body.length>10000)throw const FormatException('日期或长度无效');
    if(title.trim().isEmpty&&body.trim().isEmpty&&poem==null)throw const FormatException('日记不能为空');
    final row=<String,Object?>{'day':day,'title':title.trim(),'body':body,
      'poem_title':poem?['title']??'','author':poem?['author']??'','dynasty':poem?['dynasty']??'',
      'quote':poem?['content']??'','scope':poem?['scope']??'','updated_at':DateTime.now().toUtc().toIso8601String()};
    if(id==null)return db.insert('journal',row);
    if(await db.update('journal',row,where:'id=?',whereArgs:[id])!=1)throw StateError('日记不存在');
    return id;
  }
  Future<void> deleteJournal(int id)async{await db.delete('journal',where:'id=?',whereArgs:[id]);}
  Future<List<Map<String,Object?>>> journal({int offset=0})=>db.query('journal',orderBy:'day DESC,id DESC',limit:50,offset:offset);
  Future<List<Map<String,Object?>>> literaryAuthors()=>db.rawQuery("""
    SELECT author, COUNT(*) AS n FROM (
      SELECT s.author,s.title FROM favorites f JOIN source s ON s.id=f.id
      UNION SELECT author,title FROM excerpt_favorites
    ) WHERE author<>'' GROUP BY author ORDER BY n DESC,author LIMIT 10
  """);
  Future<int> journalCount()async=>Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM journal'))??0;
  Future<int> favoriteCount()async=>Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM favorites'))??0;

  static Future<void> createNotesTable(Database db) async {
    await db.execute('CREATE TABLE IF NOT EXISTS ai_notes(seq INTEGER PRIMARY KEY, cache_key TEXT NOT NULL, payload TEXT NOT NULL, model TEXT NOT NULL, usage TEXT NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)');
    await db.execute('CREATE INDEX IF NOT EXISTS ai_notes_key ON ai_notes(cache_key,seq DESC)');
    await db.execute('CREATE TABLE IF NOT EXISTS excerpt_favorites(id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL, dynasty TEXT NOT NULL, quote TEXT NOT NULL, source_work TEXT, source_edition TEXT, source_location TEXT, source_url TEXT, license TEXT, verification TEXT, saved_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)');
  }
  Future<Map<String,Object?>?> notes(String key) async {
    final rows=await db.query('ai_notes',where:'cache_key=?',whereArgs:[key],orderBy:'seq DESC',limit:1);
    return rows.isEmpty?null:rows.first;
  }
  Future<void> saveNotes(String key,Map<String,dynamic> payload,String model,Map<String,int> usage) async {
    await db.insert('ai_notes',{'cache_key':key,'payload':jsonEncode(payload),'model':model,'usage':jsonEncode(usage)});
  }
  Future<void> saveExcerpt(String id,String title,String author,String dynasty,String quote,{
    String? sourceWork,String? sourceEdition,String? sourceLocation,String? sourceUrl,String? license,String? verification,
  }) async {
    await db.insert('excerpt_favorites',{
      'id':id,'title':title,'author':author,'dynasty':dynasty,'quote':quote,
      'source_work':sourceWork,'source_edition':sourceEdition,'source_location':sourceLocation,
      'source_url':sourceUrl,'license':license,'verification':verification,
    },conflictAlgorithm:ConflictAlgorithm.replace);
  }
  Future<void> removeExcerpt(String id) async {
    await db.delete('excerpt_favorites',where:'id=?',whereArgs:[id]);
  }
  Future<List<Map<String,Object?>>> excerpts() => db.query('excerpt_favorites',orderBy:'saved_at DESC,id');

  static String normalized(String text)=>text.replaceAll(RegExp(r'[\s\p{P}]',unicode:true),'');
  Future<Map<String,Object?>?> findExcerpt(String author,String excerpt,{String? title}) async {
    final needle=normalized(excerpt);
    if(needle.runes.length<4||needle.runes.length>200||author.isEmpty)return null;
    final rows=await db.query('source',where:title==null?'author=?':'author=? AND title=?',whereArgs:title==null?[author]:[author,title]);
    final matches=rows.where((r)=>normalized(r['content'] as String).contains(needle)).take(2).toList();
    if(matches.length==1)return matches.first;
    if(matches.length>1)return null;
    if(title!=null){
      final edition=PoemEdition.verifiedModern(author,title,excerpt);
      if(edition!=null){await rememberPoem(edition);return edition;}
    }
    final upstream=await UpstreamCorpus.open();
    if(upstream==null)return null;
    try{
      final match=await UpstreamCorpus.findExcerpt(upstream,author,needle,title:title);
      if(match!=null)await rememberPoem(match);
      return match;
    }finally{await upstream.close();}
  }

  // Keep only snapshots actually used by personal features or recommendations.
  Future<void> rememberPoem(Map<String,Object?> row) async {
    final fields=<String,Object?>{for(final k in ['id','title','author','dynasty','content'])k:row[k]};
    if(fields.values.any((v)=>v is! String))throw const FormatException('原文字段无效');
    await db.insert('source',fields,conflictAlgorithm:ConflictAlgorithm.ignore);
  }
  Future<int?> upstreamCount()async{
    final upstream=await UpstreamCorpus.open();
    if(upstream==null)return null;
    try{return Sqflite.firstIntValue(await upstream.rawQuery('SELECT COUNT(*) FROM poems_zh_hans'));}
    finally{await upstream.close();}
  }
  Future<List<Map<String,Object?>>> browseUpstream({String query='',bool traditional=false,int offset=0,int limit=50})async{
    final upstream=await UpstreamCorpus.open();
    if(upstream==null)return browse(query:query,offset:offset,limit:limit);
    try{return await UpstreamCorpus.browse(upstream,query:query,traditional:traditional,offset:offset,limit:limit);}
    finally{await upstream.close();}
  }
  Future<int> count() async => Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM source')) ?? 0;

  Future<int> importJsonl(String path) async {
    final before = await count();
    await db.transaction((txn) async {
      var batch = txn.batch();
      var n = 0;
      await for (final line in File(path).openRead().transform(utf8.decoder).transform(const LineSplitter())) {
        if (line.trim().isEmpty) continue;
        if (line.length > 1000000) throw const FormatException('记录过长');
        final raw = jsonDecode(line);
        if (raw is! Map<String, dynamic>) throw const FormatException('无效诗词记录');
        final row = <String, Object?>{};
        for (final k in ['id','title','author','dynasty','content']) {
          final v = raw[k];
          if (v is! String) throw FormatException('无效字段: $k');
          row[k] = v;
        }
        if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(row['id'] as String) ||
            (row['content'] as String).trim().isEmpty) {
          throw const FormatException('无效诗词ID或空原文');
        }
        batch.insert('source', row, conflictAlgorithm: ConflictAlgorithm.ignore);
        n++;
        if (n % 500 == 0) {
          await batch.commit(noResult: true);
          batch = txn.batch();
        }
      }
      await batch.commit(noResult: true);
    });
    return (await count()) - before;
  }

  Future<List<Map<String,Object?>>> browse({String query='', int offset=0, int limit=50}) async {
    final q = query.trim();
    if (q.length > 300 || offset < 0 || limit < 1 || limit > 100) {
      throw const FormatException('无效搜索条件');
    }
    if(q.isEmpty)return db.query('source',orderBy:'title,author,id',limit:limit,offset:offset);
    final aliases=PoemEdition.matchingQuery(q);
    final aliasClause=aliases.isEmpty?'':' OR '+List.filled(aliases.length,'(author=? AND title=?)').join(' OR ');
    return db.rawQuery('SELECT * FROM source WHERE (instr(title,?)>0 OR instr(author,?)>0 OR instr(content,?)>0 OR instr(dynasty,?)>0$aliasClause) ORDER BY (CASE WHEN title=? THEN 100 ELSE 0 END + CASE WHEN instr(title,?)>0 THEN 25 ELSE 0 END + CASE WHEN author=? THEN 20 ELSE 0 END + CASE WHEN instr(content,?)>0 THEN 10 ELSE 0 END) DESC,title,author,id LIMIT ? OFFSET ?',[q,q,q,q,for(final e in aliases)...[e.author,e.title],q,q,q,q,limit,offset]);
  }

  Future<Map<String,Object?>?> daily() async {
    final now = DateTime.now();
    final day = DateTime.utc(now.year,now.month,now.day);
    final key=day.toIso8601String().substring(0,10);
    return db.transaction((txn) async {
      final existing=await txn.rawQuery('SELECT s.* FROM source s JOIN daily_poem d ON d.id=s.id WHERE d.day=?',[key]);
      if(existing.isNotEmpty)return existing.first;
      final n=Sqflite.firstIntValue(await txn.rawQuery('SELECT COUNT(*) FROM source'))??0;
      if(n==0)return null;
      final offset=(day.difference(DateTime.utc(2000)).inDays*7919)%n;
      final rows=await txn.query('source',orderBy:'id',limit:1,offset:offset);
      if(rows.isEmpty)return null;
      await txn.insert('daily_poem',{'day':key,'id':rows.first['id']});
      return rows.first;
    });
  }

  Future<void> favorite(String id) async {
    await db.insert('favorites',{'id':id},conflictAlgorithm:ConflictAlgorithm.ignore);
  }
  Future<void> removeFavorite(String id) async {
    await db.delete('favorites',where:'id=?',whereArgs:[id]);
  }
  Future<bool> isFavorite(String id) async =>
      (await db.query('favorites',columns:['id'],where:'id=?',whereArgs:[id],limit:1)).isNotEmpty;
  Future<void> saveNote(String id,String note) async {
    if (note.length>2000) throw const FormatException('笔记过长');
    await db.update('favorites',{'note':note},where:'id=?',whereArgs:[id]);
  }
  Future<List<Map<String,Object?>>> favorites({int offset=0}) =>
      db.rawQuery('SELECT s.*,f.note FROM favorites f JOIN source s ON s.id=f.id ORDER BY f.saved_at DESC,s.id LIMIT 50 OFFSET ?', [offset]);
}

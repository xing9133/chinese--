import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class PoetryStore {
  PoetryStore(this.db);
  final Database db;

  static Future<PoetryStore> open() async {
    final db = await openDatabase(p.join(await getDatabasesPath(), 'poetryatlas.db'),
      version: 2,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await db.execute('CREATE TABLE daily_poem(day TEXT PRIMARY KEY, id TEXT NOT NULL REFERENCES source(id))');
      },
      onCreate: (db, version) async {
        await db.execute('CREATE TABLE source(id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL, dynasty TEXT NOT NULL, content TEXT NOT NULL)');
        await db.execute('CREATE TABLE daily_poem(day TEXT PRIMARY KEY, id TEXT NOT NULL REFERENCES source(id))');
        await db.execute('CREATE INDEX source_title_author ON source(title,author)');
        await db.execute('CREATE TABLE favorites(id TEXT PRIMARY KEY REFERENCES source(id), note TEXT NOT NULL DEFAULT \'\', saved_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)');
      });
    return PoetryStore(db);
  }

  static String normalized(String text)=>text.replaceAll(RegExp(r'[\s\p{P}]',unicode:true),'');
  Future<Map<String,Object?>?> findExcerpt(String author,String excerpt,{String? title}) async {
    final needle=normalized(excerpt);
    if(needle.runes.length<4||needle.runes.length>200||author.isEmpty)return null;
    final rows=await db.query('source',where:title==null?'author=?':'author=? AND title=?',whereArgs:title==null?[author]:[author,title]);
    final matches=rows.where((r)=>normalized(r['content'] as String).contains(needle)).take(2).toList();
    return matches.length==1?matches.first:null;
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
    return db.query('source',
      where: q.isEmpty ? null : 'instr(title,?)>0 OR instr(author,?)>0 OR instr(content,?)>0 OR instr(dynasty,?)>0',
      whereArgs: q.isEmpty ? null : [q,q,q,q],
      orderBy: 'title,author,id', limit: limit, offset: offset);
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

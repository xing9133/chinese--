import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/seed_poems.dart';
import 'package:poetry_atlas/scenes.dart';
import 'package:poetry_atlas/store.dart';
import 'package:poetry_atlas/backup.dart';

void main(){
  test('bundled complete works have stable unique IDs and match curated excerpts',(){
    expect(seedPoems.length,172);
    expect(seedPoems.map((p)=>p.id).toSet().length,172);
    final covered=classics.values.where((e)=>seedPoems.any((p)=>p.author==e.author&&p.title==e.title&&PoetryStore.normalized(p.content).contains(PoetryStore.normalized(e.quote))));
    expect(covered.length,greaterThanOrEqualTo(60));
    expect(seedPoems.first.content,contains('床前明月光'));
  });
  test('backup parses known fields only and rejects wrong versions',(){
    final fixture=<String,dynamic>{'format':'poetryatlas-personal','version':1,for(final t in backupColumns.keys)t:<dynamic>[], 'apiKey':'not imported'};
    final parsed=parsePersonal(utf8.encode(jsonEncode(fixture)));
    expect(parsed.keys.toSet(),backupColumns.keys.toSet());
    expect(parsed.containsKey('apiKey'),isFalse);
    final old={'id':'e','title':'题','author':'作者','dynasty':'清','quote':'摘句','saved_at':'2026-01-01'};
    final restored=parsePersonal(utf8.encode(jsonEncode({...fixture,'excerpt_favorites':[old]})));
    expect(restored['excerpt_favorites']!.single['source_work'],isNull);
    final withSource=parsePersonal(utf8.encode(jsonEncode({...fixture,'excerpt_favorites':[{...old,'source_work':'底本'}]})));
    expect(withSource['excerpt_favorites']!.single['source_work'],'底本');
    expect(()=>parsePersonal(utf8.encode(jsonEncode({...fixture,'version':2}))),throwsFormatException);
    expect(()=>parsePersonal(utf8.encode(jsonEncode({...fixture,'source':[{'id':'bad'}]}))),throwsFormatException);
  });
}

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/anthology.dart';
void main(){
  test('upstream anthology has expected number of source records and fingerprints',(){
    final works=anthologyAssets.expand((p)=>parseAnthology(File(p).readAsStringSync())).toList();
    expect(works.length,425);
    expect(works.map((w)=>w.poem.id).toSet().length,424);
    expect(works.where((w)=>w.tags.contains('唐诗三百首')).length,363);
    expect(works.where((w)=>w.tags.contains('水墨唐诗')).length,172);
  });
  test('bad anthology format is rejected',(){
    expect(()=>parseAnthology('{}'),throwsFormatException);
  });
}

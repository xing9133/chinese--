import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/writing_study.dart';
import 'package:poetry_atlas/backup.dart';

void main(){
  Map<String,Object?> row(String kind,{String content='',String note=''})=>{'id':writingId(kind,'essay-1',content),'kind':kind,'target':'essay-1','title':'示例','content':content,'note':note,'updated_at':'2026-12-01T00:00:00Z'};
  test('stable IDs preserve excerpts independently of note updates',(){
    expect(writingId('excerpt','essay-1','甲'),isNot(writingId('excerpt','essay-1','乙')));
    expect(writingId('essay','essay-1'),isNot(writingId('note','essay-1')));
    expect(validateWritingRow(row('excerpt',content:'原文',note:'想法'))['content'],'原文');
    expect(validateWritingRow(row('progress',content:'3'))['content'],'3');
    expect(validateWritingRow(row('material'))['kind'],'material');
  });
  test('rejects invalid progress, empty notes and forged keys',(){
    expect(()=>validateWritingRow(row('progress',content:'-1')),throwsFormatException);
    expect(()=>validateWritingRow(row('note')),throwsFormatException);
    expect(()=>validateWritingRow({...row('essay'),'id':'bad'}),throwsFormatException);
  });
  test('old backup remains compatible and new writing entries round trip',(){
    final old={'format':'poetryatlas-personal','version':1,for(final t in backupColumns.keys.where((t)=>t!='writing_study'))t:<dynamic>[]};
    expect(parsePersonal(utf8.encode(jsonEncode(old)))['writing_study'],isEmpty);
    final entries=[row('essay'),row('material'),row('excerpt',content:'原句',note:'阅读心得'),row('progress',content:'2'),row('note',note:'自己的立意')];
    final restored=parsePersonal(utf8.encode(jsonEncode({...old,'writing_study':entries})));
    expect(restored['writing_study'],entries);
    expect(()=>parsePersonal(utf8.encode(jsonEncode({...old,'writing_study':[row('progress',content:'99999')]}))),throwsFormatException);
  });
}

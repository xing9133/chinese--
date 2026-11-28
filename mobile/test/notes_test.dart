import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/notes.dart';

Map<String,dynamic> fixture()=> {
  for(final k in noteFields.keys) k:'测试赏析',
  'themes':['思乡'],'emotions':['思念'],'scenes':['异乡'],'imagery':['明月'],
};

void main(){
  test('accept structured appreciation fields and remove unknown keys',(){
    final raw=fixture()..['fabricated_extra']='not stored';
    final clean=validateNotes(raw);
    expect(clean['themes'],['思乡']);
    expect(clean.containsKey('fabricated_extra'),isFalse);
    expect(clean.keys.length,10);
  });
  test('reject missing fields and invalid tags',(){
    expect(()=>validateNotes(fixture()..remove('background')),throwsFormatException);
    expect(()=>validateNotes(fixture()..['themes']=[123]),throwsFormatException);
    expect(()=>validateNotes(fixture()..['translation']=' '),throwsFormatException);
    expect(()=>validateNotes([]),throwsFormatException);
  });
}

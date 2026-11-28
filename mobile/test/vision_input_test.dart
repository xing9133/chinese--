import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/ai.dart';

void main(){
  test('text requests remain plain text',(){
    expect(seekInput('  故乡  '),'故乡');
    expect(()=>seekInput(' '),throwsFormatException);
    expect(()=>seekInput(List.filled(2001,'字').join()),throwsFormatException);
  });
  test('vision requests contain text and local PNG only',(){
    final input=seekInput('',imageDataUrl:'data:image/png;base64,AAAA') as List;
    expect(input.length,2);
    expect(input.first['type'],'text');
    expect(input.last['type'],'image_url');
    expect(input.last['image_url']['url'],'data:image/png;base64,AAAA');
    expect(()=>seekInput('夕阳',imageDataUrl:'https://example.invalid/photo'),throwsFormatException);
  });
}

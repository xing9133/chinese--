import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/local_vectors.dart';

void main(){
  test('vector checksum is specific and unique',(){
    final hash=List.filled(64,'a').join();
    expect(LocalVectors.checksum('$hash  poetry-vectors.db.zst\n'),hash);
    expect(()=>LocalVectors.checksum('$hash  poetry.db.gz\n'),throwsFormatException);
    expect(()=>LocalVectors.checksum('$hash  poetry-vectors.db.zst\n$hash  poetry-vectors.db.zst\n'),throwsFormatException);
  });
  test('document hash matches paragraph concatenation and Unicode truncation',(){
    final a=LocalVectors.textHash('诗','作者',['春风','明月']);
    expect(LocalVectors.hashMatches(a,LocalVectors.textHash('诗','作者',['春风明月'])),isTrue);
    expect(LocalVectors.hashMatches(a,LocalVectors.textHash('诗','作者',['春风明日'])),isFalse);
    final body=List.filled(1500,'山').join();
    expect(LocalVectors.hashMatches(LocalVectors.textHash('诗','作者',[body]),LocalVectors.textHash('诗','作者',[body+'海'])),isTrue);
    expect(a.length,16);
  });
}

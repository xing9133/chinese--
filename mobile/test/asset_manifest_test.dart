import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/asset_manifest.dart';
void main(){
  test('empty development manifest cannot skip asset reads',(){
    final m=PoetryAssetManifest.parse('{"version":1,"digests":{}}');
    expect(m.digest('assets/a'),isNull);
    expect(m.combined(['assets/a']),isNull);
  });
  test('manifest identity changes with content and ordering',(){
    final a=List.filled(64,'a').join(),b=List.filled(64,'b').join();
    final m=PoetryAssetManifest.parse('{"version":1,"digests":{"a":"$a","b":"$b"}}');
    expect(m.digest('a'),a);
    expect(m.combined(['a','b']),isNot(m.combined(['b','a'])));
    expect(()=>PoetryAssetManifest.parse('{"version":1,"digests":{"a":"bad"}}'),throwsFormatException);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/release_update.dart';
void main(){
  Map<String,Object?> release(String tag,{bool pre=false,bool draft=false,bool apk=true})=>{'tag_name':tag,'prerelease':pre,'draft':draft,'assets':[if(apk){'name':'PoetryAtlas-android-release.apk','state':'uploaded','size':100},{'name':'SHA256SUMS.txt','state':'uploaded'}]};
  test('only signed-release naming convention and required assets are considered',(){
    final r=PoetryRelease.latest([release('v9.9.9'),release('poetryatlas-v2.0.0-build22'),release('poetryatlas-v2.1.0-build25',pre:true),release('poetryatlas-v2.2.0-build26',apk:false),release('poetryatlas-v2.3.0-build27',draft:true),release('poetryatlas-v2.0.1-build23')]);
    expect(r?.code,23);expect(r?.version,'2.0.1');
    expect(PoetryRelease.latest([]),isNull);
    expect(()=>PoetryRelease.latest({}),throwsFormatException);
  });
}

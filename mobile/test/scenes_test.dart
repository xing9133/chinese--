import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/scenes.dart';
import 'package:poetry_atlas/ai.dart';
import 'package:poetry_atlas/store.dart';

void main(){
  test('100 unique scenes refer to nonempty curated excerpts',(){
    expect(sceneGroups.length,10);
    final names=<String>{};
    for(final group in sceneGroups){
      expect(group.scenes.length,10);
      for(final scene in group.scenes){
        expect(names.add(scene.name),isTrue);
        expect(scene.ids,isNotEmpty);
        for(final id in scene.ids){
          expect(classics.containsKey(id),isTrue);
          expect(classics[id]!.quote,isNotEmpty);
          expect(classics[id]!.author,isNotEmpty);
        }
      }
    }
    expect(names.length,100);
  });
  test('API endpoints preserve HTTPS and block credential redirects at client',(){
    expect(const ProviderConfig('https://example.invalid/v1/','model','key').endpoint.toString(),'https://example.invalid/v1/chat/completions');
    expect(()=>const ProviderConfig('http://example.invalid','model','key').endpoint,throwsFormatException);
    expect(()=>const ProviderConfig('https://u:p@example.invalid/v1','model','key').endpoint,throwsFormatException);
  });
  test('Punctuation normalization for original-text matching',(){
    expect(PoetryStore.normalized('举头望明月，\n低头思故乡。'),'举头望明月低头思故乡');
  });
}

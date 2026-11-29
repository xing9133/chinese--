import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/semantic_service.dart';
import 'package:poetry_atlas/upstream_corpus.dart';
import 'package:poetry_atlas/auto_builder.dart';

void main(){
  test('semantic response matches upstream nested schema and deduplicates',(){
    const raw='{"data":[{"title":"静夜思","author":{"name":"李白"},"dynasty":{"name":"唐"},"content":["床前明月光，疑是地上霜。","举头望明月，低头思故乡。"]},{"title":"静夜思","author":{"name":"李白"},"dynasty":{"name":"唐"},"content":["床前明月光，疑是地上霜。","举头望明月，低头思故乡。"]},{"title":"无效"}]}';
    final rows=SemanticService.parse(raw);
    expect(rows.length,1);
    expect(rows.single['content'],'床前明月光，疑是地上霜。\n举头望明月，低头思故乡。');
    final adapted=UpstreamCorpus.adapt({'id':7,'title':'静夜思','author':'李白','dynasty':'唐','anthology':1,'content':'["床前明月光，疑是地上霜。","举头望明月，低头思故乡。"]'});
    expect(adapted['id'],rows.single['id']);
    expect(adapted['classic'],1);
  });
  test('only HTTPS semantic server and bounded queries',(){
    final uri=SemanticService.endpoint('https://example.org/','故乡 & 明月',limit:50);
    expect(uri.path,'/api/v1/poems/semantic');
    expect(uri.queryParameters['q'],'故乡 & 明月');
    expect(()=>SemanticService.endpoint('http://example.org','明月'),throwsFormatException);
    expect(()=>SemanticService.endpoint('https://example.org','明月',limit:51),throwsFormatException);
  });
  test('semantic length follows upstream 200 Unicode code point limit',(){
    expect(SemanticService.endpoint('https://example.org',List.filled(200,'山').join()).queryParameters['q']!.runes.length,200);
    expect(()=>SemanticService.endpoint('https://example.org',List.filled(201,'山').join()),throwsFormatException);
    expect(SemanticService.endpoint('https://example.org','  明月  ').queryParameters['q'],'明月');
    expect(SemanticService.parse('{"data":[]}'),isEmpty);
    expect(()=>SemanticService.parse('{"data":[{"title":"缺少作者"}]}'),throwsFormatException);
    expect(const SemanticSearchResult([],3).rejected,3);
  });
  test('resume range must match exact partial offset and pinned total',(){
    expect(UpstreamInstaller.validRange('bytes 100-999/1000',100,1000),isTrue);
    for(final invalid in [null,'bytes 0-999/1000','bytes 100-998/1000','bytes 100-999/1001','bytes */1000','bytes 100-999/*']){
      expect(UpstreamInstaller.validRange(invalid,100,1000),isFalse);
    }
    expect(UpstreamInstaller.validRange('bytes 1000-999/1000',1000,1000),isFalse);
  });
  test('checksum parser accepts exact gzip filename only',(){
    final hash=List.filled(64,'a').join();
    expect(UpstreamCorpus.checksum('$hash  poetry.db.gz\n'),hash);
    expect(()=>UpstreamCorpus.checksum('$hash  poetry.db.zst\n'),throwsFormatException);
    expect(()=>UpstreamCorpus.checksum('$hash  poetry.db.gz\n$hash  poetry.db.gz\n'),throwsFormatException);
  });
  test('lexical score rejects broken text and rewards anthology',(){
    const quote='举头望明月，低头思故乡。';
    final base=AutoBuilder.score(quote,['明月','故乡']);
    expect(base,greaterThan(65));
    expect(AutoBuilder.score(quote,['明月','故乡'],classic:true),greaterThan(base));
    expect(AutoBuilder.score('□□明月故乡。',['明月']),0);
  });
}

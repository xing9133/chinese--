import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/retrieval_benchmark.dart';
void main(){
  test('fifty distinct scenarios across ten groups',(){
    expect(RetrievalBenchmark.cases.length,50);
    expect(RetrievalBenchmark.cases.map((x)=>x.query).toSet().length,50);
    expect(RetrievalBenchmark.cases.map((x)=>x.category).toSet().length,10);
  });
  test('rank and reference metrics count only verified author title match',(){
    const c=BenchmarkCase('思乡','离家','李白','静夜思');
    expect(RetrievalBenchmark.rank(c,[{'author':'其他','title':'静夜思'},{'author':'李白','title':'静夜思'}]),2);
    expect(RetrievalBenchmark.rank(c,[]),0);
    expect(RetrievalBenchmark.hitRate([1,0,11,3]),0.5);
    expect(RetrievalBenchmark.mrr([1,2,0,31]),0.375);
  });
}

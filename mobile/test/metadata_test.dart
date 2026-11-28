import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/main.dart';

void main() {
  test('Corpus metadata rendering preserves original text', () {
    final row=<String,Object?>{'title':'静夜思','author':'李白','content':'举头望明月，低头思故乡。'};
    expect(field(row,'title'),'静夜思');
    expect(field(row,'content'),'举头望明月，低头思故乡。');
    expect(field(row,'dynasty'),'');
  });
}

import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/search_diagnostics.dart';
import 'package:poetry_atlas/cloud_embedding.dart';

void main(){
  test('HTTP errors distinguish authorization rate limit and unavailable model',(){
    expect(SearchDiagnostic.http(401).display,contains('API Key'));
    expect(SearchDiagnostic.http(429).code,'E_HTTP_429');
    expect(SearchDiagnostic.http(404).display,contains('模型不可用'));
  });
  test('diagnostics do not expose raw provider text or credentials',(){
    expect(SearchDiagnostic.from(FormatException('private sk-secret'),'云端Embedding').display,isNot(contains('sk-secret')));
    expect(SearchDiagnostic.from(PlatformException(code:'VECTOR_ERROR',message:'/private/db'),'Android原生向量扫描').display,isNot(contains('/private/db')));
    expect(SearchDiagnostic.from(const SocketException('secret'),'云端Embedding').code,'E_NETWORK');
  });
  test('distinguish wrong model and wrong dimension',(){
    final model=CloudEmbedding.models.first;
    try{CloudEmbedding.parse({'model':'other','data':[]},model);fail('expected mismatch');}
    on FormatException catch(e){expect(SearchDiagnostic.from(e,'云端Embedding').display,contains('模型标识不匹配'));}
    try{CloudEmbedding.parse({'model':model,'data':[{'index':0,'embedding':[1,2]}]},model);fail('expected mismatch');}
    on FormatException catch(e){expect(SearchDiagnostic.from(e,'云端Embedding').display,contains('不是1024维'));}
  });
}

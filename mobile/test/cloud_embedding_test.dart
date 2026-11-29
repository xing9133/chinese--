import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/cloud_embedding.dart';

void main(){
  test('quantization matches signed normalized upstream vector',(){
    final v=List<num>.filled(1024,0);
    v[0]=3;v[1]=-4;
    final q=CloudEmbedding.quantize(v);
    expect(q[0],76);
    expect(q[1],-102);
    expect(q.length,1024);
  });
  test('reject zero wrong dimension and non-finite vectors',(){
    expect(()=>CloudEmbedding.quantize([1]),throwsFormatException);
    expect(()=>CloudEmbedding.quantize(List<num>.filled(1024,0)),throwsFormatException);
    expect(()=>CloudEmbedding.quantize(List<num>.filled(1024,double.nan)),throwsFormatException);
  });
  test('response requires matching model and one correctly indexed vector',(){
    final v=List<num>.filled(1024,1);
    final model=CloudEmbedding.models.first;
    final obj={'model':model,'data':[{'index':0,'embedding':v}]};
    expect(CloudEmbedding.parse(obj,model).length,1024);
    expect(()=>CloudEmbedding.parse(obj,'different'),throwsFormatException);
    expect(()=>CloudEmbedding.parse({'model':model,'data':[{'index':1,'embedding':v}]},model),throwsFormatException);
    expect(()=>CloudEmbedding.parse({'model':model,'data':[]},model),throwsFormatException);
  });
}

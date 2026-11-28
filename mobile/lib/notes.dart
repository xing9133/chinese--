import 'dart:convert';
import 'dart:io';
import 'ai.dart';
import 'store.dart';

const noteFields=<String,String>{
  'translation':'现代汉语释义','background':'创作背景','appreciation':'文学赏析',
  'techniques':'写作手法','life_insight':'现代启发','uncertainties':'不确定性说明',
};
final _inflight=<String>{};

Map<String,dynamic> validateNotes(dynamic raw){
  if(raw is! Map)throw const FormatException('赏析格式无效');
  final result=<String,dynamic>{};
  for(final key in noteFields.keys){
    final value=raw[key];
    if(value is! String||value.trim().isEmpty||value.length>6000)throw const FormatException('赏析字段无效');
    result[key]=value.trim();
  }
  for(final key in ['themes','emotions','scenes','imagery']){
    final value=raw[key];
    if(value is! List||value.length>30||value.any((v)=>v is! String||v.trim().isEmpty||v.length>80)){
      throw const FormatException('标签格式无效');
    }
    result[key]=List<String>.from(value);
  }
  return result;
}

Future<Map<String,Object?>> generateNotes(PoetryStore store,ProviderConfig config,String cacheKey,Map<String,Object?> poem,{bool refresh=false})async{
  final prior=await store.notes(cacheKey);
  if(prior!=null&&!refresh)return prior;
  if(!_inflight.add(cacheKey))throw StateError('已在生成');
  try{
    final latest=await store.notes(cacheKey);
    if(latest!=null&&!refresh)return latest;
    final text=poem['content'];
    if(text is! String||text.trim().isEmpty||text.length>12000)throw const FormatException('原文为空或过长');
    final client=HttpClient()..connectionTimeout=const Duration(seconds:20);
    Map<String,dynamic> payload;
    Map<String,int> usage;
    try{
      final response=await (()async{
        final request=await client.postUrl(config.endpoint);
        request.followRedirects=false;
        request.headers.set(HttpHeaders.authorizationHeader,'Bearer ${config.key.trim()}');
        request.headers.contentType=ContentType.json;
        final input={for(final k in ['title','author','dynasty','content','scope']) k:poem[k]};
        request.write(jsonEncode({'model':config.model.trim(),'max_tokens':2500,'messages':[
          {'role':'system','content':'你是古典文学助教。只分析输入的真实原文，若scope为excerpt，仅解读摘句，不补写全诗。不虚构创作背景、史料或作者意图，不确定时明确说明。输出JSON对象：translation、background、appreciation、techniques、life_insight、uncertainties为非空字符串；themes、emotions、scenes、imagery为字符串数组。现代启发与历史事实分开，不要Markdown。'},
          {'role':'user','content':jsonEncode(input)},
        ]}));
        final res=await request.close();
        if(res.statusCode!=200)throw HttpException('HTTP ${res.statusCode}');
        final bytes=<int>[];
        await for(final chunk in res){
          if(bytes.length+chunk.length>2*1024*1024)throw const FormatException('响应过大');
          bytes.addAll(chunk);
        }
        return jsonDecode(utf8.decode(bytes)) as Map<String,dynamic>;
      })().timeout(const Duration(seconds:120),onTimeout:(){client.close(force:true);throw const HttpException('请求超时');});
      final choice=(response['choices'] as List).first as Map;
      if(choice['finish_reason']=='length')throw const FormatException('输出截断');
      payload=validateNotes(jsonDecode((choice['message'] as Map)['content'] as String));
      usage=<String,int>{};
      final reported=response['usage'];
      if(reported is Map){
        for(final k in ['prompt_tokens','completion_tokens','total_tokens']){
          final v=reported[k];if(v is int&&v>=0)usage[k]=v;
        }
      }
    }finally{client.close(force:true);}
    await store.saveNotes(cacheKey,payload,config.model.trim(),usage);
    return (await store.notes(cacheKey))!;
  }finally{_inflight.remove(cacheKey);}
}

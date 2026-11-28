import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'store.dart';

class ProviderConfig {
  const ProviderConfig(this.base,this.model,this.key);
  final String base,model,key;
  static const _storage=FlutterSecureStorage(aOptions:AndroidOptions(encryptedSharedPreferences:true));
  Uri get endpoint {
    final uri=Uri.tryParse(base.trim());
    if(uri==null||uri.scheme!='https'||uri.host.isEmpty||uri.userInfo.isNotEmpty||uri.hasQuery||uri.hasFragment){
      throw const FormatException('远程接口必须是无认证信息、参数或片段的 HTTPS Base URL');
    }
    if(model.trim().isEmpty||key.trim().isEmpty)throw const FormatException('请填写模型和API Key');
    return uri.replace(path:uri.path.replaceFirst(RegExp(r'/+$'),'')+'/chat/completions');
  }
  static Future<ProviderConfig?> load({bool vision=false}) async {
    final raw=await _storage.read(key:vision?'poetry_vision_v1':'poetry_provider_v1');
    if(raw==null)return null;
    final m=jsonDecode(raw) as Map<String,dynamic>;
    return ProviderConfig(m['base'] as String,m['model'] as String,m['key'] as String);
  }
  Future<void> save({bool vision=false}) async {
    endpoint;
    await _storage.write(key:vision?'poetry_vision_v1':'poetry_provider_v1',value:jsonEncode({'base':base.trim(),'model':model.trim(),'key':key.trim()}));
  }
  static Future<void> clear({bool vision=false})=>_storage.delete(key:vision?'poetry_vision_v1':'poetry_provider_v1');
}

class AiResult {
  const AiResult(this.rows,this.rejected,this.usage);
  final List<Map<String,Object?>> rows;
  final int rejected;
  final Map<String,int> usage;
}

Object seekInput(String query,{String? imageDataUrl}){
  final text=query.trim();
  if(query.length>2000||(text.isEmpty&&imageDataUrl==null))throw const FormatException('请填写不超过2000字符的心境描述');
  if(imageDataUrl==null)return text;
  if(!imageDataUrl.startsWith('data:image/png;base64,')||imageDataUrl.length>7*1024*1024)throw const FormatException('图片格式或大小无效');
  return [
    {'type':'text','text':text.isEmpty?'根据图片中的景物与氛围寻诗，不推断人物身份或敏感属性。':text},
    {'type':'image_url','image_url':{'url':imageDataUrl}},
  ];
}

Future<AiResult> seekAI(PoetryStore store,ProviderConfig config,String query,{String? imageDataUrl}) async {
  final input=seekInput(query,imageDataUrl:imageDataUrl);
  final endpoint=config.endpoint;
  final client=HttpClient()..connectionTimeout=const Duration(seconds:20);
  try{
    return await (()async{
      final request=await client.postUrl(endpoint);
      request.followRedirects=false;
      request.headers.set(HttpHeaders.authorizationHeader,'Bearer ${config.key.trim()}');
      request.headers.contentType=ContentType.json;
      request.write(jsonEncode({
        'model':config.model.trim(),'max_tokens':2500,
        'messages':[
          {'role':'system','content':'你是古诗词检索助手。只推荐真实古诗词，不创作。将用户文字或图片景物作为待检索场景，不推断人物身份或敏感属性，输出JSON对象，items数组包含最多8项，每项为title、author、quote（连续原文）、reason（推荐理由）。不确定的作品不要推荐。不要Markdown。'},
          {'role':'user','content':input}
        ],
      }));
      final response=await request.close();
      if(response.statusCode!=200)throw HttpException('HTTP ${response.statusCode}');
      final data=<int>[];
      await for(final chunk in response){
        if(data.length+chunk.length>2*1024*1024)throw const FormatException('响应过大');
        data.addAll(chunk);
      }
      final obj=jsonDecode(utf8.decode(data)) as Map<String,dynamic>;
      final choice=(obj['choices'] as List).first as Map<String,dynamic>;
      if(choice['finish_reason']=='length')throw const FormatException('模型输出截断');
      final content=(choice['message'] as Map)['content'] as String;
      final parsed=jsonDecode(content) as Map<String,dynamic>;
      final items=parsed['items'];
      if(items is! List)throw const FormatException('模型输出格式无效');
      final rows=<Map<String,Object?>>[];
      final seen=<String>{};
      int rejected=0;
      for(final raw in items.take(30)){
        if(raw is! Map){rejected++;continue;}
        final title=raw['title'],author=raw['author'],quote=raw['quote'],reason=raw['reason'];
        if(title is! String||author is! String||quote is! String||title.isEmpty||title.length>250||author.length>100||quote.length>300){rejected++;continue;}
        // Exact metadata first; uniquely matching author and quote may resolve title variants.
        final row=await store.curatedFull(author,title,quote)??await store.findExcerpt(author,quote,title:title)??await store.findExcerpt(author,quote);
        if(row==null){rejected++;continue;}
        if(!seen.add(row['id'] as String))continue;
        rows.add({...row,'reason':reason is String?(reason.length>500?reason.substring(0,500):reason):'','verification':'本地作者及连续原文匹配'});
        if(rows.length==8)break;
      }
      final usage=<String,int>{};
      final rawUsage=obj['usage'];
      if(rawUsage is Map){
        for(final k in ['prompt_tokens','completion_tokens','total_tokens']){
          final v=rawUsage[k];if(v is int&&v>=0)usage[k]=v;
        }
      }
      return AiResult(rows,rejected,usage);
    })().timeout(const Duration(seconds:120),onTimeout:(){client.close(force:true);throw const HttpException('请求超时');});
  }finally{client.close(force:true);}
}

import 'dart:convert';
import 'ai.dart';
import 'ai_usage.dart';
import 'store.dart';

const captionStyles=['含蓄雅致','简洁自然','人生感悟','温暖治愈','豁达自勉'];

List<String> validateCaptions(dynamic raw){
  if(raw is! Map||raw['captions'] is! List)throw const FormatException('配文格式无效');
  final values=raw['captions'] as List;
  if(values.isEmpty||values.length>3)throw const FormatException('配文数量无效');
  final result=<String>[];
  for(final v in values){
    if(v is! String||v.trim().isEmpty||v.length>300)throw const FormatException('配文内容无效');
    if(!result.contains(v.trim()))result.add(v.trim());
  }
  return result;
}

Future<List<String>> generateCaptions(PoetryStore store,ProviderConfig config,Map<String,Object?> poem,String quote,String mood,String style)async{
  final source=poem['content'];
  if(source is! String||quote.trim().isEmpty||quote.runes.length>120||!source.contains(quote)||mood.length>300||!captionStyles.contains(style))throw const FormatException('配文参数无效');
  final input={'title':poem['title'],'author':poem['author'],'quote':quote,'mood':mood,'style':style};
  final response=await trackedCompletion(store,endpoint:config.endpoint,key:config.key.trim(),model:config.model.trim(),kind:'caption',maxTokens:800,messages:[
    {'role':'system','content':'根据给定古诗摘句和心境，写3条现代中文朋友圈配文，每条不超过100字，风格自然，不编造用户经历，不杜撰古诗，不在配文里添加古诗原句或出处，客户端会附上真实摘句和出处。输出JSON对象 captions 字符串数组，不要Markdown。'},
    {'role':'user','content':jsonEncode(input)},
  ]);
  final choice=(response['choices'] as List).first as Map;
  if(choice['finish_reason']=='length')throw const FormatException('输出截断');
  return validateCaptions(jsonDecode((choice['message'] as Map)['content'] as String));
}

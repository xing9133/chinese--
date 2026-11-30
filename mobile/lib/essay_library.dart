import 'dart:convert';
import 'package:flutter/services.dart';
import 'scenes.dart';
import 'scene_pack.dart';
import 'seed_poems.dart';

class EssayReference {
  const EssayReference(this.id,this.source,this.use,this.caution);
  final String id,use,caution;
  final ClassicExcerpt source;
}
class StudyEssay {
  const StudyEssay({required this.id,required this.topic,required this.genre,required this.title,required this.thesis,required this.body,required this.refs,required this.structure,required this.transfer,required this.exercise});
  final String id,topic,genre,title,thesis,body,exercise;
  final List<EssayReference> refs;
  final List<String> structure,transfer;
  int get hanCount=>RegExp(r'[一-鿿]').allMatches(body).length;
}
class EssayLibrary {
  const EssayLibrary(this.topics,this.essays);
  final List<String> topics;
  final List<StudyEssay> essays;
  static const asset='assets/essays_pilot.json';
  static const genres=['议论性散文','叙事抒情散文','文化哲思散文'];
  List<StudyEssay> forTopic(String topic)=>essays.where((e)=>e.topic==topic).toList();
  static Future<EssayLibrary> load()async=>parse(await rootBundle.loadString(asset),SceneCatalog(classics,sceneGroups));
  static EssayLibrary parse(String raw,SceneCatalog catalog){
    if(utf8.encode(raw).length>10*1024*1024)throw const FormatException('作文包过大');
    final obj=jsonDecode(raw);
    if(obj is! Map||obj['format']!='poetryatlas-essays'||obj['version']!=1||obj['status']!='ai_drafted_pending_teacher_review')throw const FormatException('作文包格式无效');
    String field(Object? value,int max){
      if(value is! String||value.trim().isEmpty||value.runes.length>max)throw const FormatException('作文内容字段无效');
      return value.trim();
    }
    List<String> strings(Object? value,int max){
      if(value is! List||value.isEmpty||value.length>20)throw const FormatException('作文列表字段无效');
      return List.unmodifiable(value.map((v)=>field(v,max)));
    }
    final topics=strings(obj['pilot_topics'],50);
    final topicIds={for(final g in catalog.groups)for(final s in g.scenes)s.name:s.ids.toSet()};
    if(topics.toSet().length!=topics.length||topics.any((t)=>!topicIds.containsKey(t)))throw const FormatException('未知或重复作文主题');
    final rows=obj['essays'];
    if(rows is! List||rows.length>60)throw const FormatException('试点作文数量无效');
    final essays=<StudyEssay>[],ids=<String>{},slots=<String>{};
    for(final r in rows){
      if(r is! Map)throw const FormatException('作文记录无效');
      final id=field(r['id'],100),topic=field(r['topic'],50),genre=field(r['genre'],50);
      if(!RegExp(r'^[a-z0-9-]+$').hasMatch(id)||!ids.add(id)||!topics.contains(topic)||!genres.contains(genre)||!slots.add(jsonEncode([topic,genre])))throw const FormatException('作文ID、主题或文体重复或无效');
      final body=field(r['body'],6000);
      if(RegExp(r'[一-鿿]').allMatches(body).length<=1000)throw const FormatException('范文正文不足1001汉字');
      final refs=r['refs'];
      if(refs is! List||refs.length<2||refs.length>10)throw const FormatException('范文引用数量无效');
      final citations=<EssayReference>[],seen=<String>{};
      for(final ref in refs){
        if(ref is! Map)throw const FormatException('诗词引用无效');
        final refId=field(ref['id'],100),p=catalog.excerpts[refId];
        if(p==null||!topicIds[topic]!.contains(refId)||!seen.add(refId)||!body.contains(p.quote)||
          !seedPoems.any((s)=>s.author==p.author&&s.title==p.title&&s.content.contains(p.quote)))throw const FormatException('引用与主题或内置全文不匹配');
        citations.add(EssayReference(refId,p,field(ref['use'],500),field(ref['caution'],500)));
      }
      // In this pilot, Chinese double quotation marks are reserved for source
      // quotations. This prevents unregistered direct quotations in the essays.
      for(final m in RegExp('“([^”]+)”').allMatches(body)){
        if(!citations.any((r)=>r.source.quote==m.group(1)))throw const FormatException('正文有未登记的直接引文');
      }
      essays.add(StudyEssay(id:id,topic:topic,genre:genre,title:field(r['title'],100),thesis:field(r['thesis'],500),body:body,
        refs:List.unmodifiable(citations),structure:strings(r['structure'],500),transfer:strings(r['transfer'],100),exercise:field(r['exercise'],500)));
    }
    return EssayLibrary(List.unmodifiable(topics),List.unmodifiable(essays));
  }
}

import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'scenes.dart';
import 'store.dart';

const maxScenePackBytes=5*1024*1024;
const bundledScenePack='assets/scenes_expansion.json';

class SceneCatalog {
  SceneCatalog(Map<String,ClassicExcerpt> excerpts,List<SceneGroup> groups)
    : excerpts=Map.unmodifiable(excerpts),groups=List.unmodifiable(groups);
  final Map<String,ClassicExcerpt> excerpts;
  final List<SceneGroup> groups;
  factory SceneCatalog.baseline()=>SceneCatalog(baseClassics,baseSceneGroups);
}
class ScenePack {
  ScenePack(this.id,this.catalog);
  final String id;
  final SceneCatalog catalog;
}
String _text(dynamic value,int limit){
  if(value is! String||value.trim().isEmpty||value.length>limit)throw const FormatException('精选包字段无效');
  return value.trim();
}
String _id(dynamic value){
  final s=_text(value,100);
  if(!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(s))throw const FormatException('精选包ID无效');
  return s;
}

ScenePack applyScenePack(SceneCatalog base,String raw){
  if(utf8.encode(raw).length>maxScenePackBytes)throw const FormatException('精选包过大');
  final obj=jsonDecode(raw);
  if(obj is! Map||obj['format']!='poetryatlas-scene-pack'||(obj['version']!=1&&obj['version']!=2))throw const FormatException('精选包版本无效');
  final packVersion=obj['version'] as int;
  final packId=_id(obj['id']);
  final records=obj['records'],links=obj['links']??[];
  if(records is! List||links is! List||records.length>10000||links.length>10000)throw const FormatException('精选包记录无效');
  final excerpts=Map<String,ClassicExcerpt>.of(base.excerpts);
  String identity(ClassicExcerpt p)=>jsonEncode([p.author,p.title,PoetryStore.normalized(p.quote)]);
  final identities=excerpts.values.map(identity).toSet();
  final topics=<String,Set<String>>{for(final group in base.groups)for(final s in group.scenes)s.name:s.ids.toSet()};
  final groups=<String,List<String>>{for(final g in base.groups)g.name:g.scenes.map((s)=>s.name).toList()};
  final additions=obj['groups']??[];
  if(additions is! List||additions.length>30)throw const FormatException('分类格式无效');
  for(final group in additions){
    if(group is! Map)throw const FormatException('分类无效');
    final name=_text(group['name'],100);
    if(groups.containsKey(name))throw const FormatException('分类名称冲突');
    final names=group['topics'];
    if(names is! List||names.isEmpty||names.length>50)throw const FormatException('主题列表无效');
    final added=<String>[];
    for(final value in names){
      final topic=_text(value,100);
      if(topics.containsKey(topic))throw const FormatException('主题名称冲突');
      topics[topic]=<String>{};
      added.add(topic);
    }
    groups[name]=added;
  }
  if(topics.length>1000)throw const FormatException('主题总数超过限制');
  void attach(String id,dynamic values){
    if(values is! List||values.isEmpty||values.length>100)throw const FormatException('主题关联无效');
    for(final value in values){
      final topic=_text(value,100);
      final target=topics[topic];
      if(target==null)throw const FormatException('未知主题');
      target.add(id);
    }
  }
  for(final item in records){
    if(item is! Map)throw const FormatException('记录无效');
    final id=_id(item['id']);
    if(excerpts.containsKey(id))throw const FormatException('名句ID冲突');
    final dynasty=_text(item['dynasty'],40);
    final author=_text(item['author'],100);
    final title=_text(item['title'],250);
    final quote=_text(item['quote'],500);
    String? optionalText(String key,int limit){
      final value=item[key];
      if(value==null)return null;
      return _text(value,limit);
    }
    final sourceWork=optionalText('source_work',200);
    final sourceEdition=optionalText('source_edition',200);
    final sourceLocation=optionalText('source_location',200);
    final sourceUrl=optionalText('source_url',500);
    final license=optionalText('license',30);
    final verification=optionalText('verification',40);
    if(sourceUrl!=null&&!sourceUrl.startsWith('https://'))throw const FormatException('出处链接必须使用HTTPS');
    if(dynasty=='明'||dynasty=='清'){
      if(sourceWork==null||sourceEdition==null||sourceLocation==null||license!='PD'||verification!='two-source-checked'){
        throw const FormatException('明清精选记录必须提供底本、版本、卷页、PD许可和双来源核验信息');
      }
    }
    if(packVersion==1&&(sourceWork!=null||sourceEdition!=null||sourceLocation!=null||sourceUrl!=null||license!=null||verification!=null)){
      // v1 remains accepted for legacy packs; metadata fields are allowed for
      // forward-compatible migration, while new curated packs should use v2.
    }
    final p=ClassicExcerpt(dynasty,author,title,quote,sourceWork:sourceWork,sourceEdition:sourceEdition,
      sourceLocation:sourceLocation,sourceUrl:sourceUrl,license:license,verification:verification);
    if(PoetryStore.normalized(p.quote).runes.length<4||!identities.add(identity(p)))throw const FormatException('摘句过短或重复，请使用已有ID关联');
    excerpts[id]=p;
    attach(id,item['topics']);
  }
  for(final item in links){
    if(item is! Map)throw const FormatException('关联无效');
    final id=_id(item['id']);
    if(!excerpts.containsKey(id))throw const FormatException('名句不存在');
    attach(id,item['topics']);
  }
  if(topics.values.any((ids)=>ids.isEmpty))throw const FormatException('主题没有诗词');
  return ScenePack(packId,SceneCatalog(excerpts,[
    for(final g in groups.entries)SceneGroup(g.key,List.unmodifiable([
      for(final name in g.value)Scene(name,List.unmodifiable(topics[name]!)),
    ])),
  ]));
}

SceneCatalog _current=SceneCatalog.baseline();
String _bundledId='';
int skippedScenePacks=0;
void _publish(SceneCatalog catalog){
  _current=catalog;classics=catalog.excerpts;sceneGroups=catalog.groups;
}
Future<void> initializeScenePacks(PoetryStore store)async{
  final raw=await rootBundle.loadString(bundledScenePack);
  final bundled=applyScenePack(SceneCatalog.baseline(),raw);
  _bundledId=bundled.id;
  var catalog=bundled.catalog;
  await store.db.execute('CREATE TABLE IF NOT EXISTS scene_packs(seq INTEGER PRIMARY KEY, pack_id TEXT NOT NULL UNIQUE, payload TEXT NOT NULL)');
  final rows=await store.db.query('scene_packs',orderBy:'seq ASC');
  skippedScenePacks=0;
  for(final row in rows){
    try{
      final pack=applyScenePack(catalog,row['payload'] as String);
      if(pack.id==_bundledId)throw const FormatException('内置包冲突');
      catalog=pack.catalog;
    }catch(_){skippedScenePacks++;}
  }
  _publish(catalog);
}
Future<int> importScenePack(PoetryStore store,String path)async{
  final file=File(path);
  if(await file.length()>maxScenePackBytes)throw const FormatException('精选包过大');
  final raw=await file.readAsString();
  final previous=_current.excerpts.length;
  final parsed=applyScenePack(_current,raw);
  if(parsed.id==_bundledId)throw const FormatException('内置包不可重复导入');
  await store.db.transaction((txn)async{
    final existing=await txn.query('scene_packs',columns:['pack_id'],where:'pack_id=?',whereArgs:[parsed.id]);
    if(existing.isNotEmpty)throw const FormatException('精选包已导入');
    await txn.insert('scene_packs',{'pack_id':parsed.id,'payload':raw});
  });
  _publish(parsed.catalog);
  return parsed.catalog.excerpts.length-previous;
}

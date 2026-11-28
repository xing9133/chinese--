import 'package:flutter/material.dart';
import 'scenes.dart';
import 'store.dart';
import 'excerpt_page.dart';

class LiteraryProfile extends StatefulWidget{
  const LiteraryProfile({super.key,required this.store});
  final PoetryStore store;
  @override State<LiteraryProfile> createState()=>_LiteraryProfileState();
}
class _LiteraryProfileState extends State<LiteraryProfile>{
  late Future<Map<String,dynamic>> data;
  @override void initState(){super.initState();data=load();}
  Future<Map<String,dynamic>> load()async{
    final authors=await widget.store.literaryAuthors();
    final excerpts=await widget.store.excerpts();
    final saved=excerpts.map((r)=>r['id']).toSet();
    final scores=<String,int>{};
    for(final g in sceneGroups){
      scores[g.name]=g.scenes.expand((s)=>s.ids).toSet().where(saved.contains).length;
    }
    final ranked=scores.entries.where((e)=>e.value>0).toList()..sort((a,b)=>b.value.compareTo(a.value));
    final names=authors.map((r)=>r['author']).toSet();
    final recommendations=classics.entries.where((e)=>!saved.contains(e.key)&&names.contains(e.value.author)).take(12).toList();
    return {'authors':authors,'topics':ranked,'recommendations':recommendations,'excerpts':excerpts.length,'favorites':await widget.store.favoriteCount(),'journal':await widget.store.journalCount()};
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('我的文学偏好')),body:FutureBuilder<Map<String,dynamic>>(
    future:data,builder:(context,snapshot){
      if(snapshot.hasError)return Center(child:TextButton(onPressed:()=>setState(()=>data=load()),child:const Text('读取失败，重试')));
      if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
      final d=snapshot.data!;
      final authors=d['authors'] as List<Map<String,Object?>>;
      final topics=d['topics'] as List<MapEntry<String,int>>;
      final recommendations=d['recommendations'] as List<MapEntry<String,ClassicExcerpt>>;
      return ListView(padding:const EdgeInsets.all(20),children:[
        Text('名句收藏 ${d['excerpts']} 条 · 全诗收藏 ${d['favorites']} 首 · 日记 ${d['journal']} 篇'),
        const Text('仅统计收藏记录，不分析日记正文，不推断人格或心理状态。'),
        const SizedBox(height:20),
        Text('偏好作者',style:Theme.of(context).textTheme.titleLarge),
        if(authors.isEmpty)const Text('暂无收藏'),
        for(final r in authors)ListTile(title:Text(r['author'].toString()),trailing:Text('${r['n']} 部不同题名作品')),
        Text('常收藏的主题',style:Theme.of(context).textTheme.titleLarge),
        const Text('同一名句可能关联多个类别，仅统计内置摘句收藏。'),
        for(final r in topics)ListTile(title:Text(r.key),trailing:Text('${r.value} 条')),
        Text('根据收藏推荐',style:Theme.of(context).textTheme.titleLarge),
        if(recommendations.isEmpty)const Text('暂无未收藏的同作者精选名句。'),
        for(final r in recommendations)Card(child:ListTile(title:Text(r.value.quote),subtitle:Text('${r.value.author}《${r.value.title}》 · 同作者推荐'),onTap:()async{
          await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ExcerptPage(store:widget.store,id:r.key,title:r.value.title,author:r.value.author,dynasty:r.value.dynasty,quote:r.value.quote)));
          if(mounted)setState(()=>data=load());
        })),
      ]);
    },
  ));
}

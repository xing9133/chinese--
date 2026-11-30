import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'scenes.dart';
import 'store.dart';
import 'excerpt_page.dart';
import 'auto_builder.dart';
import 'auto_builder_page.dart';
import 'bundled_preset.dart';
import 'essay_page.dart';

class SceneBrowser extends StatefulWidget {
  const SceneBrowser({super.key,required this.store,required this.openPoem,required this.openSearch,this.initialGroup});
  final int? initialGroup;
  final PoetryStore store;
  final void Function(Map<String,Object?>) openPoem;
  final void Function(String) openSearch;
  @override
  State<SceneBrowser> createState()=>_SceneBrowserState();
}
class _SceneBrowserState extends State<SceneBrowser>{
  String filter='';
  int? groupIndex;
  @override void initState(){super.initState();groupIndex=widget.initialGroup;}
  @override
  Widget build(BuildContext context){
    final groups=groupIndex==null?sceneGroups:[sceneGroups[groupIndex!]];
    final shown=groups.map((g)=>SceneGroup(g.name,g.scenes.where((s)=>filter.isEmpty||g.name.contains(filter)||s.name.contains(filter)||s.ids.any((id){
      final p=classics[id]!;
      return p.quote.contains(filter)||p.author.contains(filter)||p.title.contains(filter);
    })).toList())).where((g)=>g.scenes.isNotEmpty).toList();
    return Scaffold(appBar:AppBar(title:const Text('人生百境')),body:ListView(padding:const EdgeInsets.all(16),children:[
      Text('以诗观人生',style:Theme.of(context).textTheme.headlineSmall),
      Text('${sceneGroups.length}类 · ${sceneGroups.fold<int>(0,(n,g)=>n+g.scenes.length)}种生活情境 · ${sceneGroups.fold<int>(0,(n,g)=>n+g.scenes.fold<int>(0,(m,s)=>m+s.ids.length+BundledPreset.topicCount(s.name)))}条主题摘句关联，无需联网'),
      Text('基础精选 ${classics.length} 条 · 优先精选新增 ${BundledPreset.priorityCount} 条（自动筛选）'),
      Text('扩展推荐共 ${BundledPreset.count} 条自动关联，含优先精选，不重复累加。'),
      const SizedBox(height:12),
      TextField(onChanged:(s)=>setState(()=>filter=s.trim()),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'搜索心境、诗人或名句')),
      const SizedBox(height:12),
      Wrap(spacing:8,runSpacing:4,children:[
        ChoiceChip(label:const Text('全部'),selected:groupIndex==null,onSelected:(_)=>setState(()=>groupIndex=null)),
        for(var i=0;i<sceneGroups.length;i++)
          ChoiceChip(label:Text(sceneGroups[i].name),selected:groupIndex==i,onSelected:(_)=>setState(()=>groupIndex=i)),
      ]),
      for(final group in shown)...[
        Padding(padding:const EdgeInsets.only(top:20,bottom:8),child:Text(group.name,style:Theme.of(context).textTheme.titleLarge)),
        for(final scene in group.scenes)
          Card(child:ListTile(title:Text(scene.name),subtitle:Text('${scene.ids.length+BundledPreset.topicCount(scene.name)}条摘句关联 · 基础 ${scene.ids.length} + 自动 ${BundledPreset.topicCount(scene.name)}（其中优先 ${BundledPreset.priorityFor(scene.name)}）\n${classics[scene.ids.first]!.quote}',maxLines:2,overflow:TextOverflow.ellipsis),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SceneDetail(scene:scene,store:widget.store,openPoem:widget.openPoem,openSearch:widget.openSearch))))),
      ],
      if(shown.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('未找到预设主题，可使用自由寻诗。')),
      OutlinedButton.icon(onPressed:()=>widget.openSearch(filter),icon:const Icon(Icons.search),label:const Text('更多情境 · 自由寻诗')),
    ]));
  }
}
int sceneWorkCount(Scene scene)=>scene.ids.map((id)=>[classics[id]!.author,classics[id]!.title].join('\u0000')).toSet().length;

class SceneDetail extends StatelessWidget{
  const SceneDetail({super.key,required this.scene,required this.store,required this.openPoem,required this.openSearch});
  final Scene scene;
  final PoetryStore store;
  final void Function(Map<String,Object?>) openPoem;
  final void Function(String) openSearch;
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(scene.name)),body:ListView(padding:const EdgeInsets.all(20),children:[
    Text('${scene.ids.length+BundledPreset.topicCount(scene.name)}条摘句关联 · 基础 ${scene.ids.length} + 自动 ${BundledPreset.topicCount(scene.name)}',style:const TextStyle(fontSize:15)),
    OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>EssayPage(store:store,initialTopic:scene.name))),icon:const Icon(Icons.school_outlined),label:const Text('诗文入作文 · 查看本主题学习范文')),
    const Text('基础精选'),
    const Text('主题关联为现代阅读视角，不代表诗人的原始创作意图。'),
    for(final id in scene.ids)
      Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        SelectableText(classics[id]!.quote,textAlign:TextAlign.center,style:const TextStyle(fontSize:23,height:1.8)),
        const SizedBox(height:12),
        Text('${classics[id]!.dynasty} · ${classics[id]!.author}《${classics[id]!.title}》',textAlign:TextAlign.center),
        if(classics[id]!.sourceWork!=null)Padding(padding:const EdgeInsets.only(top:6),child:Text('出处：${classics[id]!.sourceWork} · ${classics[id]!.sourceLocation}',textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall)),
         Wrap(alignment:WrapAlignment.center,spacing:8,children:[
          TextButton.icon(onPressed:(){
            final p=classics[id]!;
            Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ExcerptPage(store:store,id:id,title:p.title,author:p.author,dynasty:p.dynasty,quote:p.quote,sourceWork:p.sourceWork,sourceEdition:p.sourceEdition,sourceLocation:p.sourceLocation,sourceUrl:p.sourceUrl,license:p.license,verification:p.verification)));
          },icon:const Icon(Icons.favorite_border),label:const Text('详情 · 收藏 · 赏析')),
          TextButton.icon(onPressed:()async{
            final p=classics[id]!;
            await Clipboard.setData(ClipboardData(text:'${p.quote}\n——${p.author}《${p.title}》'));
            if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制诗句及出处')));
          },icon:const Icon(Icons.copy),label:const Text('复制')),
          TextButton.icon(onPressed:()async{
            final p=classics[id]!;
            try{
              final row=await store.curatedFull(p.author,p.title,p.quote)??await store.findExcerpt(p.author,p.quote,title:p.title)??await store.findExcerpt(p.author,p.quote);
              if(!context.mounted)return;
              if(row!=null){openPoem(row);}
              else{ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('本地全诗库尚无唯一匹配，请先导入诗词库。')));}
            }catch(_){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('读取诗词库失败')));}
          },icon:const Icon(Icons.menu_book),label:const Text('阅读全诗')),
        ]),
      ]))),
    const SizedBox(height:12),
    FutureBuilder<List<Map<String,Object?>>>(future:BundledPreset.browse(store,scene.name),builder:(context,snapshot){
      if(snapshot.hasError)return const Text('内置扩展推荐读取失败');
      if(!snapshot.hasData)return const LinearProgressIndicator();
      final rows=snapshot.data!;
      if(rows.isEmpty)return const SizedBox.shrink();
      final priority=rows.where((r)=>r['priority']==1).toList();
      final others=rows.where((r)=>r['priority']!=1).toList();
      Widget excerptCard(Map<String,Object?> row)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          SelectableText(row['quote'] as String,textAlign:TextAlign.center,style:const TextStyle(fontSize:21,height:1.7)),
          Text('${row['dynasty']} · ${row['author']}《${row['title']}》',textAlign:TextAlign.center),
          Wrap(alignment:WrapAlignment.center,children:[
            TextButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ExcerptPage(store:store,id:BundledPreset.excerptId(row['id'] as String,row['quote'] as String),title:row['title'] as String,author:row['author'] as String,dynasty:row['dynasty'] as String,quote:row['quote'] as String))),icon:const Icon(Icons.favorite_border),label:const Text('详情 · 收藏 · 赏析')),
            TextButton.icon(onPressed:()async{await Clipboard.setData(ClipboardData(text:"${row['quote']}\n——${row['author']}《${row['title']}》"));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制摘句及出处')));},icon:const Icon(Icons.copy),label:const Text('复制')),
            TextButton.icon(onPressed:()=>openPoem(row),icon:const Icon(Icons.menu_book),label:const Text('阅读全诗')),
          ]),
        ])));
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(priority.isNotEmpty)...[
          Text('优先精选 · ${priority.length}条',style:Theme.of(context).textTheme.titleLarge),
          const Text('原文已核验，自动优选，主题相关性未人工审核。'),
          for(final row in priority)excerptCard(row),
        ],
        if(others.isNotEmpty)ExpansionTile(title:Text('更多扩展推荐 · ${others.length}条'),subtitle:const Text('自动筛选，展开浏览'),children:[for(final row in others)excerptCard(row)]),
      ]);
    }),
    FutureBuilder<int>(future:()async{
      await AutoBuilder(store).init();
      return (await store.db.rawQuery('SELECT COUNT(*) AS n FROM auto_scenes WHERE topic=?',[scene.name])).single['n'] as int;
    }(),builder:(context,snapshot){
      final n=snapshot.data??0;
      return OutlinedButton.icon(onPressed:n==0?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>AutoTopicPage(store:store,topic:scene.name,openPoem:openPoem))),icon:const Icon(Icons.auto_awesome),label:Text(n==0?'暂无自动推荐，请先一键构建':'更多自动推荐 · $n 首（未人工审核）'));
    }),
    FilledButton.icon(onPressed:()=>openSearch(scene.name),icon:const Icon(Icons.auto_awesome),label:const Text('围绕此心境继续寻诗')),
  ]));
}

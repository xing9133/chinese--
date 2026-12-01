import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'essay_library.dart';
import 'material_library.dart';
import 'material_page.dart';
import 'seed_poems.dart';
import 'store.dart';
import 'excerpt_page.dart';

class EssayPage extends StatefulWidget {
  const EssayPage({super.key,required this.store,this.initialTopic});
  final PoetryStore store;
  final String? initialTopic;
  @override State<EssayPage> createState()=>_EssayPageState();
}
class _EssayPageState extends State<EssayPage>{
  late Future<EssayLibrary> data;
  String filter='';
  @override void initState(){super.initState();data=EssayLibrary.load();filter=widget.initialTopic??'';}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('诗文入作文')),body:FutureBuilder<EssayLibrary>(future:data,builder:(context,snapshot){
    if(snapshot.hasError)return Center(child:TextButton(onPressed:()=>setState(()=>data=EssayLibrary.load()),child:const Text('作文包校验失败，点击重试')));
    if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
    final lib=snapshot.data!;
    final completed=lib.topics.where((t)=>lib.forTopic(t).length==3).length;
    final topics=lib.topics.where((t)=>t.contains(filter)||lib.forTopic(t).any((e)=>e.title.contains(filter))).toList();
    return ListView(padding:const EdgeInsets.all(16),children:[
      Text('从背诵到表达',style:Theme.of(context).textTheme.headlineSmall),
      Text('试点：$completed / ${lib.topics.length} 个主题完成三篇 · 实际 ${lib.essays.length} 篇原创学习范文'),
      const Text('AI辅助原创示范，待高中语文教师审阅。非真实高考满分作文，不保证考试分数；请学习立意和写法，不整篇套背。离线阅读不调用API。'),
      Card(child:ListTile(leading:const Icon(Icons.auto_stories_outlined),title:const Text('作文素材库'),subtitle:const Text('人物事例 · 历史典故 · 跨主题论证'),trailing:const Icon(Icons.chevron_right),onTap:(){
        try{
          final materials=MaterialLibrary.fromEssays(lib);
          Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>MaterialBrowser(library:materials,openEssay:(ctx,essay)=>Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:essay))))));
        }on FormatException{
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('素材库校验失败，范文仍可阅读')));
        }
      })),
      const SizedBox(height:12),
      TextFormField(initialValue:filter,onChanged:(v)=>setState(()=>filter=v.trim()),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'搜索主题或范文标题')),
      TextButton(onPressed:()=>setState(()=>filter=''),child:const Text('显示全部试点主题')),
      for(final topic in topics)Card(child:ExpansionTile(initiallyExpanded:filter.isNotEmpty||topic==lib.topics.first,title:Text(topic),subtitle:Text('${lib.forTopic(topic).length} / 3 篇'),children:[
        if(lib.forTopic(topic).isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('内容尚未完成审核与编写，暂不提供占位范文。')),
        for(final e in lib.forTopic(topic))ListTile(title:Text(e.title),subtitle:Text('${e.genre} · ${e.hanCount}汉字'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:e)))),
      ])),
      if(topics.isEmpty)const Text('该主题尚未进入试点，可查看全部试点主题。'),
    ]);
  }));
}
class EssayReader extends StatelessWidget {
  const EssayReader({super.key,required this.store,required this.essay});
  final PoetryStore store;
  final StudyEssay essay;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(essay.genre),actions:[
    IconButton(tooltip:'复制范文正文',icon:const Icon(Icons.copy),onPressed:()async{
      await Clipboard.setData(ClipboardData(text:essay.title+'\n\n'+essay.body));
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制学习范文正文')));
    }),
  ]),body:ListView(padding:const EdgeInsets.all(20),children:[
    Text(essay.title,style:Theme.of(context).textTheme.headlineSmall,textAlign:TextAlign.center),
    Text('${essay.topic} · ${essay.hanCount}汉字 · 待教师审阅',textAlign:TextAlign.center),
    const SizedBox(height:16),
    Text('写作立意',style:Theme.of(context).textTheme.titleLarge),Text(essay.thesis),
    const Divider(),
    for(final paragraph in essay.body.split('\n\n'))Padding(padding:const EdgeInsets.only(bottom:16),child:SelectableText('　　'+paragraph,style:const TextStyle(fontSize:18,height:1.85))),
    const Divider(),
    Text('引经据典 · 如何运用',style:Theme.of(context).textTheme.titleLarge),
    for(final r in essay.refs)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      SelectableText(r.source.quote,style:const TextStyle(fontSize:20,height:1.6)),
      Text('${r.source.dynasty} · ${r.source.author}《${r.source.title}》'),
      const Text('引用已匹配内置原作；尚非权威底本校勘。'),
      Text('运用：'+r.use),Text('易错提醒：'+r.caution),
      Wrap(children:[
        TextButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ExcerptPage(store:store,id:r.id,title:r.source.title,author:r.source.author,dynasty:r.source.dynasty,quote:r.source.quote))),child:const Text('摘句详情')),
        TextButton(onPressed:(){
          final p=seedPoems.firstWhere((p)=>p.author==r.source.author&&p.title==r.source.title&&p.content.contains(r.source.quote));
          showDialog<void>(context:context,builder:(_)=>AlertDialog(title:Text(p.title),content:SingleChildScrollView(child:SelectableText(p.content)),actions:[TextButton(onPressed:()=>Navigator.of(context,rootNavigator:true).pop(),child:const Text('关闭'))]));
        },child:const Text('阅读原作')),
      ]),
    ]))),
    if(essay.materials.isNotEmpty)...[
      Text('典故与事例出处',style:Theme.of(context).textTheme.titleLarge),
      for(final m in essay.materials)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(m.name+' · '+m.kind,style:const TextStyle(fontWeight:FontWeight.bold)),
        Text(m.source),Text(m.note),SelectableText(m.url),
      ]))),
    ],
    Text('结构拆解',style:Theme.of(context).textTheme.titleLarge),
    for(var i=0;i<essay.structure.length;i++)Text('${i+1}. ${essay.structure[i]}'),
    const SizedBox(height:12),
    Text('素材迁移',style:Theme.of(context).textTheme.titleLarge),Wrap(spacing:8,children:[for(final t in essay.transfer)Chip(label:Text(t))]),
    const SizedBox(height:12),
    Text('动笔练习',style:Theme.of(context).textTheme.titleLarge),Text(essay.exercise),
    const SizedBox(height:16),
  ]));
}

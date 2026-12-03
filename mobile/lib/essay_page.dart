import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'essay_library.dart';
import 'material_library.dart';
import 'material_page.dart';
import 'seed_poems.dart';
import 'store.dart';
import 'excerpt_page.dart';
import 'writing_study.dart';
import 'writing_widgets.dart';
import 'poetry_transfer_page.dart';
import 'writing_plan_page.dart';
import 'writing_draft_page.dart';
import 'language_training.dart';
import 'language_training_page.dart';
import 'writing_progress_page.dart';

class EssayPage extends StatefulWidget {
  const EssayPage({super.key,required this.store,this.initialTopic});
  final PoetryStore store;
  final String? initialTopic;
  @override State<EssayPage> createState()=>_EssayPageState();
}
class _EssayPageState extends State<EssayPage>{
  late Future<EssayLibrary> data;
  String filter='';
  late final TextEditingController search;
  String genre='';
  WritingStudyStore get study=>WritingStudyStore(widget.store.db);
  @override void initState(){super.initState();data=EssayLibrary.load();filter=widget.initialTopic??'';search=TextEditingController(text:filter);}
  @override void dispose(){search.dispose();super.dispose();}
  void clearFilter(){setState((){search.clear();filter='';genre='';});}
  void openEssay(BuildContext ctx,StudyEssay essay)=>Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:essay)));
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('诗文入作文')),body:FutureBuilder<EssayLibrary>(future:data,builder:(context,snapshot){
    if(snapshot.hasError)return Center(child:TextButton(onPressed:()=>setState(()=>data=EssayLibrary.load()),child:const Text('作文包校验失败，点击重试')));
    if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
    final lib=snapshot.data!;
    final completed=lib.topics.where((t)=>lib.forTopic(t).length==3).length;
    final matches=lib.essays.where((e)=>(genre.isEmpty||e.genre==genre)&&(filter.isEmpty||[e.topic,e.title,e.thesis,...e.transfer].any((v)=>v.contains(filter)))).toList();
    final topics=lib.topics.where((t)=>matches.any((e)=>e.topic==t)).toList();
    return ListView(padding:const EdgeInsets.all(16),keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,children:[
      Text('高考作文学习工作台',style:Theme.of(context).textTheme.headlineSmall),
      Text('${lib.essays.length} 篇完整范文 · $completed / ${lib.topics.length} 个主题 · 三种文体'),
      const SizedBox(height:12),
      Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('开始一次完整写作',style:Theme.of(context).textTheme.titleLarge),
        const Text('审题立意 → 选择诗词与事例 → 拟定提纲 → 独立成文 → 修改反馈'),
        const SizedBox(height:8),
        FilledButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>WritingPlanPage(library:lib,store:widget.store,openEssay:openEssay))),icon:const Icon(Icons.edit_document),label:const Text('从作文题目开始')),
        OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DraftHome(store:widget.store))),icon:const Icon(Icons.history),label:const Text('继续我的作文')),
      ]))),
      Card(child:ListTile(leading:const Icon(Icons.insights),title:const Text('我的写作成长'),subtitle:const Text('学习记录统计 · 专项练习覆盖 · 下一步推荐'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>WritingProgressPage(library:lib,store:widget.store,openEssay:openEssay))))),
      Text('专项学习与素材积累',style:Theme.of(context).textTheme.titleLarge),
      const Text('AI辅助原创示范，待高中语文教师审阅。非真实高考满分作文，不保证考试分数；请学习立意和写法，不整篇套背。离线阅读不调用API。'),
      Card(child:ListTile(leading:const Icon(Icons.auto_stories),title:const Text('作文语言积累与仿写'),subtitle:const Text('开篇 · 结尾 · 段落 · 诗词化用 · 修改训练'),trailing:const Icon(Icons.chevron_right),onTap:(){
        try{
          final language=LanguageLibrary(lib)..validate();
          Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>LanguageTrainingPage(library:language,store:widget.store,openEssay:(ctx,essay)=>Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:essay))))));
        }on FormatException{ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('语言训练内容校验失败，其他作文功能仍可使用')));}
      })),
      Card(child:ListTile(leading:const Icon(Icons.manage_search),title:const Text('作文寻诗 · 一诗多用'),subtitle:const Text('输入题目 · 跨主题迁移 · 避免生搬硬套'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>PoetryTransferPage(library:lib,openEssay:(ctx,essay)=>Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:essay)))))))),
      Card(child:ListTile(leading:const Icon(Icons.bookmarks_outlined),title:const Text('我的作文学习本'),subtitle:const Text('收藏 · 阅读书签 · 摘抄 · 笔记'),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>WritingNotebook(study:study,openItem:(ctx,kind,target)async{
        if(target.startsWith('lang-')){
          try{
            final language=LanguageLibrary(lib)..validate();
            for(final lesson in language.lessons){
              if(lesson.id==target){
                await Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>LanguageLessonPage(library:language,lesson:lesson,store:widget.store,openEssay:(c,e)=>Navigator.push(c,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:e))))));
                return true;
              }
            }
          }on FormatException{return false;}
          return false;
        }
        for(final e in lib.essays){
          if(e.id==target){
            await Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:e)));
            return true;
          }
        }
        try{
          final materials=MaterialLibrary.fromEssays(lib);
          for(final card in materials.cards){
            if(card.id==target){
              await Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>MaterialDetail(card:card,study:study,openEssay:(c,e){Navigator.push(c,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:e)));})));
              return true;
            }
          }
        }on FormatException{return false;}
        return false;
      }))))),
      Card(child:ListTile(leading:const Icon(Icons.auto_stories_outlined),title:const Text('作文素材库'),subtitle:const Text('人物事例 · 历史典故 · 跨主题论证'),trailing:const Icon(Icons.chevron_right),onTap:(){
        try{
          final materials=MaterialLibrary.fromEssays(lib);
          Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>MaterialBrowser(library:materials,study:study,openEssay:(ctx,essay)=>Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:essay))))));
        }on FormatException{
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('素材库校验失败，范文仍可阅读')));
        }
      })),
      const SizedBox(height:12),
      Text('完整范文阅读',style:Theme.of(context).textTheme.titleLarge),
      TextField(controller:search,onChanged:(v)=>setState(()=>filter=v.trim()),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),labelText:'搜索主题、标题、立意或迁移方向',suffixIcon:IconButton(onPressed:clearFilter,icon:const Icon(Icons.clear),tooltip:'清除筛选'))),
      Wrap(spacing:8,children:[for(final g in ['',...EssayLibrary.genres])ChoiceChip(label:Text(g.isEmpty?'全部文体':g),selected:genre==g,onSelected:(_)=>setState(()=>genre=g))]),
      Text('匹配 ${matches.length} 篇范文'),
      for(final topic in topics)Card(child:ExpansionTile(key:ValueKey('$topic|$filter|$genre'),initiallyExpanded:filter.isNotEmpty||genre.isNotEmpty||topic==lib.topics.first,title:Text(topic),subtitle:Text('${matches.where((e)=>e.topic==topic).length} 篇匹配'),children:[
        if(lib.forTopic(topic).isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('内容尚未完成审核与编写，暂不提供占位范文。')),
        for(final e in matches.where((e)=>e.topic==topic))ListTile(title:Text(e.title),subtitle:Text('${e.genre} · ${e.hanCount}汉字'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:widget.store,essay:e)))),
      ])),
      if(topics.isEmpty)const Text('没有匹配的范文，请更换关键词或清除筛选。'),
    ]);
  }));
}
class EssayReader extends StatefulWidget {
  const EssayReader({super.key,required this.store,required this.essay});
  final PoetryStore store;
  final StudyEssay essay;
  @override State<EssayReader> createState()=>_EssayReaderState();
}
class _EssayReaderState extends State<EssayReader>{
  StudyEssay get essay=>widget.essay;
  PoetryStore get store=>widget.store;
  WritingStudyStore get study=>WritingStudyStore(store.db);
  late final paragraphs=essay.body.split('\n\n');
  late final anchors=List.generate(paragraphs.length,(_)=>GlobalKey());
  int? position;
  bool saving=false;
  double readingSize=18,readingHeight=1.85;
  void readingSettings()=>showModalBottomSheet<void>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>SafeArea(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('阅读设置',style:Theme.of(ctx).textTheme.titleLarge),
    Text('字号：'+readingSize.round().toString()),
    Slider(value:readingSize,min:16,max:26,divisions:5,onChanged:(v){setState(()=>readingSize=v);update((){});}),
    Text('行距：'+readingHeight.toStringAsFixed(2)),
    Slider(value:readingHeight,min:1.4,max:2.2,divisions:8,onChanged:(v){setState(()=>readingHeight=v);update((){});}),
    TextButton(onPressed:(){setState((){readingSize=18;readingHeight=1.85;});update((){});},child:const Text('恢复默认')),
    const Text('设置仅用于本次阅读。'),
  ])))));
  @override void initState(){super.initState();loadPosition();}
  Future<void> loadPosition()async{
    try{final r=await study.get('progress',essay.id);if(mounted)setState(()=>position=r==null?null:int.tryParse(r['content'] as String));}catch(_){if(mounted)notify('阅读书签读取失败');}
  }
  void notify(String message){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));}
  Future<void> savePosition(int i)async{
    if(saving)return;setState(()=>saving=true);
    try{await study.save('progress',essay.id,essay.title,content:i.toString());if(mounted){setState(()=>position=i);notify('已保存阅读书签');}}
    catch(_){if(mounted)notify('书签保存失败');}finally{if(mounted)setState(()=>saving=false);}
  }
  Future<void> saveExcerpt(String text)async{
    try{final old=await study.get('excerpt',essay.id,text);if(old==null)await study.save('excerpt',essay.id,essay.title,content:text);if(mounted)notify(old==null?'已摘抄到学习本':'这段已收藏');}catch(_){if(mounted)notify('摘抄保存失败');}
  }
  Future<void> note()async{
    try{final old=await study.get('note',essay.id);if(!mounted)return;final value=await editWritingNote(context,old?['note'] as String? ?? '');if(value==null||!mounted)return;if(value.isEmpty){notify('请输入笔记，删除请在学习本操作');return;}await study.save('note',essay.id,essay.title,note:value);if(mounted)notify('笔记已保存');}catch(_){if(mounted)notify('笔记保存失败');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(essay.genre),actions:[
    WritingFavoriteButton(study:study,kind:'essay',target:essay.id,title:essay.title),
    IconButton(tooltip:'个人笔记',icon:const Icon(Icons.edit_note),onPressed:note),
    PopupMenuButton<String>(tooltip:'更多阅读操作',onSelected:(v)async{
      if(v=='settings'){readingSettings();return;}
      if(v!='copy')return;
      await Clipboard.setData(ClipboardData(text:essay.title+'\n\n'+essay.body));
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制学习范文正文')));
    },itemBuilder:(_)=>const [PopupMenuItem(value:'settings',child:Text('字号与行距')),PopupMenuItem(value:'copy',child:Text('复制范文正文'))]),
  ]),body:SingleChildScrollView(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text(essay.title,style:Theme.of(context).textTheme.headlineSmall,textAlign:TextAlign.center),
    Text('${essay.topic} · ${essay.hanCount}汉字 · 待教师审阅',textAlign:TextAlign.center),
    const SizedBox(height:16),
    Text('写作立意',style:Theme.of(context).textTheme.titleLarge),Text(essay.thesis),
    const Divider(),
    if(position!=null)TextButton.icon(onPressed:(){
      final i=position!.clamp(0,paragraphs.length-1).toInt();
      final target=anchors[i].currentContext;
      if(target!=null)Scrollable.ensureVisible(target,duration:const Duration(milliseconds:300));
    },icon:const Icon(Icons.bookmark),label:Text('继续阅读 · 第 '+(position!+1).toString()+' 段')),
    for(var i=0;i<paragraphs.length;i++)Padding(key:anchors[i],padding:const EdgeInsets.only(bottom:16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      SelectableText('　　'+paragraphs[i],style:TextStyle(fontSize:readingSize,height:readingHeight)),
      Wrap(alignment:WrapAlignment.end,children:[
        TextButton(onPressed:()=>saveExcerpt(paragraphs[i]),child:const Text('摘抄本段')),
        TextButton(onPressed:saving?null:()=>savePosition(i),child:Text(position==i?'已标记此处':'标记读到这里')),
      ]),
    ])),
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
    FilledButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DraftEditor(store:store,initialPrompt:essay.exercise))),icon:const Icon(Icons.edit),label:const Text('根据本篇练习独立写作')),
    OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>PoetryTransferPage(initialTopic:essay.topic,openEssay:(ctx,e)=>Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>EssayReader(store:store,essay:e)))))),icon:const Icon(Icons.manage_search),label:const Text('寻找同主题诗词与迁移指导')),
    const SizedBox(height:16),
  ])));
}

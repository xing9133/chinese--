import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'essay_library.dart';
import 'language_training.dart';
import 'seed_poems.dart';
import 'store.dart';
import 'writing_study.dart';
import 'writing_widgets.dart';
import 'writing_draft_page.dart';

typedef OpenLanguageEssay=void Function(BuildContext,StudyEssay);
class LanguageTrainingPage extends StatefulWidget{
  const LanguageTrainingPage({super.key,required this.library,required this.store,required this.openEssay});
  final LanguageLibrary library;
  final PoetryStore store;
  final OpenLanguageEssay openEssay;
  @override State<LanguageTrainingPage> createState()=>_LanguageTrainingPageState();
}
class _LanguageTrainingPageState extends State<LanguageTrainingPage>{
  String query='',category='',topic='';
  bool unpracticed=false;
  final controller=TextEditingController();
  late Future<List<Map<String,Object?>>> progress;
  WritingStudyStore get study=>WritingStudyStore(widget.store.db);
  @override void initState(){super.initState();progress=study.rows(kind:'practice');}
  @override void dispose(){controller.dispose();super.dispose();}
  Future<void> open(LanguageLesson lesson)async{
    await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>LanguageLessonPage(library:widget.library,lesson:lesson,store:widget.store,openEssay:widget.openEssay)));
    if(mounted)setState(()=>progress=study.rows(kind:'practice'));
  }
  @override Widget build(BuildContext context){
    final lib=widget.library;
    final topics=lib.lessons.map((l)=>l.topic).toSet().toList()..sort();
    final candidates=lib.search(query,category:category).where((l)=>topic.isEmpty||l.topic==topic).toList();
    return Scaffold(appBar:AppBar(title:const Text('作文语言训练')),body:FutureBuilder<List<Map<String,Object?>>>(future:progress,builder:(context,snapshot){
      final saved=(snapshot.data??[]).map((r)=>r['target']).toSet();
      final rows=candidates.where((l)=>!unpracticed||!saved.contains(l.id)).toList();
      return ListView(padding:const EdgeInsets.all(16),keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,children:[
        Text('读一段，练一种写法',style:Theme.of(context).textTheme.headlineSmall),
        Text('${lib.lessons.length} 个训练单元 · ${languageCategories.length} 类写作能力'),
        if(snapshot.hasError)TextButton(onPressed:()=>setState(()=>progress=study.rows(kind:'practice')),child:const Text('练习记录读取失败，重试')),
        if(snapshot.hasData)Text('已有本地练习 ${lib.lessons.where((l)=>saved.contains(l.id)).length} / ${lib.lessons.length} 项（仅记录保存，不代表掌握）'),
        const Text('原创教学例句及已有原创范文选段，待语文教师审阅；不是高考满分作文原文。离线训练无需AI。'),
        const SizedBox(height:12),
        TextField(controller:controller,onChanged:(v)=>setState(()=>query=v),decoration:InputDecoration(labelText:'搜索写法、主题或诗句',prefixIcon:const Icon(Icons.search),suffixIcon:IconButton(icon:const Icon(Icons.clear),onPressed:()=>setState((){controller.clear();query='';})))),
        Wrap(spacing:8,children:[for(final c in ['',...languageCategories])ChoiceChip(label:Text(c.isEmpty?'全部':c),selected:category==c,onSelected:(_)=>setState(()=>category=c))]),
        DropdownButton<String>(isExpanded:true,value:topic,items:[const DropdownMenuItem(value:'',child:Text('全部写作主题')),for(final t in topics)DropdownMenuItem(value:t,child:Text(t))],onChanged:(v)=>setState(()=>topic=v??'')),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('仅显示尚未保存练习的单元'),value:unpracticed,onChanged:snapshot.hasData?(v)=>setState(()=>unpracticed=v):null),
        TextButton.icon(onPressed:()=>setState((){controller.clear();query='';category='';topic='';unpracticed=false;}),icon:const Icon(Icons.clear_all),label:const Text('清除全部筛选')),
        Text('当前筛选：${rows.length} 个训练单元'),
        if(rows.isEmpty)const Text('没有匹配的训练，试试其他关键词。'),
        for(final l in rows)Card(child:ListTile(title:Text(l.title),subtitle:Text(l.category+' · '+l.topic),leading:Icon(saved.contains(l.id)?Icons.check_circle_outline:Icons.edit_outlined),trailing:const Icon(Icons.chevron_right),onTap:()=>open(l))),
      ]);
    }));
  }
}

class LanguageLessonPage extends StatefulWidget{
  const LanguageLessonPage({super.key,required this.library,required this.lesson,required this.store,required this.openEssay});
  final LanguageLibrary library;
  final LanguageLesson lesson;
  final PoetryStore store;
  final OpenLanguageEssay openEssay;
  @override State<LanguageLessonPage> createState()=>_LanguageLessonPageState();
}
class _LanguageLessonPageState extends State<LanguageLessonPage>{
  final answer=TextEditingController();
  bool busy=true,revealed=false,loadFailed=false;
  String status='',lastSaved='';
  final checked=<int>{};
  LanguageLesson get lesson=>widget.lesson;
  WritingStudyStore get study=>WritingStudyStore(widget.store.db);
  @override void initState(){super.initState();revealed=lesson.before.isEmpty;load();}
  @override void dispose(){answer.dispose();super.dispose();}
  Future<void> load()async{
    try{
      final old=await study.get('practice',lesson.id);
      if(!mounted)return;
      setState((){lastSaved=old?['content'] as String? ??'';answer.text=lastSaved;loadFailed=false;status='';});
    }catch(_){if(mounted)setState((){loadFailed=true;status='读取失败，请重试；暂不允许覆盖旧练习。';});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    final value=answer.text.trim();
    if(busy||loadFailed||value.isEmpty||value.length>3000)return;
    setState(()=>busy=true);
    try{await study.save('practice',lesson.id,lesson.title,content:value);if(mounted)setState((){lastSaved=value;status='已保存本机学习本；本单元保留最近一次练习。';});}
    catch(_){if(mounted)setState(()=>status='练习保存失败，原有记录不受影响。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> collect()async{
    final example=widget.library.exampleFor(lesson);
    try{
      if(await study.get('excerpt',lesson.id,example)==null){
        await study.save('excerpt',lesson.id,lesson.title,content:example);
      }
      if(mounted)setState(()=>status='示范已摘抄到作文学习本。');
    }catch(_){if(mounted)setState(()=>status='摘抄失败');}
  }
  Future<void> exit()async{
    if(busy)return;
    if(answer.text.trim()==lastSaved){Navigator.pop(context);return;}
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('本次练习尚未保存'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('继续练习')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('放弃修改'))]));
    if(yes==true&&mounted)Navigator.pop(context);
  }
  @override Widget build(BuildContext context){
    final l=lesson,example=widget.library.exampleFor(lesson),poem=l.poem,essay=widget.library.essayFor(l);
    return PopScope(canPop:!busy&&answer.text.trim()==lastSaved,onPopInvokedWithResult:(didPop,_){if(!didPop&&!busy)exit();},child:Scaffold(appBar:AppBar(title:Text(l.category),leading:IconButton(icon:const Icon(Icons.arrow_back),onPressed:busy?null:exit),actions:[WritingFavoriteButton(study:study,kind:'language',target:l.id,title:l.title)]),body:ListView(padding:const EdgeInsets.all(20),children:[
      Text(l.title,style:Theme.of(context).textTheme.headlineSmall),Text(l.topic),
      if(l.before.isNotEmpty)...[
        const SizedBox(height:12),Text('修改前 · 请先独立尝试',style:Theme.of(context).textTheme.titleLarge),SelectableText(l.before),
      ],
      if(revealed)...[
        const SizedBox(height:12),Text(essay==null?'原创教学示范':'范文选段 · 《${essay.title}》',style:Theme.of(context).textTheme.titleLarge),
        SelectableText(example,style:const TextStyle(fontSize:18,height:1.8)),
        Text('写法拆解',style:Theme.of(context).textTheme.titleMedium),Text(l.technique),
        TextButton.icon(onPressed:busy?null:collect,icon:const Icon(Icons.bookmark_add_outlined),label:const Text('摘抄示范到学习本')),
      ],
      if(poem!=null)ExpansionTile(title:const Text('对应诗句及内置原文'),children:[
        SelectableText(poem.quote),Text('${poem.dynasty} · ${poem.author}《${poem.title}》'),
        SelectableText(seedPoems.firstWhere((p)=>p.author==poem.author&&p.title==poem.title&&p.content.contains(poem.quote)).content),
        const Text('内置原文匹配不等于权威底本校勘。'),
      ]),
      if(essay!=null)OutlinedButton.icon(onPressed:()=>widget.openEssay(context,essay),icon:const Icon(Icons.menu_book),label:const Text('阅读完整学习范文')),
      const Divider(),Text('动笔练习',style:Theme.of(context).textTheme.titleLarge),Text(l.task),
      TextField(controller:answer,enabled:!busy&&!loadFailed,minLines:5,maxLines:12,maxLength:3000,onChanged:(_)=>setState((){checked.clear();status='';}),decoration:const InputDecoration(border:OutlineInputBorder(),hintText:'使用自己的经历和表达，不照抄示范。')),
      if(!revealed)OutlinedButton(onPressed:()=>setState(()=>revealed=true),child:const Text('查看参考修改与写法拆解')),
      Text('自我检查（非自动评分）',style:Theme.of(context).textTheme.titleMedium),
      for(var i=0;i<l.checks.length;i++)CheckboxListTile(contentPadding:EdgeInsets.zero,title:Text(l.checks[i]),value:checked.contains(i),onChanged:(v)=>setState((){if(v==true){checked.add(i);}else{checked.remove(i);}})),
      if(loadFailed)TextButton(onPressed:busy?null:()async{setState(()=>busy=true);await load();},child:const Text('重新读取练习')),
      FilledButton.icon(onPressed:busy||loadFailed||answer.text.trim().isEmpty?null:save,icon:const Icon(Icons.save),label:const Text('保存本次练习')),
      if(busy)const LinearProgressIndicator(),
      if(status.isNotEmpty)Text(status),
      OutlinedButton.icon(onPressed:busy||answer.text.trim().isEmpty?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DraftEditor(store:widget.store,initialPrompt:l.task,initialTitle:l.title,initialBody:answer.text.trim()))),icon:const Icon(Icons.edit),label:const Text('带入作文编辑器继续练习')),
      const Text('短段练习与整篇作文评分不同。转入编辑器后可以扩写成完整作文再请求AI批改。'),
    ])));
  }
}

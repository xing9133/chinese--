import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ai.dart';
import 'ai_usage.dart';
import 'store.dart';
import 'writing_drafts.dart';
import 'writing_review.dart';

class DraftHome extends StatefulWidget{
  const DraftHome({super.key,required this.store,this.initialPrompt=''});
  final PoetryStore store;
  final String initialPrompt;
  @override State<DraftHome> createState()=>_DraftHomeState();
}
class _DraftHomeState extends State<DraftHome>{
  DraftStore get drafts=>DraftStore(widget.store.db);
  late Future<List<Map<String,Object?>>> data;
  @override void initState(){super.initState();data=drafts.rows();}
  void reload()=>setState(()=>data=drafts.rows());
  Future<void> open([Map<String,Object?>? row])async{
    await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DraftEditor(store:widget.store,initial:row,initialPrompt:widget.initialPrompt)));
    if(mounted)reload();
  }
  Future<void> remove(String id)async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('删除这篇作文及全部历史版本？'),content:const Text('此操作不可撤销。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('删除'))]));
    if(yes!=true||!mounted)return;
    try{await drafts.deleteDraft(id);if(mounted)reload();}catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('删除失败')));}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('我的作文与成长记录')),floatingActionButton:FloatingActionButton.extended(onPressed:()=>open(),icon:const Icon(Icons.add),label:const Text('新建作文')),body:FutureBuilder<List<Map<String,Object?>>>(future:data,builder:(context,snapshot){
    if(snapshot.hasError)return Center(child:TextButton(onPressed:reload,child:const Text('读取失败，重试')));
    if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
    final rows=snapshot.data!,groups=<String,List<Map<String,Object?>>>{};
    for(final r in rows){groups.putIfAbsent(r['draft_id'] as String,()=>[]).add(r);}
    return ListView(padding:const EdgeInsets.fromLTRB(16,16,16,90),children:[
      Text('作文 ${groups.length} 篇 · 保存版本 ${rows.length} 个 · 已有AI反馈版本 ${rows.where((r)=>(r['review'] as String).isNotEmpty).length} 个',style:Theme.of(context).textTheme.titleLarge),
      const Text('本机保存，手动保存形成历史版本。批改是学习建议，不是正式阅卷；不会自动覆盖原文。个人备份包含作文、提纲及反馈，请妥善保管。'),
      if(groups.isEmpty)const Padding(padding:EdgeInsets.all(20),child:Text('还没有作文，可以新建一篇开始练习。')),
      for(final entry in groups.entries)Card(child:ListTile(title:Text(entry.value.first['title'] as String),subtitle:Text('${entry.value.length} 个版本 · ${entry.value.where((r)=>(r['review'] as String).isNotEmpty).length} 个已批改\n${entry.value.first['created_at']}'),onTap:()=>open(entry.value.first),trailing:IconButton(icon:const Icon(Icons.delete_outline),tooltip:'删除全部版本',onPressed:()=>remove(entry.key)))),
    ]);
  }));
}

class DraftEditor extends StatefulWidget{
  const DraftEditor({super.key,required this.store,this.initial,this.initialPrompt='',this.initialTitle='',this.initialBody='',this.initialPlan=''});
  final PoetryStore store;
  final Map<String,Object?>? initial;
  final String initialPrompt,initialTitle,initialBody,initialPlan;
  @override State<DraftEditor> createState()=>_DraftEditorState();
}
class _DraftEditorState extends State<DraftEditor>{
  late final String draft=widget.initial?['draft_id'] as String? ??newDraftId();
  late final title=TextEditingController(text:widget.initial?['title'] as String? ??widget.initialTitle);
  late final prompt=TextEditingController(text:widget.initial?['prompt'] as String? ??widget.initialPrompt);
  late final body=TextEditingController(text:widget.initial?['body'] as String? ??widget.initialBody);
  late final String plan=widget.initial?['plan'] as String? ??widget.initialPlan;
  late Map<String,Object?>? saved=widget.initial;
  bool busy=false;
  String status='';
  List<QuoteCheck>? quotes;
  DraftStore get drafts=>DraftStore(widget.store.db);
  bool get dirty=>saved==null?(title.text.trim().isNotEmpty||body.text.trim().isNotEmpty||prompt.text.trim().isNotEmpty||plan.isNotEmpty):
    title.text.trim()!=saved!['title']||prompt.text!=saved!['prompt']||body.text!=saved!['body']||plan!=(saved!['plan']??'');
  Map<String,Object?>? get feedback{
    if(dirty||saved==null||(saved!['review'] as String).isEmpty)return null;
    try{return validateEssayReview(jsonDecode(saved!['review'] as String),body.text,hasPrompt:prompt.text.trim().isNotEmpty);}catch(_){return null;}
  }
  @override void dispose(){title.dispose();prompt.dispose();body.dispose();super.dispose();}
  void changed(String _)=>setState((){quotes=null;status='';});
  bool valid()=>title.text.trim().isNotEmpty&&body.text.trim().isNotEmpty&&title.text.length<=120&&prompt.text.length<=2000&&body.text.length<=12000&&plan.length<=maxWritingPlanLength;
  Future<Map<String,Object?>> persist()async{
    if(!valid())throw const FormatException('请输入标题及正文，并遵守长度限制');
    final row=await drafts.save(draft,title.text,prompt.text,body.text,plan:plan);
    if(mounted)setState(()=>saved=row);
    return row;
  }
  Future<void> save()async{
    if(busy)return;
    setState(()=>busy=true);
    try{await persist();if(mounted)setState(()=>status='已保存本机版本');}
    catch(_){if(mounted)setState(()=>status='保存失败，请检查标题、正文及长度');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> review()async{
    if(busy||!valid())return;
    setState(()=>busy=true);
    try{
      final config=await ProviderConfig.load();
      if(!mounted)return;
      if(config==null){setState(()=>status='请先在我的 → AI接口设置配置文本模型。');return;}
      final approved=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('联网批改当前作文？'),content:Text('题目和完整正文将发送至 ${config.endpoint.host}，可能产生一次API费用。请删除姓名、学校等个人信息。成功后保存反馈；原文不会改变。同一版本重新批改会替换旧反馈。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认批改'))]));
      if(approved!=true||!mounted)return;
      final row=await persist();
      final result=await reviewEssay(widget.store,config,row['prompt'] as String,row['body'] as String);
      final raw=jsonEncode(result);
      await drafts.saveReview(row,raw,config.model.trim());
      if(mounted)setState((){saved={...row,'review':raw,'review_model':config.model.trim()};status='已保存AI学习反馈，请自行核对。';});
    }on DailyLimitReached{if(mounted)setState(()=>status='达到文本AI每日上限，已保存原文。');}
    catch(_){if(mounted)setState(()=>status='批改失败或结果无效，可能已计费；原有反馈和已保存正文不受影响。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> history()async{
    if(busy)return;
    try{
      final rows=await drafts.rows(draft:draft);
      if(!mounted)return;
      await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>RevisionHistory(rows:rows)));
    }catch(_){if(mounted)setState(()=>status='历史记录读取失败');}
  }
  Future<void> exit()async{
    if(busy)return;
    if(!dirty){Navigator.pop(context);return;}
    final discard=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('有未保存的编辑'),content:const Text('返回会丢弃本次未保存的修改，历史版本不会删除。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('继续编辑')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('放弃本次修改'))]));
    if(discard==true&&mounted)Navigator.pop(context);
  }
  @override Widget build(BuildContext context){
    final report=feedback;
    return PopScope(canPop:!dirty&&!busy,onPopInvokedWithResult:(didPop,_){if(!didPop&&!busy)exit();},child:Scaffold(appBar:AppBar(title:const Text('作文练习与批改'),leading:IconButton(icon:const Icon(Icons.arrow_back),onPressed:busy?null:exit),actions:[IconButton(icon:const Icon(Icons.save_outlined),tooltip:'保存版本',onPressed:busy||!valid()?null:save),IconButton(icon:const Icon(Icons.history),tooltip:'历史版本',onPressed:busy?null:history)]),body:ListView(padding:const EdgeInsets.all(16),keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,children:[
      const Text('每次手动保存保留一个版本。正文按换行分段；批改最多返回15条有原文依据的代表性意见。'),
      TextField(controller:title,enabled:!busy,maxLength:120,onChanged:changed,decoration:const InputDecoration(labelText:'作文标题')),
      TextField(controller:prompt,enabled:!busy,maxLength:2000,minLines:2,maxLines:5,onChanged:changed,decoration:const InputDecoration(labelText:'原作文题目或材料（可选）',helperText:'无题目不评价审题与立意分项')),
      if(plan.isNotEmpty)Card(child:ExpansionTile(title:const Text('本次写作提纲与选用素材'),subtitle:const Text('随保存版本保留，不计入正文或批改内容'),children:[Padding(padding:const EdgeInsets.all(12),child:SelectableText(plan)),TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:plan)),icon:const Icon(Icons.copy),label:const Text('复制提纲'))])),
      TextField(controller:body,enabled:!busy,maxLength:12000,minLines:8,maxLines:20,style:const TextStyle(fontSize:17,height:1.7),scrollPadding:const EdgeInsets.all(32),keyboardType:TextInputType.multiline,onChanged:changed,decoration:const InputDecoration(border:OutlineInputBorder(),labelText:'我的作文正文')),
      Text('汉字 ${RegExp(r'[一-鿿]').allMatches(body.text).length} · ${essayParagraphs(body.text).length} 段 · ${dirty?'未保存':'已保存'}'),
      Wrap(spacing:8,children:[
        FilledButton.icon(onPressed:busy||!valid()?null:save,icon:const Icon(Icons.save),label:const Text('保存版本')),
        OutlinedButton.icon(onPressed:busy||body.text.trim().isEmpty?null:()=>setState(()=>quotes=checkEssayQuotes(body.text)),icon:const Icon(Icons.fact_check_outlined),label:const Text('离线引用核查')),
        FilledButton.tonalIcon(onPressed:busy||!valid()?null:review,icon:const Icon(Icons.auto_awesome),label:const Text('AI逐段批改')),
      ]),
      if(busy)const LinearProgressIndicator(),
      if(status.isNotEmpty)Text(status),
      if(quotes!=null)...[
        const Divider(),Text('引用核查',style:Theme.of(context).textTheme.titleLarge),
        const Text('仅检查中文双引号或直角引号中的连续文字，与内置诗文比对（忽略标点与空白）。未匹配不等于错误；不判断作者归属是否写对，也不核查无引号引用。'),
        if(quotes!.isEmpty)const Text('未发现符合范围的带引号片段。'),
        for(final q in quotes!)Card(child:ListTile(title:Text(q.quote),subtitle:Text(q.matches.isEmpty?'内置诗文未匹配，请核查是否为普通对话、异文或未收录作品。':q.matches.map((p)=>p.author+'《'+p.title+'》').join('；')+' · 候选原文匹配，需自行核对出处。'))),
      ],
      if(report!=null)ReviewPanel(report:report,model:saved!['review_model'] as String),
      if(dirty&&saved!=null&&(saved!['review'] as String).isNotEmpty)const Text('正文已修改，旧反馈仅在历史版本中查看，不套用旧评分。'),
    ])));
  }
}

class ReviewPanel extends StatelessWidget{
  const ReviewPanel({super.key,required this.report,required this.model});
  final Map<String,Object?> report;
  final String model;
  @override Widget build(BuildContext context){
    final scores=Map<String,int>.from(report['scores'] as Map);
    final total=scores.values.fold<int>(0,(a,b)=>a+b);
    final issues=report['issues'] as List;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Divider(),Text('AI参考评价',style:Theme.of(context).textTheme.titleLarge),
      Text('模型：$model · 自定义练习量表 $total / ${scores.length*12} · 非正式高考阅卷'),
      for(final e in scores.entries)Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${reviewDimensions[e.key]}：${e.value}/12'),LinearProgressIndicator(value:e.value/12)])),
      Text('总评：${report['summary']}'),Text('优点：${report['strength']}'),Text('优先训练：${report['priority']}'),
      Text('原文与局部修改对照 · ${issues.length} 条',style:Theme.of(context).textTheme.titleLarge),
      if(issues.isEmpty)const Text('本次未返回具体问题，不代表全文没有问题。'),
      for(final raw in issues)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('第 ${raw['paragraph']} 段 · ${raw['category']}',style:const TextStyle(fontWeight:FontWeight.bold)),
        SelectableText('原文：${raw['evidence']}'),Text('问题：${raw['reason']}'),Text('建议：${raw['suggestion']}'),
        SelectableText('修改示范：${raw['revision']}'),
        TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:raw['revision'] as String)),icon:const Icon(Icons.copy),label:const Text('复制局部示范（不替换原文）')),
      ]))),
      const Text('AI可能误判，评分和建议均需人工核对。'),
    ]);
  }
}

class RevisionHistory extends StatefulWidget{
  const RevisionHistory({super.key,required this.rows});
  final List<Map<String,Object?>> rows;
  @override State<RevisionHistory> createState()=>_RevisionHistoryState();
}
class _RevisionHistoryState extends State<RevisionHistory>{
  int a=0,b=1;
  Widget version(Map<String,Object?> row){
    Map<String,Object?>? report;
    try{if((row['review'] as String).isNotEmpty)report=validateEssayReview(jsonDecode(row['review'] as String),row['body'] as String,hasPrompt:(row['prompt'] as String).trim().isNotEmpty);}catch(_){}
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(row['title'] as String,style:Theme.of(context).textTheme.titleLarge),Text(row['created_at'] as String),
      SelectableText('题目：'+(row['prompt'] as String)),
      if((row['plan'] as String? ??'').isNotEmpty)ExpansionTile(title:const Text('此版本的写作提纲'),children:[Padding(padding:const EdgeInsets.all(12),child:SelectableText(row['plan'] as String)),TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:row['plan'] as String)),icon:const Icon(Icons.copy),label:const Text('复制历史提纲'))]),
      SelectableText(row['body'] as String),
      TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:row['body'] as String)),icon:const Icon(Icons.copy),label:const Text('复制此历史正文')),
      if(report!=null)ReviewPanel(report:report,model:row['review_model'] as String),
    ]);
  }
  @override Widget build(BuildContext context){
    final rows=widget.rows;
    return Scaffold(appBar:AppBar(title:const Text('历史版本对照')),body:rows.isEmpty?const Center(child:Text('还没有保存版本')):ListView(padding:const EdgeInsets.all(16),children:[
      const Text('按保存时间排列。选择两个快照上下对照；AI分数变化不等同于真实能力提升。'),
      DropdownButton<int>(isExpanded:true,value:a,items:[for(var i=0;i<rows.length;i++)DropdownMenuItem(value:i,child:Text('版本 ${rows.length-i} · ${rows[i]['created_at']}'))],onChanged:(v){if(v!=null)setState(()=>a=v);}),
      version(rows[a]),
      if(rows.length>1)...[
        const Divider(),
        DropdownButton<int>(isExpanded:true,value:b,items:[for(var i=0;i<rows.length;i++)DropdownMenuItem(value:i,child:Text('版本 ${rows.length-i} · ${rows[i]['created_at']}'))],onChanged:(v){if(v!=null)setState(()=>b=v);}),
        version(rows[b]),
      ],
    ]));
  }
}

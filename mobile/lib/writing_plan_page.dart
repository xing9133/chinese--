import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ai.dart';
import 'ai_usage.dart';
import 'essay_library.dart';
import 'material_library.dart';
import 'material_page.dart';
import 'poetry_transfer.dart';
import 'poetry_transfer_page.dart';
import 'store.dart';
import 'writing_study.dart';
import 'writing_plan.dart';
import 'writing_plan_ai.dart';
import 'writing_draft_page.dart';

class WritingPlanPage extends StatefulWidget {
  const WritingPlanPage({super.key,required this.library,required this.store,required this.openEssay});
  final EssayLibrary library;
  final PoetryStore store;
  final OpenRelatedEssay openEssay;
  @override State<WritingPlanPage> createState()=>_WritingPlanPageState();
}
class _WritingPlanPageState extends State<WritingPlanPage>{
  final prompt=TextEditingController();
  late final Future<WritingPlanLibrary> data;
  String selected='',status='';
  bool busy=false,analyzed=false;
  List<AngleHit> offline=[];
  List<AiWritingAngle> ai=[];
  final poemIds=<String>{},materialIds=<String>{};
  @override void initState(){super.initState();data=Future.sync((){
    MaterialLibrary? materials;
    try{materials=MaterialLibrary.fromEssays(widget.library);}on FormatException{materials=null;}
    return WritingPlanLibrary(widget.library,TransferLibrary.fromEssays(widget.library),materials);
  });}
  @override void dispose(){prompt.dispose();super.dispose();}
  void clearResult(){selected='';status='';analyzed=false;offline=[];ai=[];poemIds.clear();materialIds.clear();}
  void choose(String topic)=>setState((){selected=topic;poemIds.clear();materialIds.clear();});
  void analyze(WritingPlanLibrary lib){
    FocusScope.of(context).unfocus();
    setState((){clearResult();analyzed=true;offline=lib.analyze(prompt.text);});
  }
  Future<void> askAi(WritingPlanLibrary lib)async{
    final input=prompt.text.trim();
    if(busy||input.isEmpty)return;
    setState(()=>busy=true);
    try{
      final config=await ProviderConfig.load();
      if(!mounted)return;
      if(config==null){setState(()=>status='请先在我的 → AI接口设置中配置文本模型（支持DeepSeek等兼容接口）。');return;}
      final approved=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('联网辅助审题？'),content:Text('将当前作文题目及本地可选主题发送至 ${config.endpoint.host}，可能产生一次文本API费用。请勿输入姓名等隐私。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认调用'))]));
      if(approved!=true||!mounted)return;
      final rows=await analyzeWritingAI(widget.store,config,input,lib.topics);
      if(!mounted||input!=prompt.text.trim())return;
      setState((){ai=rows;analyzed=true;status=rows.isEmpty?'未取得符合本地主题与材料原文约束的结果，可继续使用离线模式。':'AI立意待核对，请自行确认是否符合题意。';});
    }on DailyLimitReached{if(mounted)setState(()=>status='已达文本AI每日上限，离线功能仍可用。');}
    catch(_){if(mounted)setState(()=>status='AI审题失败，可能已计费，离线结果仍保留。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  String planText(WritingPlanLibrary lib){
    final guide=writingAngles[selected];
    final aiAngle=ai.where((a)=>a.topic==selected).firstOrNull;
    final lines=<String>['作文练习计划','题目：'+prompt.text.trim(),'立意方向：'+selected,
      if(aiAngle!=null)...['AI建议（待核对）：'+aiAngle.claim,'材料依据：'+aiAngle.evidence,'边界：'+aiAngle.boundary],
      if(guide!=null)...['参考中心论点：'+guide.claim,'参考标题：'+guide.title,'开篇训练：'+guide.opening,...guide.points.map((p)=>'分论点训练：'+p),'结尾训练：'+guide.ending,'审题边界：'+guide.boundary],
      '选用诗词：',
      for(final m in lib.poemMatches(selected))if(poemIds.contains(m.card.id))'${m.card.source.quote} ——${m.card.source.author}《${m.card.source.title}》\n联系：${m.use.bridge}\n误用提醒：${m.use.caution}',
      '选用事例：',
      for(final m in lib.materialMatches(selected))if(materialIds.contains(m.card.id))'${m.card.source.name}（${m.card.source.kind}）\n${m.card.guide.summary}\n运用：${m.use.paragraph}\n出处：${m.card.source.source}\n${m.card.source.url}\n边界：${m.card.source.note}',
      '请独立成文，参考提纲不等于材料作文标准答案。'];
    return lines.join('\n');
  }
  Future<void> copyPlan(WritingPlanLibrary lib)async{
    await Clipboard.setData(ClipboardData(text:planText(lib)));
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制写作练习计划')));
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('作文审题与立意')),body:FutureBuilder<WritingPlanLibrary>(future:data,builder:(context,snapshot){
    if(snapshot.hasError)return const Center(child:Text('诗词指导库校验失败，请返回后重试。'));
    if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
    final lib=snapshot.data!;
    final guide=writingAngles[selected];
    final poems=lib.poemMatches(selected),materials=lib.materialMatches(selected),essays=lib.essayMatches(selected);
    return ListView(padding:const EdgeInsets.all(16),children:[
      Text('先读懂题，再寻找素材',style:Theme.of(context).textTheme.headlineSmall),
      const Text('离线结果只提示命中的立意方向，不理解反讽、否定和复杂语境。请核对题目限制、材料关系和文体要求；参考提纲不是标准答案。'),
      if(lib.materials==null)const Text('事例库校验失败，诗词及范文功能仍可使用。'),
      const SizedBox(height:12),
      TextField(controller:prompt,enabled:!busy,minLines:4,maxLines:8,maxLength:2000,onChanged:(_)=>setState(clearResult),decoration:const InputDecoration(border:OutlineInputBorder(),labelText:'作文题目或材料')),
      Wrap(spacing:8,children:[
        for(final q in ['坚持目标还是改变方法？','如何将书本知识转化为实际能力？','传统文化如何在创新中传承？'])ActionChip(label:Text(q),onPressed:busy?null:()=>setState((){prompt.text=q;clearResult();})),
      ]),
      Wrap(spacing:8,children:[
        FilledButton.icon(onPressed:busy||prompt.text.trim().isEmpty?null:()=>analyze(lib),icon:const Icon(Icons.search),label:const Text('离线立意提示')),
        OutlinedButton.icon(onPressed:busy||prompt.text.trim().isEmpty?null:()=>askAi(lib),icon:const Icon(Icons.auto_awesome),label:const Text('AI辅助审题')),
      ]),
      if(busy)const LinearProgressIndicator(),
      if(status.isNotEmpty)Text(status),
      if(analyzed&&offline.isEmpty&&ai.isEmpty)const Text('尚无可靠候选，请根据原题自行选择主题。'),
      if(offline.isNotEmpty)...[
        Text('离线候选方向',style:Theme.of(context).textTheme.titleLarge),
        for(final a in offline)Card(child:ListTile(title:Text(a.topic),subtitle:Text('命中：'+a.evidence.join('、')),selected:selected==a.topic,onTap:()=>choose(a.topic))),
      ],
      if(ai.isNotEmpty)...[
        Text('AI建议 · 尚待核对',style:Theme.of(context).textTheme.titleLarge),
        for(final a in ai)Card(child:ListTile(title:Text(a.topic),subtitle:Text('材料原文：${a.evidence}\n论点：${a.claim}\n边界：${a.boundary}'),selected:selected==a.topic,onTap:()=>choose(a.topic))),
      ],
      Text('自己确认立意',style:Theme.of(context).textTheme.titleLarge),
      DropdownButton<String>(isExpanded:true,value:selected.isEmpty?null:selected,hint:const Text('请选择一个立意方向'),items:[for(final t in lib.topics)DropdownMenuItem(value:t,child:Text(t))],onChanged:(v){if(v!=null)choose(v);}),
      if(selected.isNotEmpty)...[
        if(guide!=null)...[
          Text('参考写作结构 · 按题目自行调整',style:Theme.of(context).textTheme.titleLarge),
          Text('中心论点：'+guide.claim),Text('审题边界：'+guide.boundary),
          Text('参考标题：'+guide.title),Text('开篇：'+guide.opening),
          for(var i=0;i<guide.points.length;i++)Text('${i+1}. ${guide.points[i]}'),
          Text('结尾：'+guide.ending),
        ]else const Text('该方向暂未编写专属提纲。请根据材料独立拟定中心论点和结构，不自动套用其他主题。'),
        const Divider(),
        Text('选择诗词（${poemIds.length}）',style:Theme.of(context).textTheme.titleLarge),
        if(poems.isEmpty)const Text('暂未收录适用的诗词指导。'),
        for(final m in poems)Card(child:Column(children:[
          CheckboxListTile(value:poemIds.contains(m.card.id),onChanged:(v)=>setState((){if(v==true){poemIds.add(m.card.id);}else{poemIds.remove(m.card.id);}}),title:Text(m.card.source.quote),subtitle:Text('${m.card.source.author}《${m.card.source.title}》\n${m.use.bridge}')),
          TextButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>TransferDetail(library:lib.poems,card:m.card,initialTopic:selected,openEssay:widget.openEssay))),child:const Text('查看原文及误用边界')),
        ])),
        Text('选择人物与事例（${materialIds.length}）',style:Theme.of(context).textTheme.titleLarge),
        if(materials.isEmpty)const Text('暂未收录该立意的具体事例，不强行搭配。'),
        for(final m in materials)Card(child:Column(children:[
          CheckboxListTile(value:materialIds.contains(m.card.id),onChanged:(v)=>setState((){if(v==true){materialIds.add(m.card.id);}else{materialIds.remove(m.card.id);}}),title:Text(m.card.source.name+' · '+m.card.source.kind),subtitle:Text(m.use.paragraph)),
          TextButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>MaterialDetail(card:m.card,openEssay:widget.openEssay,study:WritingStudyStore(widget.store.db)))),child:const Text('核查出处及完整素材')),
        ])),
        Text('同主题学习范文',style:Theme.of(context).textTheme.titleLarge),
        if(essays.isEmpty)const Text('暂无同主题范文。'),
        for(final e in essays)ListTile(title:Text(e.title),subtitle:Text(e.genre),onTap:()=>widget.openEssay(context,e)),
        OutlinedButton.icon(onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DraftEditor(store:widget.store,initialPrompt:prompt.text.trim(),initialPlan:planText(lib)))),icon:const Icon(Icons.edit),label:const Text('带着当前提纲开始写作')),
        FilledButton.icon(onPressed:()=>copyPlan(lib),icon:const Icon(Icons.copy),label:const Text('复制当前写作练习计划')),
        const Text('诗词用于启发或表达，事例承担具体论证。材料不足时不必堆砌；范文及提纲均为学习示例，待教师评阅。'),
      ],
    ]);
  }));
}

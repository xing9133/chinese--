import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'auto_builder.dart';
import 'store.dart';
import 'ai.dart';
import 'ai_usage.dart';
import 'featured_rerank.dart';

class AutoBuilderPage extends StatefulWidget{
  const AutoBuilderPage({super.key,required this.store,required this.openPoem});
  final PoetryStore store;
  final void Function(Map<String,Object?>) openPoem;
  @override State<AutoBuilderPage> createState()=>_AutoBuilderPageState();
}
class _AutoBuilderPageState extends State<AutoBuilderPage>{
  late final engine=AutoBuilder(widget.store);
  int limit=40,threshold=65,done=0,total=150,found=0,corpus=0;
  bool busy=false,building=false,useFull=false,useAi=false,loading=true,stopping=false;
  int? fullCount;
  String status='';
  @override void initState(){super.initState();refresh();}
  Future<void> refresh()async{
    try{
      await engine.init();
      final n=await widget.store.count();
      final full=await widget.store.upstreamCount();
      final count=(await widget.store.db.rawQuery('SELECT COUNT(*) AS n FROM auto_scenes')).single['n'] as int;
      if(mounted)setState((){corpus=n;found=count;if(full==null){useFull=false;}else if(fullCount==null){useFull=true;}fullCount=full;});
    }catch(_){if(mounted)setState(()=>status='读取统计失败');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> run(bool importing)async{
    if(busy||loading)return;
    setState((){busy=true;building=false;stopping=false;done=0;status='';});
    try{
      if(importing){
        final pick=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:false);
        if(pick==null)return;
        final path=pick.files.single.path;
        if(path==null)throw const FormatException('无法读取文件');
        final n=await engine.importFile(path);
        if(mounted)setState(()=>status='导入完成：$n 条自动推荐关联');
      }else{
        ProviderConfig? config;
        if(useAi){
          config=await ProviderConfig.load();
          if(config==null){if(mounted)setState(()=>status='请先在AI接口设置中配置DeepSeek或兼容模型');return;}
          final daily=await AiUsage.limit(widget.store);
          if(!mounted)return;
          final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('确认AI批量精选'),content:Text('向 ${config!.endpoint.host} 发送主题及本地候选诗词摘句，每主题最多 ${FeaturedRerank.batchSize} 条候选，最多150次API请求，可能产生费用。每日AI总请求上限为 $daily 次；达到上限时停止，已完成主题保留，可使用相同设置继续。不会发送日记或收藏记录。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认调用'))]));
          if(yes!=true||!mounted)return;
        }
        if(!mounted)return;
        setState(()=>building=true);
        final n=await engine.build(limit:limit,threshold:threshold,useFull:useFull,rerank:config,progress:(d,t,n){if(mounted)setState((){done=d;total=t;if(!stopping)status='正在筛选，已找到 $n 条关联';});});
        if(mounted)setState(()=>status='构建完成：$n 条自动推荐关联');
      }
    }on DailyLimitReached{if(mounted)setState(()=>status='已达到每日AI请求上限。已完成主题保留，次日或调整限额后使用相同设置继续。');}
    on BuildCancelled{if(mounted)setState(()=>status='已取消，旧结果与已完成主题断点保留');}
    catch(e){if(mounted)setState(()=>status='操作失败，旧结果保留：$e');}
    finally{if(mounted){await refresh();if(mounted)setState((){busy=false;building=false;stopping=false;});}}
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:const Text('一键精选构建')),body:ListView(padding:const EdgeInsets.all(20),children:[
    Text('个人原文 $corpus 条 · 已保存自动推荐 $found 条'),
    if(fullCount!=null)SwitchListTile(title:const Text('使用完整上游诗库'),subtitle:Text('$fullCount 条简体原文，直接只读扫描'),value:useFull,onChanged:busy||loading?null:(v)=>setState(()=>useFull=v)),
    if(fullCount==null)const Text('完整诗库尚未安装；当前使用内置及个人库。请到我的→诗词资源管理下载。'),
    const Text('离线词汇扩展及名篇评分为默认模式；匹配不足时不强行补齐。构建时请保持APP前台。'),
    SwitchListTile(title:const Text('可选AI深度精选'),subtitle:const Text('使用已配置的DeepSeek等模型批量重排，每主题最多60条候选；可能收费，不依赖BGE-M3。'),value:useAi,onChanged:busy?null:(v)=>setState((){useAi=v;if(v&&limit>60)limit=60;})),
    if(useAi)const Text('AI评分≥75才入选；上方最低启发式评分用于本地候选初筛。'),
    const SizedBox(height:16),
    const Text('每主题最多保留'),
    Wrap(spacing:8,children:[for(final n in (useAi?[20,40,60]:[20,40,60,100]))ChoiceChip(label:Text('$n 首'),selected:limit==n,onSelected:busy||loading?null:(_)=>setState(()=>limit=n))]),
    Text('最低启发式评分：$threshold / 100'),
    Slider(value:threshold.toDouble(),min:50,max:90,divisions:8,onChanged:busy?null:(v)=>setState(()=>threshold=v.round())),
    FilledButton.icon(onPressed:busy||loading?null:()=>run(false),icon:const Icon(Icons.auto_awesome),label:Text(useAi?'一键AI深度精选':'一键构建本地推荐')),
    OutlinedButton(onPressed:busy?null:()=>run(true),child:const Text('导入Actions自动推荐JSON')),
    if(loading||busy)LinearProgressIndicator(value:building&&total>0?done/total:null),
    if(building)TextButton(onPressed:stopping?null:(){engine.cancelled=true;setState((){stopping=true;status='正在停止：当前网络请求或数据库操作结束后退出，不再开始新主题。';});},child:Text(stopping?'正在停止…':'取消构建')),
    if(status.isNotEmpty)Text(status),
    OutlinedButton(onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>AutoTopicsPage(store:widget.store,openPoem:widget.openPoem))),child:const Text('浏览自动推荐')),
    const Text('Actions导入：先导入 automatic-originals.jsonl，再导入 automatic-scenes.json。新的完整结果替换旧自动推荐，不影响原始诗库、精选、收藏与日记。'),
  ])));
}
class AutoTopicsPage extends StatelessWidget{
  const AutoTopicsPage({super.key,required this.store,required this.openPoem});
  final PoetryStore store;
  final void Function(Map<String,Object?>) openPoem;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('自动主题推荐（未人工审核）')),body:FutureBuilder<List<Map<String,Object?>>>(
    future:store.db.rawQuery('SELECT topic,COUNT(*) AS n FROM auto_scenes GROUP BY topic ORDER BY topic'),
    builder:(context,snapshot){
      if(snapshot.hasError)return const Center(child:Text('读取失败'));
      if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
      final rows=snapshot.data!;
      return ListView.builder(itemCount:rows.length,itemBuilder:(context,i){
        final t=rows[i]['topic'] as String;
        return ListTile(title:Text(t),trailing:Text('${rows[i]['n']}首'),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>AutoTopicPage(store:store,topic:t,openPoem:openPoem))));
      });
    }));
}
class AutoTopicPage extends StatefulWidget{
  const AutoTopicPage({super.key,required this.store,required this.topic,required this.openPoem});
  final PoetryStore store;
  final String topic;
  final void Function(Map<String,Object?>) openPoem;
  @override State<AutoTopicPage> createState()=>_AutoTopicPageState();
}
class _AutoTopicPageState extends State<AutoTopicPage>{
  final rows=<Map<String,Object?>>[];
  bool busy=false,more=true;
  String status='';
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final page=await AutoBuilder(widget.store).browse(widget.topic,rows.length);
      if(mounted)setState((){rows.addAll(page);more=page.length==50;status='';});
    }catch(_){if(mounted)setState(()=>status='读取失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.topic)),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('机器自动匹配或AI重排，分数不是准确率，未经人工审核。'),
    for(final row in rows)Card(child:ListTile(title:Text(row['quote'].toString()),subtitle:Text('${row['author']}《${row['title']}》 · ${row['score']}分'),onTap:()=>widget.openPoem(row))),
    if(status.isNotEmpty)Text(status),
    if(busy)const LinearProgressIndicator(),
    if(more&&!busy)TextButton(onPressed:load,child:const Text('加载更多')),
  ]));
}

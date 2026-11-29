import 'package:flutter/material.dart';
import 'ai_usage.dart';
import 'store.dart';

class UsagePage extends StatefulWidget{
  const UsagePage({super.key,required this.store});
  final PoetryStore store;
  @override State<UsagePage> createState()=>_UsagePageState();
}
class _UsagePageState extends State<UsagePage>{
  final limit=TextEditingController();
  List<Map<String,Object?>> rows=[];
  bool busy=true;
  String status='';
  @override void initState(){super.initState();load();}
  @override void dispose(){limit.dispose();super.dispose();}
  Future<void> load()async{
    try{
      final cap=await AiUsage.limit(widget.store);
      final values=await AiUsage.summary(widget.store);
      if(mounted)setState((){limit.text='$cap';rows=values;});
    }catch(_){if(mounted)setState(()=>status='读取用量失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    final n=int.tryParse(limit.text);
    if(n==null||n<0||n>1000){setState(()=>status='请输入0至1000的整数');return;}
    setState(()=>busy=true);
    try{await AiUsage.setLimit(widget.store,n);if(mounted)setState(()=>status='已保存每日请求上限');}
    catch(_){if(mounted)setState(()=>status='保存失败');}
    finally{if(mounted)await load();}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('AI用量与限额'),actions:[IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(20),children:[
    Text('设备本地日期：${AiUsage.today()}'),
    const Text('所有寻诗、AI重排、赏析和智能配文共用每日次数上限。失败或超时也占用一次；缓存阅读和本地功能不计入。'),
    TextField(controller:limit,enabled:!busy,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'每日请求次数上限（0=禁用）')),
    FilledButton(onPressed:busy?null:save,child:const Text('保存限额')),
    if(busy)const LinearProgressIndicator(),
    if(status.isNotEmpty)Text(status),
    for(final row in rows)Card(child:ListTile(title:Text({'text_seek':'文字寻诗','vision_seek':'以图寻诗','appreciation':'AI赏析','caption':'智能配文','semantic_rerank':'语义候选AI重排','query_embedding':'BGE-M3查询向量','featured_rerank':'主题精选AI重排'}[row['kind']]??row['kind'].toString()),subtitle:Text('已登记尝试 ${row['calls']} 次 · 返回响应 ${row['responses']} 次\n已报告输入 ${row['prompt_tokens']??"—"} / 输出 ${row['completion_tokens']??"—"} / 总Token ${row['total_tokens']??"—"}\n总Token未知 ${row['unknown']} 次'))),
    const Text('只记录本机自本版本起的请求，不保存描述、照片、原文或API Key。Token来自服务商响应；不等于真实账单，无法约束其他设备或第三方费用。'),
  ]));
}

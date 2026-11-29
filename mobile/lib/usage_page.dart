import 'package:flutter/material.dart';
import 'ai_usage.dart';
import 'store.dart';

class UsagePage extends StatefulWidget{
  const UsagePage({super.key,required this.store});
  final PoetryStore store;
  @override State<UsagePage> createState()=>_UsagePageState();
}
class _UsagePageState extends State<UsagePage>{
  final limits={for(final c in AiUsage.defaults.keys)c:TextEditingController()};
  Map<String,int> remaining={};
  List<Map<String,Object?>> rows=[];
  bool busy=true;
  String status='';
  @override void initState(){super.initState();load();}
  @override void dispose(){for(final c in limits.values){c.dispose();}super.dispose();}
  Future<void> load()async{
    try{
      final caps=await AiUsage.limits(widget.store);
      final left={for(final c in caps.keys)c:await AiUsage.remaining(widget.store,c)};
      final values=await AiUsage.summary(widget.store);
      if(mounted)setState((){for(final e in caps.entries){limits[e.key]!.text=e.value.toString();}remaining=left;rows=values;});
    }catch(_){if(mounted)setState(()=>status='读取用量失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    final values={for(final e in limits.entries)e.key:int.tryParse(e.value.text)};
    if(values.values.any((v)=>v==null||v<0||v>1000)){setState(()=>status='请输入0至1000的整数');return;}
    setState(()=>busy=true);
    try{await AiUsage.setLimits(widget.store,values.map((k,v)=>MapEntry(k,v!)));if(mounted)setState(()=>status='已保存每日请求上限');}
    catch(_){if(mounted)setState(()=>status='保存失败');}
    finally{if(mounted)await load();}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('AI用量与限额'),actions:[IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(20),children:[
    Text('设备本地日期：${AiUsage.today()}'),
    const Text('BGE-M3、文本AI、图片识别独立计数。失败或超时也计一次；缓存命中和本地功能不计入。旧版自设上限分别继承，可在此调整。'),
    for(final e in limits.entries)TextField(controller:e.value,enabled:!busy,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:AiUsage.label(e.key)+' 每日上限（0=禁用）',helperText:'今日剩余 '+(remaining[e.key]?.toString()??'—')+' 次')),
    FilledButton(onPressed:busy?null:save,child:const Text('保存限额')),
    if(busy)const LinearProgressIndicator(),
    if(status.isNotEmpty)Text(status),
    for(final row in rows)Card(child:ListTile(title:Text({'text_seek':'文字寻诗','vision_seek':'以图寻诗','appreciation':'AI赏析','caption':'智能配文','guided_seek':'一键智能寻诗·AI排序','semantic_rerank':'语义候选AI重排','query_embedding':'BGE-M3查询向量','featured_rerank':'主题精选AI重排'}[row['kind']]??row['kind'].toString()),subtitle:Text('已登记尝试 ${row['calls']} 次 · 返回响应 ${row['responses']} 次\n已报告输入 ${row['prompt_tokens']??"—"} / 输出 ${row['completion_tokens']??"—"} / 总Token ${row['total_tokens']??"—"}\n总Token未知 ${row['unknown']} 次'))),
    const Text('只记录本机自本版本起的请求，不保存描述、照片、原文或API Key。Token来自服务商响应；不等于真实账单，无法约束其他设备或第三方费用。'),
  ]));
}

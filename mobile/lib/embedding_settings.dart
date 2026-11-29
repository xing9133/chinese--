import 'package:flutter/material.dart';
import 'cloud_embedding.dart';
import 'search_diagnostics.dart';
import 'vector_compatibility.dart';
import 'local_vectors.dart';
import 'hybrid_search.dart';
import 'benchmark_page.dart';
import 'ai_usage.dart';
import 'store.dart';

class EmbeddingSettings extends StatefulWidget{
  const EmbeddingSettings({super.key,required this.store});
  final PoetryStore store;
  @override State<EmbeddingSettings> createState()=>_EmbeddingSettingsState();
}
class _EmbeddingSettingsState extends State<EmbeddingSettings>{
  final keyText=TextEditingController();
  String model=CloudEmbedding.models.first,status='';
  bool busy=true;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{
      final c=await CloudEmbedding.load();
      if(mounted&&c!=null){keyText.text=c.key;if(CloudEmbedding.models.contains(c.model))model=c.model;}
    }catch(_){if(mounted)setState(()=>status='读取失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    setState(()=>busy=true);
    try{await CloudEmbedding(keyText.text,model).save();if(mounted)setState(()=>status='已保存，未发送请求');}
    catch(_){if(mounted)setState(()=>status='配置无效或保存失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> clear()async{
    setState(()=>busy=true);
    try{await CloudEmbedding.clear();if(mounted)setState((){keyText.clear();status='已清除向量接口配置';});}
    catch(_){if(mounted)setState(()=>status='清除失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> probe()async{
    final config=CloudEmbedding(keyText.text,model);
    try{config.validate();}catch(_){setState(()=>status='请先填写有效API Key');return;}
    setState(()=>busy=true);
    try{
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('确认测试云端向量'),content:const Text('向硅基流动发送固定测试句，可能产生API费用，计入本机每日AI限额。不发送收藏或日记。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('开始测试'))]));
      if(yes!=true||!mounted)return;
      final vector=await config.embed(widget.store,'离别之后思念故乡和亲人',forceNetwork:true);
      if(mounted)setState(()=>status='接口返回 ${vector.length} 维有效向量；尚未验证与预计算诗库向量的兼容性。');
    }on DailyLimitReached{if(mounted)setState(()=>status='已达每日调用限额');}
    catch(e){if(mounted)setState(()=>status=SearchDiagnostic.from(e,'云端Embedding').display);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> compatibility()async{
    final config=CloudEmbedding(keyText.text,model);
    try{config.validate();}catch(_){setState(()=>status='请先填写有效API Key');return;}
    setState(()=>busy=true);
    try{
      final left=await AiUsage.remaining(widget.store,'embedding');
      if(left<3){if(mounted)setState(()=>status='BGE-M3今日剩余 '+left.toString()+' 次；完整兼容性检测需要3次，请在AI用量与限额中调整。');return;}
      final samples=await VectorCompatibility.samples();
      if(!mounted)return;
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('检测预计算向量兼容性'),content:Text('使用本地诗库中 ${samples.length} 首公开古诗的原始向量输入文本逐首请求硅基流动；最多 ${samples.length} 次调用，可能计费。不发送个人资料。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('开始检测'))]));
      if(yes!=true||!mounted)return;
      final result=await VectorCompatibility.check(widget.store,config,samples);
      if(mounted)setState(()=>status='抽样兼容性：${result.passed?'通过':'未通过'} · 余弦相似度 ${result.scores.map((x)=>x.toStringAsFixed(3)).join(' / ')}。0.90为实验性阈值，不代表全库检索质量。');
    }on DailyLimitReached{if(mounted)setState(()=>status='每日限额不足，未完成兼容性检测');}
    catch(e){if(mounted)setState(()=>status=SearchDiagnostic.from(e,'兼容性检测').display);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> offlineProbe()async{
    if(busy)return;
    setState((){busy=true;status='准备本地检索自检（不联网）';});
    var phase='本地样本读取';
    try{
      final samples=await VectorCompatibility.samples();
      final watch=Stopwatch()..start();
      final result=await HybridSearch.search(samples.first.vector,'静夜思',onPhase:(p){phase=p;if(mounted)setState(()=>status='本地自检 · '+p);});
      if(mounted)setState(()=>status='本地自检：向量候选 '+result.vectorCount.toString()+'，关键词候选 '+result.keywordCount.toString()+'，耗时 '+watch.elapsedMilliseconds.toString()+' ms。'+(result.keywordWarning??'融合流程完成')+'。使用已存储的静夜思样本向量，不验证自然语言相关性，不消耗API额度。');
    }catch(e){if(mounted)setState(()=>status=SearchDiagnostic.from(e,phase).display);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){keyText.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('云端 BGE-M3 设置')),body:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('硅基流动 Embedding · 无需自建服务器。配置独立于聊天和图片模型。'),
    const SelectableText(CloudEmbedding.endpoint),
    DropdownButton<String>(value:model,isExpanded:true,onChanged:busy?null:(v){if(v!=null)setState(()=>model=v);},items:CloudEmbedding.models.map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList()),
    TextField(controller:keyText,enabled:!busy,obscureText:true,autocorrect:false,enableSuggestions:false,decoration:const InputDecoration(labelText:'Embedding API Key')),
    FilledButton(onPressed:busy?null:save,child:const Text('保存')),
    OutlinedButton(onPressed:busy?null:probe,child:const Text('测试1024维向量')),
    OutlinedButton(onPressed:busy?null:compatibility,child:const Text('检测与本地向量库兼容性')),
    TextButton(onPressed:busy?null:(){CloudEmbedding.cache.clear();setState(()=>status='已清除本次运行中的查询向量缓存');},child:const Text('清除会话向量缓存')),
    OutlinedButton(onPressed:busy?null:offlineProbe,child:const Text('本地全库检索自检（不耗API）')),
    OutlinedButton(onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>BenchmarkPage(store:widget.store))),child:const Text('语义检索质量评测')),
    TextButton(onPressed:busy?null:clear,child:const Text('清除密钥')),
    if(busy)const LinearProgressIndicator(),
    Text(status),
    const Text('保存后可在自由寻诗中安装本地向量库并尝试全库检索。模型同名及维度一致不能证明跨服务向量完全兼容。'),
  ]));
}

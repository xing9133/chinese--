import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'cloud_embedding.dart';
import 'local_vectors.dart';
import 'retrieval_benchmark.dart';
import 'store.dart';
import 'upstream_corpus.dart';
import 'vector_compatibility.dart';
import 'ai_usage.dart';

class BenchmarkPage extends StatefulWidget{
  const BenchmarkPage({super.key,required this.store});
  final PoetryStore store;
  @override State<BenchmarkPage> createState()=>_BenchmarkPageState();
}
class _BenchmarkPageState extends State<BenchmarkPage>{
  int batch=0;
  bool busy=false,stop=false;
  String status='',model='',fingerprint='';
  final rows=<BenchmarkRow>[],missing=<BenchmarkCase>[];
  Future<void> run()async{
    if(busy)return;
    setState((){busy=true;stop=false;rows.clear();missing.clear();status='检查资源';});
    try{
      final c=await CloudEmbedding.load(),fp=await LocalVectors.fingerprint();
      if(c==null||fp==null)throw StateError('请先保存Embedding配置并安装完整向量库');
      if(await VectorCompatibility.status(c.model)!='passed')throw StateError('请先通过抽样向量兼容性检测');
      final db=await UpstreamCorpus.open();
      if(db==null)throw StateError('原始诗库不可用');
      final selected=RetrievalBenchmark.cases.skip(batch*5).take(5).toList();
      final valid=<BenchmarkCase>[];
      try{
        for(final item in selected){
          if(await RetrievalBenchmark.referenceExists(db,item)){valid.add(item);}else{missing.add(item);}
        }
      }finally{await db.close();}
      if(!mounted)return;
      if(valid.isEmpty){setState(()=>status='本组参考作品均未找到，不发送请求');return;}
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('运行检索评测'),content:Text('发送 ${valid.length} 条固定测试描述到硅基流动，最多 ${valid.length} 次调用，可能计费。不读取私人日记或收藏。参考命中率不是全面相关性评价。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('开始'))]));
      if(yes!=true||!mounted)return;
      model=c.model;fingerprint=fp;
      for(final item in valid){
        if(stop||!mounted)break;
        if(await LocalVectors.fingerprint()!=fp)throw StateError('评测期间资源改变');
        if(mounted)setState(()=>status='评测 ${rows.length+1}/${valid.length}：${item.category}');
        final row=await RetrievalBenchmark.run(widget.store,c,item);
        if(mounted)setState(()=>rows.add(row));
      }
      if(mounted)setState(()=>status=stop?'已停止，保留已完成结果':'本批评测结束');
    }on DailyLimitReached{if(mounted)setState(()=>status='达到每日限额，保留已完成结果');}
    catch(e){if(mounted)setState(()=>status=e is StateError?e.message.toString():'评测未完成，已完成结果保留；请求可能计费');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final v=rows.map((r)=>r.vectorRank).toList(),k=rows.map((r)=>r.keywordRank).toList(),h=rows.map((r)=>r.hybridRank).toList();
    String percent(List<int> r)=>'${(RetrievalBenchmark.hitRate(r)*100).toStringAsFixed(1)}%';
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:const Text('语义检索评测')),body:ListView(padding:const EdgeInsets.all(16),children:[
      const Text('50个固定自然语言场景 · 每次5题 · 不调用DeepSeek。仅统计预设参考作品命中，不代表所有相关作品均被识别。'),
      DropdownButton<int>(value:batch,isExpanded:true,onChanged:busy?null:(v){if(v!=null)setState(()=>batch=v);},items:List.generate(10,(i)=>DropdownMenuItem(value:i,child:Text('第${i+1}组 · ${RetrievalBenchmark.cases[i*5].category}')))),
      FilledButton(onPressed:busy?null:run,child:const Text('运行本组评测')),
      if(busy)TextButton(onPressed:()=>setState(()=>stop=true),child:const Text('当前请求结束后停止')),
      Text(status),
      if(rows.isNotEmpty)...[
        Text('已完成 ${rows.length} 题 · Hit@10 向量 ${percent(v)} / 关键词 ${percent(k)} / 融合 ${percent(h)}'),
        Text('MRR@30 向量 ${RetrievalBenchmark.mrr(v).toStringAsFixed(3)} / 关键词 ${RetrievalBenchmark.mrr(k).toStringAsFixed(3)} / 融合 ${RetrievalBenchmark.mrr(h).toStringAsFixed(3)}'),
        for(final r in rows)Card(child:ListTile(title:Text(r.item.query),subtitle:Text('${r.item.author} · ${r.item.title}\n向量/词汇/融合排名：${r.vectorRank}/${r.keywordRank}/${r.hybridRank}（0=未命中）\n联网 ${r.embeddingMs} ms · 本地 ${r.searchMs} ms'))),
        OutlinedButton(onPressed:busy?null:()async{await Clipboard.setData(ClipboardData(text:RetrievalBenchmark.report(rows,missing,model,fingerprint)));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('评测JSON已复制')));},child:const Text('复制本批评测JSON')),
      ],
      if(missing.isNotEmpty)Text('参考诗词未找到，排除 ${missing.length} 题：${missing.map((x)=>x.title).join('、')}'),
    ])));
  }
}

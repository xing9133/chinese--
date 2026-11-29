import 'package:flutter/material.dart';
import 'local_vectors.dart';
import 'corpus_download_page.dart';
import 'store.dart';

class VectorDownloadPage extends StatefulWidget{
  const VectorDownloadPage({super.key,required this.store});
  final PoetryStore store;
  @override State<VectorDownloadPage> createState()=>_VectorDownloadPageState();
}
class _VectorDownloadPageState extends State<VectorDownloadPage>{
  final installer=LocalVectors();
  bool busy=false;
  int count=0,bytes=0;
  int? total;
  String status='',phase='';
  @override void initState(){super.initState();refresh();}
  Future<void> refresh()async{final n=await LocalVectors.ready();if(mounted)setState(()=>count=n);}
  Future<void> start()async{
    if(busy)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('安装本地向量库'),content:const Text('下载约198 MB向量库，需要先安装同版本完整诗库，预留数GB空间。解压后逐条核验ID和原文哈希。无AI费用。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('开始'))]));
    if(yes!=true||!mounted)return;
    setState((){busy=true;status='';phase='准备资源';bytes=0;total=null;});
    try{
      final n=await installer.install((s,b,t){if(mounted)setState((){phase=s;bytes=b;total=t;});});
      if(mounted)setState((){count=n;status='已安装并核验 $n 条向量';});
    }catch(e){if(mounted)setState(()=>status=installer.cancelled?'已取消，下载部分保留。':e is StateError?e.message.toString():e is FormatException?e.message.toString():'安装失败；原诗库及个人资料未修改。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> remove()async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('删除已安装向量库？'),content:const Text('不删除原文、收藏、日记或下载中的压缩包。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('删除'))]));
    if(yes!=true||!mounted)return;
    setState(()=>busy=true);
    try{await LocalVectors.remove();if(mounted)setState((){count=0;status='已删除向量库';});}
    catch(_){if(mounted)setState(()=>status='删除失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:const Text('本地向量库')),body:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('BGE-M3 · 1024维INT8 · v0.8.0'),
    Text(count>0?'已核验 $count 条':'尚未安装或需重新核验'),
    OutlinedButton(onPressed:busy?null:()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>CorpusDownloadPage(store:widget.store)));if(mounted)await refresh();},child:const Text('先安装完整原始诗库')),
    FilledButton(onPressed:busy?null:start,child:const Text('下载或继续安装向量库')),
    OutlinedButton(onPressed:busy?null:remove,child:const Text('删除已安装向量库')),
    if(busy)LinearProgressIndicator(value:total!=null&&total!>0&&bytes<=total!?bytes/total!:null),
    if(busy)Text('$phase · ${(bytes/1048576).toStringAsFixed(1)} MiB'),
    if(busy)TextButton(onPressed:installer.cancel,child:const Text('取消（原生校验或解压结束后生效）')),
    Text(status),
    const Text('全库扫描速度、存储占用及云端模型兼容性仍需真机验证。'),
  ])));
}

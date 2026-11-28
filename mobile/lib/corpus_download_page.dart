
import 'package:flutter/material.dart';
import 'corpus_download.dart';
import 'store.dart';
class CorpusDownloadPage extends StatefulWidget {
  const CorpusDownloadPage({super.key,required this.store});
  final PoetryStore store;
  @override State<CorpusDownloadPage> createState()=>_CorpusDownloadPageState();
}
class _CorpusDownloadPageState extends State<CorpusDownloadPage>{
  final url=TextEditingController(),checksum=TextEditingController();
  late final engine=CorpusDownload(widget.store);
  bool busy=false,importing=false;
  int bytes=0;
  int? total;
  String status='';
  @override void dispose(){engine.cancel();url.dispose();checksum.dispose();super.dispose();}
  Future<void> start()async{
    if(busy)return;
    setState((){busy=true;importing=false;bytes=0;total=null;status='正在下载并校验';});
    try{
      final n=await engine.run(url.text,checksum.text.trim(),(b,t){if(mounted)setState((){bytes=b;total=t;});},onImport:(){if(mounted)setState(()=>importing=true);});
      if(mounted)setState(()=>status='成功新增 $n 条原文记录');
    }catch(_){if(mounted)setState(()=>status='下载或导入失败：检查网络、直链、校验值和存储空间。原有诗库保留。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:const Text('下载原始诗词库')),body:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('使用可信发布者提供的 HTTPS JSONL 直链及 SHA-256。当前未配置官方公开下载源；GitHub Actions 的 ZIP 产物不是直链。'),
    TextField(controller:url,enabled:!busy,decoration:const InputDecoration(labelText:'JSONL HTTPS 下载地址')),
    TextField(controller:checksum,enabled:!busy,decoration:const InputDecoration(labelText:'SHA-256（64位十六进制）')),
    const Text('最多512 MiB，下载后校验，校验通过才导入。请保持应用前台；不支持断点下载。'),
    FilledButton(onPressed:busy?null:start,child:const Text('下载并导入')),
    if(busy)LinearProgressIndicator(value:importing||total==null||total==0?null:bytes/total!),
    if(busy)Text(importing?'正在事务导入，请勿关闭APP':'已下载 ${(bytes/1048576).toStringAsFixed(1)} MiB'),
    if(busy&&!importing)TextButton(onPressed:engine.cancel,child:const Text('取消下载')),
    Text(status),
  ])));
}

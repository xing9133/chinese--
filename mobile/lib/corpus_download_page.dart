import 'package:flutter/material.dart';
import 'upstream_corpus.dart';
import 'store.dart';
class CorpusDownloadPage extends StatefulWidget {
  const CorpusDownloadPage({super.key,required this.store});
  final PoetryStore store;
  @override State<CorpusDownloadPage> createState()=>_CorpusDownloadPageState();
}
class _CorpusDownloadPageState extends State<CorpusDownloadPage>{
  final installer=UpstreamInstaller();
  bool busy=false,installed=false;
  int? count,total;
  int bytes=0;
  String status='',phase='';
  @override void initState(){super.initState();refresh();}
  Future<void> refresh()async{
    try{
      final db=await UpstreamCorpus.open();
      try{
      final n=db==null?null:(await db.rawQuery('SELECT COUNT(*) AS n FROM poems_zh_hans')).single['n'] as int;
      if(mounted)setState((){installed=n!=null;count=n;});
      }finally{await db?.close();}
    }catch(_){if(mounted)setState(()=>status='无法读取已安装诗库，个人数据库未修改。');}
  }
  Future<void> start()async{
    if(busy)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('安装完整原始诗库？'),content:const Text('从原项目 GitHub Releases 下载 v0.8.0 GZIP 数据库，约508 MB。建议使用 Wi-Fi，并预留数GB存储空间。下载中断后可再次继续（服务器须支持Range）。无需AI接口。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('继续'))]));
    if(yes!=true||!mounted)return;
    setState((){busy=true;status='';phase='获取校验信息';bytes=0;total=null;});
    try{
      final n=await installer.install((s,b,t){if(mounted)setState((){phase=s;bytes=b;total=t;});});
      if(mounted)setState((){count=n;installed=true;status='完整原始诗库已安装：$n 条';});
    }catch(e){if(mounted)setState(()=>status=installer.cancelled?'安装已取消，已下载部分保留。':e is FormatException?e.message.toString():e is StateError?e.message.toString():'安装未完成，原有诗库保留。请检查网络和存储空间后重试。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:const Text('诗词资源管理')),body:ListView(padding:const EdgeInsets.all(20),children:[
    FutureBuilder<int>(future:widget.store.count(),builder:(context,s)=>Text('内置及个人原文：${s.data??"—"} 条')),
    const Divider(),
    const Text('完整古诗词数据库',style:TextStyle(fontSize:22)),
    const Text('来源：palemoky/chinese-poetry-api · v0.8.0'),
    Text(installed?'已安装：$count 条简体记录（另含繁体表）':'尚未安装'),
    const Text('支持中断续传、SHA-256校验与解压；独立只读库，不替换个人数据库。'),
    FilledButton.icon(onPressed:busy?null:start,icon:const Icon(Icons.cloud_download),label:Text(installed?'检查已安装数据库':'下载或继续安装完整诗库')),
    if(busy)LinearProgressIndicator(value:total!=null&&total!>0&&bytes<=total!?bytes/total!:null),
    if(busy)Text('$phase · ${(bytes/1048576).toStringAsFixed(1)} MiB'),
    if(busy)TextButton(onPressed:installer.cancel,child:const Text('取消安装')),
    if(status.isNotEmpty)Text(status),
    const Text('当前固定版本，不自动切换其他发布版本；本地完整诗库不包含向量索引。联网语义服务单独设置。'),
  ])));
}

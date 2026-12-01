import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'backup.dart';
import 'store.dart';

class BackupPage extends StatefulWidget{
  const BackupPage({super.key,required this.store});
  final PoetryStore store;
  @override State<BackupPage> createState()=>_BackupPageState();
}
class _BackupPageState extends State<BackupPage>{
  bool busy=false;
  String status='';
  Future<void> run(bool restore)async{
    if(busy)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(restore?'合并恢复个人资料？':'导出个人资料？'),
      content:Text(restore?'只导入自己信任的备份。恢复会合并收藏、日记、赏析、作文学习记录、草稿历史及批改反馈，保留现有同ID记录。':'备份包含私人日记、收藏、作文笔记、草稿历史、批改反馈与AI赏析，JSON为未加密明文，请妥善保管。不会包含API Key或完整诗词库。'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认'))]));
    if(yes!=true||!mounted||busy)return;
    setState(()=>busy=true);
    try{
      if(restore){
        final selected=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:false);
        if(selected==null)return;
        final path=selected.files.single.path;
        if(path==null)throw const FormatException('无法读取备份');
        final count=await restorePersonal(widget.store,path);
        if(mounted)setState(()=>status='恢复完成：新增全诗收藏 ${count['favorites']}，名句收藏 ${count['excerpt_favorites']}，日记 ${count['journal']}，赏析版本 ${count['ai_notes']}，作文学习记录 ${count['writing_study']}，作文版本 ${count['writing_revisions']}。');
      }else{
        final data=await exportPersonal(widget.store);
        final file=await FilePicker.platform.saveFile(dialogTitle:'导出个人备份',fileName:'poetryatlas-personal.json',type:FileType.custom,allowedExtensions:['json'],bytes:Uint8List.fromList(data));
        if(mounted&&file!=null)setState(()=>status='备份已保存，请妥善保管。');
      }
    }catch(_){if(mounted)setState(()=>status=restore?'恢复失败：文件无效或原诗冲突，事务已回滚。':'导出失败：请检查存储空间或备份大小。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('备份与恢复')),body:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('个人资料本地备份',style:TextStyle(fontSize:24)),
    const SizedBox(height:12),
    const Text('备份包含收藏、相关原诗、日记、作文学习记录、草稿版本、批改反馈和已生成的赏析。不包含API Key、接口配置或整个诗库。最大50 MiB。'),
    const SizedBox(height:12),
    const Text('注意：备份文件未加密，可能包含私人信息。请保存到安全位置，不要上传至公开仓库。'),
    FilledButton.icon(onPressed:busy?null:()=>run(false),icon:const Icon(Icons.download),label:const Text('导出个人备份')),
    OutlinedButton.icon(onPressed:busy?null:()=>run(true),icon:const Icon(Icons.upload),label:const Text('合并恢复')),
    if(busy)const LinearProgressIndicator(),
    if(status.isNotEmpty)Text(status),
  ]));
}

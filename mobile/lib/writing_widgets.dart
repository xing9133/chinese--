import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'writing_study.dart';

Future<String?> editWritingNote(BuildContext context,String initial)=>showDialog<String>(
  context:context,builder:(_)=>_WritingNoteDialog(initial:initial));
class _WritingNoteDialog extends StatefulWidget{
  const _WritingNoteDialog({required this.initial});
  final String initial;
  @override State<_WritingNoteDialog> createState()=>_WritingNoteDialogState();
}
class _WritingNoteDialogState extends State<_WritingNoteDialog>{
  late final controller=TextEditingController(text:widget.initial);
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(
    title:const Text('个人写作笔记'),
    content:TextField(controller:controller,maxLength:5000,minLines:3,maxLines:8,decoration:const InputDecoration(hintText:'记录立意、可借鉴的写法或自己的练习')),
    actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(context,controller.text.trim()),child:const Text('保存'))]);
}

class WritingFavoriteButton extends StatefulWidget{
  const WritingFavoriteButton({super.key,required this.study,required this.kind,required this.target,required this.title});
  final WritingStudyStore study;
  final String kind,target,title;
  @override State<WritingFavoriteButton> createState()=>_WritingFavoriteButtonState();
}
class _WritingFavoriteButtonState extends State<WritingFavoriteButton>{
  bool? saved;
  bool busy=false;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{final row=await widget.study.get(widget.kind,widget.target);if(mounted)setState(()=>saved=row!=null);}
    catch(_){if(mounted)setState(()=>saved=null);}
  }
  Future<void> toggle()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final row=await widget.study.get(widget.kind,widget.target);
      if(row==null){await widget.study.save(widget.kind,widget.target,widget.title);}
      else{await widget.study.delete(row['id'] as String);}
      await load();
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('收藏保存失败，请重试')));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>IconButton(
    tooltip:saved==true?'取消收藏':'收藏',icon:Icon(saved==true?Icons.bookmark:Icons.bookmark_border),
    onPressed:busy?null:toggle);
}

typedef OpenWritingItem=Future<bool> Function(BuildContext context,String kind,String target);
class WritingNotebook extends StatefulWidget{
  const WritingNotebook({super.key,required this.study,required this.openItem});
  final WritingStudyStore study;
  final OpenWritingItem openItem;
  @override State<WritingNotebook> createState()=>_WritingNotebookState();
}
class _WritingNotebookState extends State<WritingNotebook>{
  static const labels={'':'全部','essay':'范文收藏','material':'素材收藏','excerpt':'精彩摘抄','progress':'阅读书签','note':'个人笔记','language':'语言训练收藏','practice':'我的仿写练习'};
  String filter='';
  late Future<List<Map<String,Object?>>> data;
  @override void initState(){super.initState();data=widget.study.rows();}
  void refresh()=>setState(()=>data=widget.study.rows());
  Future<void> remove(Map<String,Object?> row)async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('删除这条学习记录？'),actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),
      FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('删除'))]));
    if(yes!=true||!mounted)return;
    try{await widget.study.delete(row['id'] as String);if(mounted)refresh();}
    catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('删除失败')));}
  }
  Future<void> edit(Map<String,Object?> row)async{
    final value=await editWritingNote(context,row['note'] as String);
    if(value==null||!mounted)return;
    if(row['kind']=='note'&&value.isEmpty){await remove(row);return;}
    try{await widget.study.save(row['kind'] as String,row['target'] as String,row['title'] as String,content:row['content'] as String,note:value);if(mounted)refresh();}
    catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('笔记保存失败')));}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('我的作文学习本'),actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh),tooltip:'刷新记录')]),body:FutureBuilder<List<Map<String,Object?>>>(
    future:data,builder:(context,snapshot){
      if(snapshot.hasError)return Center(child:TextButton(onPressed:refresh,child:const Text('读取失败，点击重试')));
      if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
      final all=snapshot.data!,rows=all.where((r)=>filter.isEmpty||r['kind']==filter).toList();
      return ListView(padding:const EdgeInsets.all(16),children:[
        const Text('收藏、书签、摘抄、笔记和仿写练习保存在本机。可使用个人资料备份导出。'),
        Wrap(spacing:8,children:[for(final entry in labels.entries)ChoiceChip(
          label:Text(entry.value+' '+all.where((r)=>entry.key.isEmpty||r['kind']==entry.key).length.toString()),
          selected:filter==entry.key,onSelected:(_)=>setState(()=>filter=entry.key))]),
        if(rows.isEmpty)const Padding(padding:EdgeInsets.all(20),child:Text('暂无此类记录，阅读范文或素材时可以添加。')),
        for(final r in rows)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(labels[r['kind']]??'',style:Theme.of(context).textTheme.labelMedium),
          Text(r['title'] as String,style:Theme.of(context).textTheme.titleMedium),
          if(r['kind']=='progress')Text('已保存第 '+((int.tryParse(r['content'] as String)??0)+1).toString()+' 段'),
          if(r['kind']=='excerpt'||r['kind']=='practice')SelectableText(r['content'] as String),
          if((r['note'] as String).isNotEmpty)SelectableText(r['note'] as String),
          Wrap(children:[
            TextButton(onPressed:()async{
              final opened=await widget.openItem(context,r['kind'] as String,r['target'] as String);
              if(!context.mounted)return;
              if(!opened){
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('当前内容包未找到原文，已保留本地记录')));
              }else{refresh();}
            },child:const Text('查看原文')),
            if(r['kind']=='excerpt'||r['kind']=='note')TextButton(onPressed:()=>edit(r),child:const Text('编辑笔记')),
            if(['excerpt','note','practice'].contains(r['kind']))TextButton(onPressed:()async{
              await Clipboard.setData(ClipboardData(text:r['kind']=='note'?r['note'] as String:r['content'] as String));
              if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制')));
            },child:const Text('复制')),
            TextButton(onPressed:()=>remove(r),child:const Text('删除')),
          ]),
        ]))),
      ]);
    }));
}

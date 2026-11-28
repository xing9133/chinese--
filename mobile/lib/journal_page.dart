import 'package:flutter/material.dart';
import 'store.dart';

class JournalPage extends StatefulWidget{
  const JournalPage({super.key,required this.store});
  final PoetryStore store;
  @override State<JournalPage> createState()=>_JournalPageState();
}
class _JournalPageState extends State<JournalPage>{
  final rows=<Map<String,Object?>>[];
  bool busy=false,more=true;
  String? error;
  @override void initState(){super.initState();load(reset:true);}
  Future<void> load({bool reset=false})async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final data=await widget.store.journal(offset:reset?0:rows.length);
      if(mounted)setState((){if(reset)rows.clear();rows.addAll(data);more=data.length==50;error=null;});
    }catch(_){if(mounted)setState(()=>error='读取日记失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> edit([Map<String,Object?>? entry])async{
    await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>JournalEditor(store:widget.store,entry:entry)));
    if(mounted)await load(reset:true);
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('诗词日记')),
    floatingActionButton:FloatingActionButton(onPressed:busy?null:()=>edit(),child:const Icon(Icons.add)),
    body:ListView(padding:const EdgeInsets.fromLTRB(16,16,16,90),children:[
      const Text('以诗记录岁月。仅在本机保存，不上传日记正文。'),
      if(busy)const LinearProgressIndicator(),
      if(error!=null)TextButton(onPressed:()=>load(reset:true),child:Text(error!)),
      if(rows.isEmpty&&!busy&&error==null)const Padding(padding:EdgeInsets.all(24),child:Text('暂无日记，点击右下角添加。')),
      for(final row in rows)Card(child:ListTile(
        title:Text((row['title'] as String).isEmpty?'无题':row['title'] as String),
        subtitle:Text('${row['day']}\n${row['body']}\n${row['poem_title']}',maxLines:5,overflow:TextOverflow.ellipsis),
        onTap:busy?null:()=>edit(row))),
      if(more&&rows.isNotEmpty&&!busy)TextButton(onPressed:()=>load(),child:const Text('加载更多')),
    ]),
  );
}

class JournalEditor extends StatefulWidget{
  const JournalEditor({super.key,required this.store,this.entry,this.poem});
  final PoetryStore store;
  final Map<String,Object?>? entry,poem;
  @override State<JournalEditor> createState()=>_JournalEditorState();
}
class _JournalEditorState extends State<JournalEditor>{
  late final TextEditingController title,body;
  late String day;
  Map<String,Object?>? poem;
  bool busy=false;
  int? get id=>widget.entry?['id'] as int?;
  @override void initState(){
    super.initState();
    final e=widget.entry;
    title=TextEditingController(text:e?['title'] as String?);
    body=TextEditingController(text:e?['body'] as String?);
    day=e?['day'] as String? ?? DateTime.now().toIso8601String().substring(0,10);
    poem=widget.poem;
    if(e!=null&&(e['scope'] as String).isNotEmpty){
      poem={'title':e['poem_title'],'author':e['author'],'dynasty':e['dynasty'],'content':e['quote'],'scope':e['scope']};
    }
  }
  @override void dispose(){title.dispose();body.dispose();super.dispose();}
  Future<void> save()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      await widget.store.saveJournal(id:id,day:day,title:title.text,body:body.text,poem:poem);
      if(mounted)Navigator.pop(context);
    }catch(_){if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('保存失败，请检查内容。')));}}
  }
  Future<void> remove()async{
    if(busy||id==null)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('删除这篇日记？'),actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),
      FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('删除')),
    ]));
    if(yes!=true||!mounted)return;
    setState(()=>busy=true);
    try{await widget.store.deleteJournal(id!);if(mounted)Navigator.pop(context);}
    catch(_){if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('删除失败')));}}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(id==null?'新建诗词日记':'编辑日记')),body:ListView(padding:const EdgeInsets.all(20),children:[
    OutlinedButton.icon(onPressed:busy?null:()async{
      final picked=await showDatePicker(context:context,initialDate:DateTime.parse(day),firstDate:DateTime(1900),lastDate:DateTime(2100));
      if(picked!=null&&mounted)setState(()=>day=picked.toIso8601String().substring(0,10));
    },icon:const Icon(Icons.calendar_today),label:Text(day)),
    TextField(controller:title,enabled:!busy,maxLength:120,decoration:const InputDecoration(labelText:'标题')),
    TextField(controller:body,enabled:!busy,minLines:6,maxLines:15,maxLength:10000,decoration:const InputDecoration(labelText:'此刻的感悟')),
    if(poem!=null)Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(children:[
      Text('${poem!['author']}《${poem!['title']}》'),
      SelectableText(poem!['content'].toString(),maxLines:6),
      TextButton(onPressed:busy?null:()=>setState(()=>poem=null),child:const Text('解除关联')),
    ]))),
    FilledButton(onPressed:busy?null:save,child:const Text('保存到本地')),
    if(id!=null)TextButton(onPressed:busy?null:remove,child:const Text('删除日记')),
  ]));
}

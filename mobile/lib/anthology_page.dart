import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'anthology.dart';
import 'store.dart';

class AnthologyPage extends StatefulWidget{
  const AnthologyPage({super.key,required this.store,required this.openPoem});
  final PoetryStore store;
  final void Function(Map<String,Object?>) openPoem;
  @override State<AnthologyPage> createState()=>_AnthologyPageState();
}
class _AnthologyPageState extends State<AnthologyPage>{
  final query=TextEditingController();
  final rows=<Map<String,Object?>>[];
  String? tag;
  String activeQuery='';
  bool busy=false,more=true;
  String? error;
  @override void initState(){super.initState();load(reset:true);}
  @override void dispose(){query.dispose();super.dispose();}
  Future<void> load({bool reset=false})async{
    if(busy)return;
    setState((){busy=true;error=null;if(reset){rows.clear();activeQuery=query.text;more=true;}});
    try{
      final data=await anthologyBrowse(widget.store,tag:tag,query:activeQuery,offset:rows.length);
      if(mounted)setState((){rows.addAll(data);more=data.length==50;});
    }catch(_){if(mounted)setState(()=>error='读取选本失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('经典选本'),actions:[
    IconButton(tooltip:'数据来源与许可',icon:const Icon(Icons.info_outline),onPressed:()async{
      final notice=await rootBundle.loadString('assets/anthology_LICENSE.txt');
      if(context.mounted)showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('选本来源'),content:SingleChildScrollView(child:SelectableText(notice)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('关闭'))]));
    }),
  ]),body:Column(children:[
    const Padding(padding:EdgeInsets.all(12),child:Text('来自上游古诗词数据的选本标签，保留原字形和题名；不同版本可能重复收录，不等于独立新作品。')),
    Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:TextField(controller:query,maxLength:300,enabled:!busy,onSubmitted:(_)=>load(reset:true),decoration:InputDecoration(hintText:'作者、题名或诗句（按原字形）',counterText:'',suffixIcon:IconButton(onPressed:busy?null:()=>load(reset:true),icon:const Icon(Icons.search))))),
    Wrap(spacing:8,children:[
      ChoiceChip(label:const Text('全部'),selected:tag==null,onSelected:busy?null:(_){setState(()=>tag=null);load(reset:true);}),
      for(final t in anthologyTags)ChoiceChip(label:Text(t),selected:tag==t,onSelected:busy?null:(_){setState(()=>tag=t);load(reset:true);}),
    ]),
    Expanded(child:ListView.builder(itemCount:rows.length+1,itemBuilder:(context,i){
      if(i==rows.length){
        if(busy)return const Center(child:CircularProgressIndicator());
        if(error!=null)return TextButton(onPressed:()=>load(),child:Text(error!));
        if(rows.isEmpty)return const Center(child:Text('没有匹配作品'));
        return more?TextButton(onPressed:()=>load(),child:const Text('加载更多')):const Center(child:Text('已到底部'));
      }
      final row=rows[i];
      return Card(child:ListTile(title:Text('${row['title']}'),subtitle:Text('${row['author']} · ${row['dynasty']}\n${row['content']}',maxLines:4,overflow:TextOverflow.ellipsis),onTap:()=>widget.openPoem(row)));
    })),
  ]));
}

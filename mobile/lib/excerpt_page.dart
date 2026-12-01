import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'notes_panel.dart';
import 'journal_page.dart';
import 'card_page.dart';
import 'recitation.dart';
import 'store.dart';
import 'poetry_transfer.dart';
import 'poetry_transfer_page.dart';

class ExcerptPage extends StatefulWidget {
  const ExcerptPage({super.key,required this.store,required this.id,required this.title,required this.author,required this.dynasty,required this.quote,
    this.sourceWork,this.sourceEdition,this.sourceLocation,this.sourceUrl,this.license,this.verification});
  final PoetryStore store;
  final String id,title,author,dynasty,quote;
  final String? sourceWork,sourceEdition,sourceLocation,sourceUrl,license,verification;
  @override State<ExcerptPage> createState()=>_ExcerptPageState();
}
class _ExcerptPageState extends State<ExcerptPage>{
  bool saved=false,busy=true;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{
      final rows=await widget.store.excerpts();
      if(mounted)setState(()=>saved=rows.any((r)=>r['id']==widget.id));
    }catch(_){if(mounted)show('读取收藏失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  void show(String value)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  Future<void> toggle()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      if(saved){await widget.store.removeExcerpt(widget.id);}
      else{await widget.store.saveExcerpt(widget.id,widget.title,widget.author,widget.dynasty,widget.quote,
        sourceWork:widget.sourceWork,sourceEdition:widget.sourceEdition,sourceLocation:widget.sourceLocation,
        sourceUrl:widget.sourceUrl,license:widget.license,verification:widget.verification);}
      if(mounted)setState(()=>saved=!saved);
    }catch(_){if(mounted)show('收藏失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final poem=<String,Object?>{'title':widget.title,'author':widget.author,'dynasty':widget.dynasty,'content':widget.quote,'scope':'excerpt'};
    final key='excerpt:v1:'+jsonEncode([widget.dynasty,widget.author,widget.title,widget.quote]);
    final licenseLabel=widget.license??'未注明';
    final verificationLabel=widget.verification??'未注明';
    return Scaffold(appBar:AppBar(title:Text(widget.id.startsWith('preset_')?'自动精选摘句':'经典摘句'),actions:[
      IconButton(onPressed:busy?null:toggle,icon:Icon(saved?Icons.favorite:Icons.favorite_border),tooltip:'收藏名句'),
      IconButton(onPressed:()async{
        final source=widget.sourceWork==null?'':'\n出处：${widget.sourceWork} · ${widget.sourceEdition} · ${widget.sourceLocation}';
        await Clipboard.setData(ClipboardData(text:'${widget.quote}\n——${widget.author}《${widget.title}》'+source));
        if(mounted)show('已复制摘句及出处');
      },icon:const Icon(Icons.copy)),
    ]),body:ListView(padding:const EdgeInsets.all(24),children:[
      Text(widget.title,textAlign:TextAlign.center,style:Theme.of(context).textTheme.titleLarge),
      Text('${widget.dynasty} · ${widget.author}',textAlign:TextAlign.center),
      const SizedBox(height:20),
      SelectableText(widget.quote,textAlign:TextAlign.center,style:const TextStyle(fontSize:24,height:1.8)),
      const SizedBox(height:12),
      Text(widget.verification=='two-source-checked'
        ?'内容包声明已按底本和独立来源核对；APP校验来源字段，不替代学术校勘。'
        :widget.id.startsWith('preset_')
          ?'本摘句来自真实诗库的自动筛选，主题相关性未经人工审核；赏析仅针对当前摘句。'
          :'本页为基础精选摘句，不是完整原文；赏析仅针对当前摘句。编辑选句尚待权威底本复核。'),
      if(widget.sourceWork!=null)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('文本来源与核验',style:TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:6),
        Text('底本：${widget.sourceWork}'),
        if(widget.sourceEdition!=null)Text('版本：${widget.sourceEdition}'),
        if(widget.sourceLocation!=null)Text('位置：${widget.sourceLocation}'),
        Text('许可：$licenseLabel · 核验：$verificationLabel'),
        if(widget.sourceUrl!=null)SelectableText(widget.sourceUrl!),
      ]))),
      OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>JournalEditor(store:widget.store,poem:poem))),icon:const Icon(Icons.edit_note),label:const Text('写入诗词日记')),
      OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>PoetryCardPage(store:widget.store,poem:poem))),icon:const Icon(Icons.image_outlined),label:const Text('制作诗词卡片')),
      if(transferGuides.containsKey(widget.id))OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>PoetryTransferPage(initialId:widget.id))),icon:const Icon(Icons.auto_stories_outlined),label:const Text('作文运用与跨主题迁移')),
      RecitationPanel(text:widget.quote),
      NotesPanel(store:widget.store,cacheKey:key,poem:poem),
    ]));
  }
}
class ExcerptFavorites extends StatefulWidget{
  const ExcerptFavorites({super.key,required this.store});
  final PoetryStore store;
  @override State<ExcerptFavorites> createState()=>_ExcerptFavoritesState();
}
class _ExcerptFavoritesState extends State<ExcerptFavorites>{
  late Future<List<Map<String,Object?>>> rows;
  @override void initState(){super.initState();rows=widget.store.excerpts();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('我的名句收藏')),body:FutureBuilder<List<Map<String,Object?>>>(
    future:rows,builder:(context,snapshot){
      if(snapshot.hasError)return const Center(child:Text('读取收藏失败'));
      if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
      final values=snapshot.data!;
      if(values.isEmpty)return const Center(child:Text('暂无名句收藏，可从人生百境添加'));
      return ListView.builder(itemCount:values.length,itemBuilder:(context,i){
        final r=values[i];
        return Card(child:ListTile(title:Text(r['quote'] as String),subtitle:Text('${r['author']}《${r['title']}》'),onTap:()async{
          await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ExcerptPage(store:widget.store,id:r['id'] as String,title:r['title'] as String,author:r['author'] as String,dynasty:r['dynasty'] as String,quote:r['quote'] as String,
            sourceWork:r['source_work'] as String?,sourceEdition:r['source_edition'] as String?,sourceLocation:r['source_location'] as String?,
            sourceUrl:r['source_url'] as String?,license:r['license'] as String?,verification:r['verification'] as String?)));
          if(mounted)setState(()=>rows=widget.store.excerpts());
        }));
      });
    },
  ));
}

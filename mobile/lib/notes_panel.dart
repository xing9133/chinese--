import 'dart:convert';
import 'package:flutter/material.dart';
import 'ai.dart';
import 'ai_usage.dart';
import 'notes.dart';
import 'store.dart';

class NotesPanel extends StatefulWidget{
  const NotesPanel({super.key,required this.store,required this.cacheKey,required this.poem});
  final PoetryStore store;
  final String cacheKey;
  final Map<String,Object?> poem;
  @override State<NotesPanel> createState()=>_NotesPanelState();
}
class _NotesPanelState extends State<NotesPanel>{
  Map<String,Object?>? record;
  bool busy=true;
  String status='';
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{
      final value=await widget.store.notes(widget.cacheKey);
      if(mounted)setState(()=>record=value);
    }catch(_){if(mounted)setState(()=>status='读取缓存失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> generate()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final current=await widget.store.notes(widget.cacheKey);
      final refresh=current!=null;
      if(!mounted)return;
      final config=await ProviderConfig.load();
      if(!mounted)return;
      if(config==null){setState(()=>status='请在我的 → AI接口设置中配置模型');return;}
      final approved=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(refresh?'重新生成赏析？':'生成赏析？'),
        content:Text('仅发送当前诗词及出处至 ${config.endpoint.host}，可能产生一次API费用。已有缓存不会删除。'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认调用'))]));
      if(approved!=true||!mounted)return;
      final value=await generateNotes(widget.store,config,widget.cacheKey,widget.poem,refresh:refresh);
      if(mounted)setState((){record=value;status='已保存至本地，后续阅读无需联网';});
    }on DailyLimitReached{if(mounted)setState(()=>status='已达到每日AI请求上限，已有缓存仍可阅读');}
    catch(_){if(mounted)setState(()=>status='生成失败，可能已计费；旧缓存仍保留。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final data=record==null?null:jsonDecode(record!['payload'] as String) as Map<String,dynamic>;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Divider(),
      Text(widget.poem['scope']=='excerpt'?'摘句赏析':'释义与深度赏析',style:Theme.of(context).textTheme.titleLarge),
      if(data!=null)...[
        Text('本地缓存 · ${record!['model']} · AI生成，未人工审核',style:Theme.of(context).textTheme.bodySmall),
        for(final entry in noteFields.entries)...[
          const SizedBox(height:12),
          Text(entry.value,style:Theme.of(context).textTheme.titleMedium),
          SelectableText(data[entry.key] as String),
        ],
        const SizedBox(height:12),
        Wrap(spacing:6,children:[for(final k in ['themes','emotions','scenes','imagery'])for(final t in (data[k] as List))Chip(label:Text(t.toString()))]),
        Text('生成时接口报告用量：${record!['usage']}'),
      ]else const Text('尚无缓存。首次生成需主动确认联网及费用。'),
      if(busy)const LinearProgressIndicator(),
      if(status.isNotEmpty)Text(status),
      OutlinedButton.icon(onPressed:busy?null:generate,icon:Icon(data==null?Icons.auto_awesome:Icons.refresh),label:Text(data==null?'AI生成赏析':'重新生成（可能收费）')),
    ]);
  }
}

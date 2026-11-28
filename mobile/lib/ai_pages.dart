import 'package:flutter/material.dart';
import 'ai.dart';
import 'ai_usage.dart';
import 'voice_input.dart';
import 'store.dart';

class ProviderSettings extends StatefulWidget{
  const ProviderSettings({super.key,this.vision=false});
  final bool vision;
  @override State<ProviderSettings> createState()=>_ProviderSettingsState();
}
class _ProviderSettingsState extends State<ProviderSettings>{
  final base=TextEditingController(),model=TextEditingController(),keyText=TextEditingController();
  bool busy=true,hidden=true;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{
      final c=await ProviderConfig.load(vision:widget.vision);
      if(mounted&&c!=null){base.text=c.base;model.text=c.model;keyText.text=c.key;}
    }catch(_){if(mounted)show('无法读取接口配置');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  void show(String text)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));
  Future<void> save()async{
    setState(()=>busy=true);
    try{
      await ProviderConfig(base.text,model.text,keyText.text).save(vision:widget.vision);
      if(mounted)show('已保存，未发送网络请求');
    }catch(_){if(mounted)show('保存失败：检查 HTTPS 地址、模型和密钥');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> clear()async{
    setState(()=>busy=true);
    try{await ProviderConfig.clear(vision:widget.vision);if(mounted){base.clear();model.clear();keyText.clear();show('已清除接口配置');}}
    catch(_){if(mounted)show('清除失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){base.dispose();model.dispose();keyText.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.vision?'图片模型设置':'AI接口设置')),body:ListView(padding:const EdgeInsets.all(20),children:[
    Text(widget.vision?'请配置支持 image_url 图文输入的 OpenAI 兼容多模态模型。与文本接口独立保存。':'支持 DeepSeek 及 OpenAI 兼容文本接口。配置保存在设备安全存储，不内置服务商密钥。'),
    TextField(controller:base,enabled:!busy,decoration:const InputDecoration(labelText:'HTTPS Base URL',hintText:'https://api.example.com/v1'),keyboardType:TextInputType.url),
    TextField(controller:model,enabled:!busy,decoration:const InputDecoration(labelText:'Model')),
    TextField(controller:keyText,enabled:!busy,obscureText:hidden,autocorrect:false,enableSuggestions:false,decoration:InputDecoration(labelText:'API Key',suffixIcon:IconButton(onPressed:()=>setState(()=>hidden=!hidden),icon:Icon(hidden?Icons.visibility_off:Icons.visibility)))),
    const SizedBox(height:20),
    FilledButton(onPressed:busy?null:save,child:const Text('保存接口')),
    OutlinedButton(onPressed:busy?null:clear,child:const Text('清除配置')),
    const Text('仅在主动确认 AI 寻诗时发送输入；可能产生费用。请勿输入敏感个人信息。'),
  ]));
}

class FreeSeek extends StatefulWidget{
  const FreeSeek({super.key,required this.store,required this.openPoem,this.initialQuery=''});
  final PoetryStore store;
  final void Function(Map<String,Object?>) openPoem;
  final String initialQuery;
  @override State<FreeSeek> createState()=>_FreeSeekState();
}
class _FreeSeekState extends State<FreeSeek>{
  late final TextEditingController query;
  bool busy=false,voiceActive=false;
  String status='';
  List<Map<String,Object?>> rows=[];
  @override void initState(){super.initState();query=TextEditingController(text:widget.initialQuery);}
  @override void dispose(){query.dispose();super.dispose();}
  Future<void> run(bool ai)async{
    if(busy||voiceActive)return;
    final input=query.text.trim();
    if(input.isEmpty)return;
    setState(()=>busy=true);
    try{
      if(!ai){
        if(input.length>300)throw const FormatException('本地检索请使用300字符以内的关键字');
        final result=await widget.store.browse(query:input);
        if(mounted)setState((){rows=result;status='本地字词匹配 · ${result.length} 条（最多50条）';});
      }else{
        final config=await ProviderConfig.load();
        if(!mounted)return;
        if(config==null){setState(()=>status='请先配置AI接口');return;}
        final corpusCount=await widget.store.count();
        if(corpusCount==0){if(mounted)setState(()=>status='请先导入原始诗词库，才能核验AI推荐。');return;}
        if(!mounted)return;
        final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('确认联网寻诗'),content:Text('将本次描述发送至 ${config.endpoint.host}，可能产生一次API费用。当前本地共 $corpusCount 首，仅能核验已收录作品；诗库越小，可能漏掉越多真实推荐。'),actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认调用')),
        ]));
        if(yes!=true||!mounted)return;
        final result=await seekAI(widget.store,config,input);
        if(mounted)setState((){rows=result.rows;status='已核验 ${rows.length} 条 · 未核验 ${result.rejected} 条；Token: ${result.usage['total_tokens']??'未报告'}';});
      }
    }on DailyLimitReached{if(mounted)setState(()=>status='已达到每日AI请求上限，可在我的 → AI用量与限额中调整。');}
    catch(_){if(mounted)setState(()=>status=ai?'AI请求或核验失败，可能已产生费用。请检查接口和模型。':'本地检索失败，请检查输入。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('自由寻诗'),actions:[IconButton(onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const ProviderSettings())),icon:const Icon(Icons.settings))]),body:ListView(padding:const EdgeInsets.all(16),children:[
    TextField(controller:query,enabled:!busy&&!voiceActive,minLines:3,maxLines:6,maxLength:2000,decoration:const InputDecoration(hintText:'描述特殊心境、经历或感悟；本地搜索请使用具体关键字。')),
    VoiceInput(enabled:!busy,onListening:(v){if(mounted)setState(()=>voiceActive=v);},onResult:(s){if(mounted)query.text=s.length>2000?s.substring(0,2000):s;}),
    Wrap(spacing:8,children:[
      OutlinedButton(onPressed:busy||voiceActive?null:()=>run(false),child:const Text('本地搜索')),
      FilledButton.icon(onPressed:busy||voiceActive?null:()=>run(true),icon:const Icon(Icons.auto_awesome),label:const Text('AI全局寻诗')),
    ]),
    if(busy)const LinearProgressIndicator(),
    Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Text(status)),
    for(final row in rows)Card(child:ListTile(title:Text('${row['title']} · ${row['author']}'),subtitle:Text('${row['content']}\n${row['reason']??''}',maxLines:6,overflow:TextOverflow.ellipsis),onTap:()=>widget.openPoem(row))),
  ]));
}

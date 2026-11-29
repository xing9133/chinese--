import 'package:flutter/material.dart';
import 'cloud_embedding.dart';
import 'ai_usage.dart';
import 'store.dart';

class EmbeddingSettings extends StatefulWidget{
  const EmbeddingSettings({super.key,required this.store});
  final PoetryStore store;
  @override State<EmbeddingSettings> createState()=>_EmbeddingSettingsState();
}
class _EmbeddingSettingsState extends State<EmbeddingSettings>{
  final keyText=TextEditingController();
  String model=CloudEmbedding.models.first,status='';
  bool busy=true;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{
      final c=await CloudEmbedding.load();
      if(mounted&&c!=null){keyText.text=c.key;if(CloudEmbedding.models.contains(c.model))model=c.model;}
    }catch(_){if(mounted)setState(()=>status='读取失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    setState(()=>busy=true);
    try{await CloudEmbedding(keyText.text,model).save();if(mounted)setState(()=>status='已保存，未发送请求');}
    catch(_){if(mounted)setState(()=>status='配置无效或保存失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> clear()async{
    setState(()=>busy=true);
    try{await CloudEmbedding.clear();if(mounted)setState((){keyText.clear();status='已清除向量接口配置';});}
    catch(_){if(mounted)setState(()=>status='清除失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> probe()async{
    final config=CloudEmbedding(keyText.text,model);
    try{config.validate();}catch(_){setState(()=>status='请先填写有效API Key');return;}
    setState(()=>busy=true);
    try{
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('确认测试云端向量'),content:const Text('向硅基流动发送固定测试句，可能产生API费用，计入本机每日AI限额。不发送收藏或日记。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('开始测试'))]));
      if(yes!=true||!mounted)return;
      final vector=await config.embed(widget.store,'离别之后思念故乡和亲人');
      if(mounted)setState(()=>status='接口返回 ${vector.length} 维有效向量；尚未验证与预计算诗库向量的兼容性。');
    }on DailyLimitReached{if(mounted)setState(()=>status='已达每日调用限额');}
    catch(e){if(mounted)setState(()=>status=e is StateError?e.message.toString():'向量接口测试失败，请检查模型、密钥与网络。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){keyText.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('云端 BGE-M3 设置')),body:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('硅基流动 Embedding · 无需自建服务器。配置独立于聊天和图片模型。'),
    const SelectableText(CloudEmbedding.endpoint),
    DropdownButton<String>(value:model,isExpanded:true,onChanged:busy?null:(v){if(v!=null)setState(()=>model=v);},items:CloudEmbedding.models.map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList()),
    TextField(controller:keyText,enabled:!busy,obscureText:true,autocorrect:false,enableSuggestions:false,decoration:const InputDecoration(labelText:'Embedding API Key')),
    FilledButton(onPressed:busy?null:save,child:const Text('保存')),
    OutlinedButton(onPressed:busy?null:probe,child:const Text('测试1024维向量')),
    TextButton(onPressed:busy?null:clear,child:const Text('清除密钥')),
    if(busy)const LinearProgressIndicator(),
    Text(status),
    const Text('保存后可在自由寻诗中安装本地向量库并尝试全库检索。模型同名及维度一致不能证明跨服务向量完全兼容。'),
  ]));
}

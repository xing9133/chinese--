import 'upstream_corpus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ai.dart';
import 'ai_usage.dart';
import 'voice_input.dart';
import 'store.dart';
import 'semantic_service.dart';
import 'embedding_settings.dart';
import 'cloud_embedding.dart';
import 'search_diagnostics.dart';
import 'local_vectors.dart';
import 'hybrid_search.dart';
import 'vector_compatibility.dart';
import 'vector_download_page.dart';
import 'semantic_rerank.dart';
import 'seek_intent.dart';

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
  List<Map<String,Object?>> semanticOriginal=[];
  String semanticQuery='';
  bool reranked=false;
  String timing='';
  String seekMode='resonance';
  String corpusScope='balanced';
  bool get canRerank=>semanticOriginal.length>=2&&query.text.trim()==semanticQuery;
  @override void initState(){super.initState();query=TextEditingController(text:widget.initialQuery);}
  @override void dispose(){query.dispose();super.dispose();}
  Future<void> run(bool ai)async{
    if(busy||voiceActive)return;
    final input=query.text.trim();
    if(input.isEmpty)return;
    setState((){busy=true;semanticOriginal=[];semanticQuery='';reranked=false;timing='';});
    try{
      if(!ai){
        if(input.length>300)throw const FormatException('本地检索请使用300字符以内的关键字');
        final result=await widget.store.browseUpstream(query:input);
        if(mounted)setState((){rows=result;status='本地字词匹配 · ${result.length} 条（最多50条）';});
      }else{
        final config=await ProviderConfig.load();
        if(!mounted)return;
        if(config==null){setState(()=>status='请先配置AI接口');return;}
        final corpusCount=await widget.store.upstreamCount()??await widget.store.count();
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
  Future<void> semantic()async{
    if(busy||voiceActive)return;
    final input=query.text.trim();
    if(input.isEmpty||input.runes.length>200){setState(()=>status='请输入1–200字符的描述（与上游向量服务限制一致）');return;}
    setState((){busy=true;semanticOriginal=[];semanticQuery='';reranked=false;timing='';});
    try{
      final base=await SemanticService.load();
      final host=SemanticService.endpoint(base,input).host;
      if(!mounted)return;
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('确认联网语义寻诗'),content:Text('本次描述将发送至 $host。服务器可能记录请求或限制用量；不会发送收藏和日记。仅显示本地全文核验通过的结果。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认检索'))]));
      if(yes!=true||!mounted)return;
      final result=await SemanticService.search(widget.store,base,input);
      if(mounted)setState((){
        rows=result.rows;
        semanticOriginal=List.of(result.rows);semanticQuery=input;
        status='服务返回有效候选 ${result.candidateCount} 条 · 本地核验 ${rows.length} 条 · 未核验 ${result.rejected} 条';
        if(result.candidateCount==0)status+='；服务没有返回候选。';
        else if(rows.isEmpty)status+='；请检查本地完整诗库和版本是否一致。';
      });
    }catch(e){if(mounted)setState((){rows=[];status=e is StateError?e.message.toString():'语义检索失败，请检查服务地址、网络及完整诗库。';});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> vectorSeek({bool guided=false})async{
    if(busy||voiceActive)return;
    final input=query.text.trim();
    final scope=corpusScope;
    if(input.isEmpty||input.runes.length>200){setState(()=>status='请输入1–200字符的描述');return;}
    setState((){busy=true;semanticOriginal=[];semanticQuery='';reranked=false;timing='';rows=[];status='检查本地资源';});
    String phase='配置与资源检查';
    try{
      final config=await CloudEmbedding.load();
      if(!mounted)return;
      if(config==null){setState(()=>status='请先保存BGE-M3 API Key。');return;}
      final count=await LocalVectors.ready();
      if(!mounted)return;
      if(count==0){setState(()=>status='请先安装完整诗库及匹配的向量库。');return;}
      final compatibility=await VectorCompatibility.status(config.model);
      if(!mounted)return;
      if(compatibility=='failed'){setState(()=>status='当前模型与预计算向量库的抽样兼容性测试未通过；请在BGE-M3设置重新检测，或改用本地关键词及AI全局寻诗。');return;}
      final textConfig=guided?await ProviderConfig.load():null;
      if(!mounted)return;
      if(guided&&textConfig==null){setState(()=>status='请先配置DeepSeek或兼容文本模型；也可直接使用BGE-M3融合寻诗。');return;}
      final textRemaining=guided?await AiUsage.remaining(widget.store,'text'):0;
      if(!mounted)return;
      // Intent analysis and final reranking are separate, bounded text-AI calls.
      // Require both calls up front so a search is not left half-personalized.
      final textAvailable=guided&&textRemaining>=2;
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(guided?'确认一键智能寻诗':'确认BGE-M3寻诗'),
        content:Text('本次描述将发送至硅基流动生成BGE-M3查询向量，最多一次请求（会话缓存命中时可为0次）。本地向量库共 $count 条记录，检索范围：'+UpstreamCorpus.scopeLabel(scope)+'。结合原始描述及扩展关键词，融合后最多保留50首。'
          +(guided?(textAvailable?' 随后将向 '+textConfig!.endpoint.host+' 发送最多两次文本AI请求：先分析情绪和检索意图，再对前24首已核验候选（每首最多500字）进行情境重排及原文摘句推荐。推荐模式：'+SeekIntent.modeLabel(seekMode)+'。': ' 文本AI今日剩余 $textRemaining 次，不足以完成意图理解和重排，本次只进行BGE-M3检索。'):'')
          +' 不读取日记或收藏。兼容性：$compatibility。网络请求可能计费。'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('检索'))]));
      if(yes!=true||!mounted)return;

      SeekIntent? intent;
      var intentMs=0;
      var intentWarning='';
      if(textAvailable){
        phase='DeepSeek意图理解';
        setState(()=>status='DeepSeek正在理解情绪方向和检索意图…');
        final intentWatch=Stopwatch()..start();
        try{
          intent=await SeekIntent.analyze(widget.store,textConfig!,input,mode:seekMode);
          intentMs=intentWatch.elapsedMilliseconds;
        }catch(_){
          intentWarning='DeepSeek意图理解未完成，已退回原始描述检索';
        }
      }

      final embeddingQuery=intent?.semanticQuery??input;
      if(!mounted)return;
      final cached=config.cached(embeddingQuery);
      phase='云端Embedding';
      setState(()=>status=cached==null?'生成BGE-M3查询向量…':'命中会话向量缓存，无需联网…');
      final watch=Stopwatch()..start();
      final vector=cached??await config.embed(widget.store,embeddingQuery);
      final cloudMs=watch.elapsedMilliseconds;
      phase='本地向量扫描';
      if(mounted)setState(()=>status='查询向量生成成功，正在扫描本地全库…');
      final result=await HybridSearch.search(vector,input,expandedKeywords:intent?.keywords??[],scope:scope,onPhase:(p){phase=p;if(mounted)setState(()=>status='查询向量生成成功 · '+p+'…');});
      if(mounted)setState((){
        rows=result.rows;semanticOriginal=List.of(rows);semanticQuery=input;
        timing='查询向量 '+cloudMs.toString()+' ms · 向量扫描及原文核验 '+result.vectorMs.toString()+' ms · 关键词 '+result.keywordMs.toString()+' ms · 融合 '+result.fusionMs.toString()+' ms'
          +(intentMs>0?' · DeepSeek意图理解 '+intentMs.toString()+' ms':'')
          +(result.rankCacheHit?' · 本地排名缓存命中':'');
        var message=result.keywordWarning==null
          ?'BGE-M3与关键词多路融合 · 向量候选 ${result.vectorCount} · 关键词候选 ${result.keywordCount} · 展示 ${rows.length} 首${cached!=null?' · 缓存命中（0次Embedding API）':''}'
          :'关键词检索失败，已保留 ${rows.length} 首原文核验通过的向量结果；${result.keywordWarning}';
        if(intent!=null)message='已识别情境：${intent.summary} · '+message;
        if(intentWarning.isNotEmpty)message+='；'+intentWarning;
        status=UpstreamCorpus.scopeLabel(scope)+' · '+message+(rows.isEmpty?'；当前范围无候选，可切换全库。':'');
      });
      if(guided&&mounted&&result.rows.length>=2){
        if(!textAvailable){
          setState(()=>status+='；文本AI额度不足2次，保留BGE-M3结果。');
        }else if(intent==null){
          setState(()=>status+='；意图理解未成功，未继续调用重排，保留原始排序。');
        }else{
          final previousStatus=status;
          setState(()=>status='候选已通过本地原文核验，DeepSeek正在按“'+SeekIntent.modeLabel(seekMode)+'”模式进行情境排序…');
          try{
            final aiWatch=Stopwatch()..start();
            final enhanced=await SemanticRerank.guided(widget.store,textConfig!,input,result.rows,intent:intent);
            if(mounted)setState((){
              rows=enhanced;reranked=true;timing+=' · DeepSeek情境重排 '+aiWatch.elapsedMilliseconds.toString()+' ms';
              final annotated=enhanced.where((r)=>r.containsKey('recommended_quote')).length;
              status='智能寻诗完成 · '+SeekIntent.modeLabel(seekMode)+' · 已重排前 '+(result.rows.length<SemanticRerank.maxCandidates?result.rows.length:SemanticRerank.maxCandidates).toString()+' 首 · '+annotated.toString()+' 条原文摘句及推荐理由'+(result.keywordWarning==null?'':'；关键词部分失败，使用核验向量候选');
            });
          }on DailyLimitReached{if(mounted)setState(()=>status=previousStatus+'；文本AI额度不足，原始排序保留。');}
          catch(_){if(mounted)setState(()=>status=previousStatus+'；AI重排或输出核验失败，原始排序保留；已提交请求可能计费。');}
        }
      }
    }on DailyLimitReached{if(mounted)setState(()=>status='已达到每日AI限额');}
    catch(e){if(mounted)setState(()=>status=SearchDiagnostic.from(e,phase).display+'；已提交的云端请求可能计费。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> rerank()async{
    if(busy||voiceActive||!canRerank||reranked)return;
    final original=List<Map<String,Object?>>.of(semanticOriginal);
    final input=semanticQuery;
    setState(()=>busy=true);
    try{
      final config=await ProviderConfig.load();
      if(!mounted)return;
      if(config==null){setState(()=>status='请先配置DeepSeek或兼容文本模型接口；原排序保留。');return;}
      final n=original.length<SemanticRerank.maxCandidates?original.length:SemanticRerank.maxCandidates;
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('确认AI精准重排'),content:Text('将本次描述与前 $n 首已核验诗词（每首最多500字）发送至 ${config.endpoint.host}，使用模型 ${config.model}。可能产生一次API费用，计入每日AI限额。不发送日记、收藏历史或其他个人资料。其余候选保持原顺序。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认重排'))]));
      if(yes!=true||!mounted)return;
      final result=await SemanticRerank.rank(widget.store,config,input,original);
      if(mounted)setState((){rows=result;reranked=true;status='AI已重排前 $n 首核验作品；其余候选保留原序。AI相关性判断未经人工审核。';});
    }on DailyLimitReached{if(mounted)setState(()=>status='已达每日AI次数上限；原排序保留。');}
    catch(_){if(mounted)setState(()=>status='重排失败，原排序保留；请求可能已计费。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('自由寻诗'),actions:[IconButton(onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const ProviderSettings())),icon:const Icon(Icons.settings))]),body:ListView(padding:const EdgeInsets.all(16),children:[
    TextField(controller:query,onChanged:(_)=>setState((){}),enabled:!busy&&!voiceActive,minLines:3,maxLines:6,maxLength:2000,decoration:const InputDecoration(hintText:'描述特殊心境、经历或感悟；本地搜索请使用具体关键字。')),
    VoiceInput(enabled:!busy,onListening:(v){if(mounted)setState(()=>voiceActive=v);},onResult:(s){if(mounted)setState(()=>query.text=s.length>2000?s.substring(0,2000):s);}),
    const Text('向量寻诗范围'),
    Wrap(spacing:8,runSpacing:4,children:[
      for(final scope in ['balanced','core','poetry','all'])
        ChoiceChip(label:Text(UpstreamCorpus.scopeLabel(scope)),selected:corpusScope==scope,onSelected:busy?null:(v){if(v)setState(()=>corpusScope=scope);}),
    ]),
    const Text('经典优先为上游选本标记候选预留召回位置；不等于人工文学质量审核。诗词曲含诗经、楚辞；全库包含经典文献及未分类作品。'),
    const Text('推荐取向'),
    Wrap(spacing:8,runSpacing:4,children:[
      ChoiceChip(label:const Text('心境共鸣'),selected:seekMode=='resonance',onSelected:busy?null:(v){if(v)setState(()=>seekMode='resonance');}),
      ChoiceChip(label:const Text('温柔慰藉'),selected:seekMode=='comfort',onSelected:busy?null:(v){if(v)setState(()=>seekMode='comfort');}),
      ChoiceChip(label:const Text('积极鼓励'),selected:seekMode=='encouragement',onSelected:busy?null:(v){if(v)setState(()=>seekMode='encouragement');}),
    ]),
    Text(switch(seekMode){
      'comfort'=>'先理解当前感受，再寻找温柔、克制的陪伴与安慰。',
      'encouragement'=>'优先寻找希望、勇气、坚持和重新出发的作品。',
      _=>'优先寻找真正表达相近情绪的作品，不把悲观自动改写成励志。',
    }+' 此取向仅用于“一键智能寻诗”。',style:Theme.of(context).textTheme.bodySmall),
    Wrap(spacing:8,children:[
      OutlinedButton(onPressed:busy||voiceActive?null:()=>run(false),child:const Text('本地搜索')),
      TextButton(onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SemanticSettings())),child:const Text('自定义语义服务')),
      FilledButton.icon(onPressed:busy||voiceActive?null:()=>run(true),icon:const Icon(Icons.auto_awesome),label:const Text('AI全局寻诗')),
    ]),
    Card(child:ListTile(title:const Text('云端 BGE-M3 设置'),subtitle:const Text('无需自建服务器；配置独立Embedding API Key'),trailing:const Icon(Icons.chevron_right),onTap:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>EmbeddingSettings(store:widget.store))))),
    Card(child:ListTile(title:const Text('本地向量库管理'),subtitle:const Text('一次下载约198 MB；需先安装完整诗库'),trailing:const Icon(Icons.download),onTap:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>VectorDownloadPage(store:widget.store))))),
    FilledButton.icon(onPressed:busy||voiceActive?null:()=>vectorSeek(guided:true),icon:const Icon(Icons.auto_awesome),label:const Text('一键智能寻诗 · DeepSeek情境理解')),
    OutlinedButton.icon(onPressed:busy||voiceActive?null:()=>vectorSeek(),icon:const Icon(Icons.manage_search),label:const Text('BGE-M3融合寻诗（实验性）')),
    ExpansionTile(title:const Text('备用自定义语义服务（实验性）'),subtitle:const Text('用户实测公开诗泉的两种语义路由均不存在；仅在配置其他可用服务后尝试'),children:[OutlinedButton(onPressed:busy||voiceActive?null:semantic,child:const Text('尝试语义寻诗'))]),
    if(canRerank)Wrap(spacing:8,children:[
      FilledButton.tonalIcon(onPressed:busy||voiceActive||reranked?null:rerank,icon:const Icon(Icons.sort),label:const Text('AI精准重排')),
      if(reranked)TextButton(onPressed:busy||voiceActive?null:()=>setState((){rows=List.of(semanticOriginal);reranked=false;status='已恢复初始检索排序。';}),child:const Text('恢复原排序')),
    ]),
    if(busy)const LinearProgressIndicator(),
    Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Text(status)),
    if(timing.isNotEmpty)SelectableText(timing,style:Theme.of(context).textTheme.bodySmall),
    for(final row in rows)Card(child:ListTile(title:Text('${row['title']} · ${row['author']}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(row['retrieval']?.toString()??''),
      if(row['recommended_quote'] is String)...[
        const Text('推荐摘句 · 原文核验'),
        Text(row['recommended_quote'] as String,style:const TextStyle(fontSize:19,height:1.6)),
        Text('AI推荐理由：${row['ai_recommendation_reason']}',style:Theme.of(context).textTheme.bodySmall),
        TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:"${row['recommended_quote']}\n——${row['author']}《${row['title']}》")),icon:const Icon(Icons.copy),label:const Text('复制摘句及出处')),
      ]else Text('${row['content']}\n${row['reason']??''}',maxLines:6,overflow:TextOverflow.ellipsis),
    ]),onTap:()=>widget.openPoem(row))),
  ]));
}

class SemanticSettings extends StatefulWidget{
  const SemanticSettings({super.key});
  @override State<SemanticSettings> createState()=>_SemanticSettingsState();
}
class _SemanticSettingsState extends State<SemanticSettings>{
  final controller=TextEditingController();
  bool busy=true;
  String status='';
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{final value=await SemanticService.load();if(mounted)controller.text=value;}
    catch(_){if(mounted)setState(()=>status='读取失败');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    setState(()=>busy=true);
    try{await SemanticService.save(controller.text);if(mounted)setState(()=>status='已保存，未联网测试');}
    catch(_){if(mounted)setState(()=>status='请输入有效HTTPS服务根地址');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> probe()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final base=controller.text;
      final host=SemanticService.endpoint(base,'测试').host;
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('测试语义服务'),content:Text('将固定测试句发送至 $host，不发送私人描述、收藏或日记。服务器可能记录请求。'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('开始测试'))]));
      if(yes!=true||!mounted)return;
      final n=await SemanticService.probe(base);
      if(mounted)setState(()=>status=n>0?'语义接口可访问，返回 $n 条有效候选；尚不能证明远端实际使用BGE-M3。':'接口可访问，但未返回候选；不能确认向量检索可用。');
    }catch(e){if(mounted)setState(()=>status=e is StateError?e.message.toString():'测试失败：请检查HTTPS地址、网络或响应格式');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('语义服务设置')),body:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('兼容 chinese-poetry-api 的语义检索服务。默认上游地址不保证开启语义功能。可配置自行部署的HTTPS服务。'),
    TextField(controller:controller,enabled:!busy,decoration:const InputDecoration(labelText:'HTTPS 服务根地址')),
    FilledButton(onPressed:busy?null:save,child:const Text('保存')),
    OutlinedButton(onPressed:busy?null:probe,child:const Text('测试语义接口')),
    TextButton(onPressed:busy?null:()=>controller.text=SemanticService.defaultBase,child:const Text('恢复默认地址')),
    Text(status),
  ]));
}

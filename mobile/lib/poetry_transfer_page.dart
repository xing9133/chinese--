import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'essay_library.dart';
import 'poetry_transfer.dart';
import 'material_library.dart';
import 'material_page.dart';

class PoetryTransferPage extends StatefulWidget {
  const PoetryTransferPage({super.key,this.initialTopic='',this.initialId='',this.library,this.openEssay});
  final String initialTopic,initialId;
  final EssayLibrary? library;
  final void Function(BuildContext,StudyEssay)? openEssay;
  @override State<PoetryTransferPage> createState()=>_PoetryTransferPageState();
}
class _PoetryTransferPageState extends State<PoetryTransferPage>{
  late final controller=TextEditingController();
  late Future<TransferLibrary> data;
  late String topic=widget.initialTopic;
  String query='';
  @override void initState(){super.initState();data=load();}
  Future<TransferLibrary> load()async=>TransferLibrary.fromEssays(widget.library??await EssayLibrary.load());
  @override void dispose(){controller.dispose();super.dispose();}
  void openCard(TransferLibrary lib,TransferCard card,{String topic=''})=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>TransferDetail(library:lib,card:card,initialTopic:topic,openEssay:widget.openEssay)));
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('作文寻诗 · 一诗多用')),body:FutureBuilder<TransferLibrary>(future:data,builder:(context,snapshot){
    if(snapshot.hasError)return Center(child:TextButton(onPressed:()=>setState(()=>data=load()),child:const Text('素材核验失败，点击重试')));
    if(!snapshot.hasData)return const Center(child:CircularProgressIndicator());
    final lib=snapshot.data!;
    final matches=lib.search(query,topic:topic);
    final browse=query.trim().isEmpty&&topic.isEmpty;
    final current=lib.cards.where((c)=>c.id==widget.initialId).toList();
    return ListView(padding:const EdgeInsets.all(16),children:[
      Text('输入作文题目、材料或中心观点',style:Theme.of(context).textTheme.titleLarge),
      const Text('离线词语匹配，不是大模型语义理解。仅推荐已有具体迁移指导且已匹配内置原文的诗句；示范写法待语文教师审阅。'),
      const SizedBox(height:12),
      TextField(controller:controller,maxLines:4,minLines:2,maxLength:2000,onChanged:(v)=>setState((){query=v;topic='';}),decoration:const InputDecoration(border:OutlineInputBorder(),hintText:'例如：当熟悉的方法失效，如何在坚持中学会变通？')),
      Wrap(spacing:8,children:[for(final s in ['坚持还是放弃','换个角度看问题','学以致用','潜移默化的教育'])ActionChip(label:Text(s),onPressed:()=>setState((){controller.text=s;query=s;topic='';}))]),
      TextButton(onPressed:()=>setState((){controller.clear();query='';topic='';}),child:const Text('清空筛选')),
      Text('按立意浏览 · ${lib.topics.length} 个指导主题'),
      Wrap(spacing:8,children:[for(final t in lib.topics)ChoiceChip(label:Text(t),selected:topic==t,onSelected:(v)=>setState((){topic=v?t:'';query='';controller.clear();}))]),
      if(browse)ExpansionTile(
        title:Text('多诗组合论证 · ${transferEnsembles.length} 组'),
        subtitle:const Text('同一立意下比较诗句、串联人物事例'),
        children:[for(final e in transferEnsembles)ListTile(
          title:Text(e.title),subtitle:Text(e.topic+' · '+e.poemIds.length.toString()+' 句名句'),
          trailing:const Icon(Icons.chevron_right),
          onTap:()=>openCard(lib,lib.cards.firstWhere((c)=>c.id==e.poemIds.first),topic:e.topic),
        )],
      ),
      if(current.isNotEmpty&&browse)Card(child:ListTile(title:const Text('当前摘句的写作指导'),subtitle:Text(current.first.source.quote),onTap:()=>openCard(lib,current.first))),
      if(widget.initialId.isNotEmpty&&current.isEmpty&&browse)const Text('当前摘句尚无迁移指导，可浏览其他名句。'),
      const Divider(),
      Text(browse?'全部指导名句 · ${lib.cards.length} 首选摘句':'匹配 ${matches.length} 条 · 依据明确命中的词语'),
      if(!browse&&matches.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('没有可靠的已编写指导。试着提炼中心观点或选择主题；不强行推荐。')),
      if(browse)for(final c in lib.cards)Card(child:ListTile(title:Text(c.source.quote),subtitle:Text('${c.source.author}《${c.source.title}》 · ${c.guide.uses.length} 种用法'),onTap:()=>openCard(lib,c))),
      if(!browse)for(final m in matches)Card(child:ListTile(title:Text(m.card.source.quote),subtitle:Text('${m.card.source.author}《${m.card.source.title}》\n${m.use.topic} · ${m.use.direct?'原意相近':'现代引申'}\n${m.matched.isEmpty?'按主题筛选':'命中：'+m.matched.join('、')}\n${m.use.bridge}'),onTap:()=>openCard(lib,m.card,topic:m.use.topic))),
    ]);
  }));
}
class TransferDetail extends StatefulWidget{
  const TransferDetail({super.key,required this.library,required this.card,this.initialTopic='',this.openEssay});
  final TransferLibrary library;
  final TransferCard card;
  final String initialTopic;
  final void Function(BuildContext,StudyEssay)? openEssay;
  @override State<TransferDetail> createState()=>_TransferDetailState();
}
class _TransferDetailState extends State<TransferDetail>{
  void openMaterial(String id){
    try{
      final material=MaterialLibrary.fromEssays(widget.library.essayLibrary).cards.firstWhere((c)=>c.id==id);
      final open=widget.openEssay;
      if(open!=null){
        Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>MaterialDetail(card:material,openEssay:open)));
      }else{
        showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(material.source.name),content:SingleChildScrollView(child:SelectableText(material.guide.summary+'\n\n出处：'+material.source.source+'\n'+material.source.url+'\n\n'+material.source.note)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('关闭'))]));
      }
    }catch(_){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('关联素材暂不可用')));}
  }
  late TransferUse use=widget.card.guide.uses.firstWhere((u)=>u.topic==widget.initialTopic,orElse:()=>widget.card.guide.uses.first);
  @override Widget build(BuildContext context){
    final card=widget.card;
    final related=widget.library.related(card,use.topic);
    final contrast=transferContrasts[card.id+'|'+use.topic];
    final forms=widget.library.formsFor(card.id,use.topic);
    final ensembles=widget.library.ensemblesFor(card.id,use.topic);
    return Scaffold(appBar:AppBar(title:const Text('一诗多用 · 迁移指导')),body:ListView(padding:const EdgeInsets.all(20),children:[
      SelectableText(card.source.quote,style:Theme.of(context).textTheme.headlineSmall),
      Text('${card.source.dynasty} · ${card.source.author}《${card.source.title}》'),
      TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:'${card.source.quote}\n——${card.source.author}《${card.source.title}》')),icon:const Icon(Icons.copy),label:const Text('复制名句及出处')),
      ExpansionTile(title:const Text('阅读内置原文'),subtitle:const Text('已匹配摘句，非权威底本校勘'),children:[SelectableText(card.original)]),
      Text('原诗语境',style:Theme.of(context).textTheme.titleLarge),Text(card.guide.context),
      const Divider(),
      Text('切换作文主题',style:Theme.of(context).textTheme.titleLarge),
      Wrap(spacing:8,children:[for(final u in card.guide.uses)ChoiceChip(label:Text(u.topic),selected:identical(u,use),onSelected:(_)=>setState(()=>use=u))]),
      Text(use.direct?'原意相近':'现代引申 · 不代表作者原意',style:Theme.of(context).textTheme.labelLarge),
      const SizedBox(height:8),
      Text('立意与原句的联系',style:Theme.of(context).textTheme.titleMedium),Text(use.bridge),
      const SizedBox(height:12),
      Text('写法示范（原创学习例句）',style:Theme.of(context).textTheme.titleMedium),SelectableText(use.example),
      const SizedBox(height:12),
      if(forms.isNotEmpty)...[
        Text('进阶作文写法',style:Theme.of(context).textTheme.titleLarge),
        for(final f in forms)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(f.kind,style:Theme.of(context).textTheme.titleMedium),
          const SizedBox(height:8),
          SelectableText(f.text,style:const TextStyle(height:1.8,fontSize:17)),
          const Divider(),
          Text('写法拆解：'+f.technique),
          TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:f.text)),icon:const Icon(Icons.copy),label:const Text('复制写法示范')),
          if(f.materialId.isNotEmpty)TextButton.icon(onPressed:()=>openMaterial(f.materialId),icon:const Icon(Icons.menu_book),label:const Text('查看人物事迹及出处')),
        ]))),
      ],
      if(ensembles.isNotEmpty)...[
        Text('多诗组合论证',style:Theme.of(context).textTheme.titleLarge),
        for(final e in ensembles)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(e.title,style:Theme.of(context).textTheme.titleMedium),
          const SizedBox(height:8),
          SelectableText(e.text,style:const TextStyle(height:1.8,fontSize:17)),
          Text('写法拆解：'+e.technique),
          TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:e.text)),icon:const Icon(Icons.copy),label:const Text('复制组合段落')),
          for(final id in e.poemIds.where((id)=>id!=card.id))ListTile(
            title:Text(widget.library.cards.firstWhere((c)=>c.id==id).source.quote),
            subtitle:const Text('查看同主题名句及原文'),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>TransferDetail(library:widget.library,card:widget.library.cards.firstWhere((c)=>c.id==id),initialTopic:e.topic,openEssay:widget.openEssay))),
          ),
          for(final id in e.materialIds)TextButton.icon(onPressed:()=>openMaterial(id),icon:const Icon(Icons.menu_book),label:Text(id=='sima-qian'?'司马迁':id=='nan-ren-dong-fast'?'南仁东':id=='tu-youyou'?'屠呦呦':id=='saihanba-forest'?'塞罕坝建设者':id=='song-lian'?'宋濂':id=='hua-luo-geng-applied'?'华罗庚':id=='zou-ji-advice'?'邹忌':id=='shen-kuo-bitan'?'沈括':id=='yu-yi-teaching'?'于漪':id=='zhang-gui-mei-school'?'张桂梅':'查看相关素材')),
        ]))),
      ],
      Text('避免生搬硬套',style:TextStyle(color:Theme.of(context).colorScheme.error,fontWeight:FontWeight.bold)),Text(use.caution),
      const Divider(),
      if(contrast!=null)...[
        Text('误用与修改对照',style:Theme.of(context).textTheme.titleLarge),
        Text('错误示范：'+contrast.wrong,style:TextStyle(color:Theme.of(context).colorScheme.error)),
        Text('问题所在：'+contrast.reason),
        const SizedBox(height:8),
        SelectableText('修改示范：'+contrast.revision),
        const Divider(),
      ],
      Text('同一立意的其他名句',style:Theme.of(context).textTheme.titleLarge),
      if(related.isEmpty)const Text('该主题暂未收录其他有指导的名句。'),
      for(final m in related)Card(child:ListTile(title:Text(m.card.source.quote),subtitle:Text('${m.card.source.author}《${m.card.source.title}》\n${m.use.bridge}'),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>TransferDetail(library:widget.library,card:m.card,initialTopic:m.use.topic,openEssay:widget.openEssay))))),
      if(card.essays.isNotEmpty)...[
        Text('已有引用这句诗的学习范文',style:Theme.of(context).textTheme.titleLarge),
        for(final e in card.essays)ListTile(title:Text(e.title),subtitle:Text(e.topic+' · '+e.genre),onTap:widget.openEssay==null?null:()=>widget.openEssay!(context,e)),
      ],
      const Text('示范只用于学习立意与衔接，不是高考原文，不保证分数。'),
    ]));
  }
}

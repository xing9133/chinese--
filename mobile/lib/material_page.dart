import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'essay_library.dart';
import 'material_library.dart';
import 'writing_study.dart';
import 'writing_widgets.dart';

typedef OpenRelatedEssay=void Function(BuildContext context,StudyEssay essay);

class MaterialBrowser extends StatefulWidget {
  const MaterialBrowser({super.key,required this.library,required this.openEssay,this.study});
  final MaterialLibrary library;
  final WritingStudyStore? study;
  final OpenRelatedEssay openEssay;
  @override State<MaterialBrowser> createState()=>_MaterialBrowserState();
}
class _MaterialBrowserState extends State<MaterialBrowser>{
  final query=TextEditingController();
  String kind='',topic='';
  @override void dispose(){query.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final lib=widget.library;
    final rows=lib.search(query:query.text,kind:kind,topic:topic);
    return Scaffold(appBar:AppBar(title:const Text('作文素材库')),body:ListView(padding:const EdgeInsets.all(16),children:[
      Text('一则事例，多种立意',style:Theme.of(context).textTheme.headlineSmall),
      Text('离线素材 '+lib.cards.length.toString()+' 组 · '+lib.topics.length.toString()+' 个可迁移主题'),
      const Text('史实摘要与出处、原创运用示例、误用提醒及关联范文。示例待教师评阅；传说与史实应区分。'),
      const SizedBox(height:12),
      TextField(controller:query,onChanged:(_)=>setState((){}),decoration:InputDecoration(
        prefixIcon:const Icon(Icons.search),labelText:'搜索人物、典故、主题或出处',
        suffixIcon:IconButton(tooltip:'清空搜索',icon:const Icon(Icons.clear),onPressed:()=>setState(query.clear)))),
      Wrap(spacing:8,children:[
        for(final k in ['',...MaterialLibrary.kinds])ChoiceChip(label:Text(k.isEmpty?'全部类型':k),selected:kind==k,onSelected:(_)=>setState(()=>kind=k)),
      ]),
      DropdownButton<String>(isExpanded:true,value:topic,items:[
        const DropdownMenuItem(value:'',child:Text('全部适用主题')),
        for(final t in lib.topics)DropdownMenuItem(value:t,child:Text(t)),
      ],onChanged:(v)=>setState(()=>topic=v??'')),
      Text('找到 '+rows.length.toString()+' 组素材'),
      if(rows.isEmpty)const Padding(padding:EdgeInsets.all(20),child:Text('没有匹配素材，可更换关键词或清除筛选。')),
      for(final card in rows)Card(child:ListTile(
        title:Text(card.source.name),subtitle:Text(card.source.kind+' · '+card.topics.join(' / ')+'\n'+card.source.source),
        trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>MaterialDetail(card:card,openEssay:widget.openEssay,study:widget.study))),
      )),
    ]));
  }
}

class MaterialDetail extends StatelessWidget {
  const MaterialDetail({super.key,required this.card,required this.openEssay,this.study});
  final WritingMaterial card;
  final WritingStudyStore? study;
  final OpenRelatedEssay openEssay;
  Future<void> copy(BuildContext context,String value)async{
    await Clipboard.setData(ClipboardData(text:value));
    if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制')));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('素材详解'),actions:[if(study!=null)WritingFavoriteButton(study:study!,kind:'material',target:card.id,title:card.source.name)]),
    body:ListView(padding:const EdgeInsets.all(20),children:[
      Text(card.source.name,style:Theme.of(context).textTheme.headlineSmall),
      Text(card.source.kind+' · 离线学习素材'),
      const SizedBox(height:12),
      Text('事迹与文本摘要',style:Theme.of(context).textTheme.titleLarge),
      SelectableText(card.guide.summary,style:const TextStyle(height:1.65)),
      const Divider(),
      Text('按立意学习运用',style:Theme.of(context).textTheme.titleLarge),
      const Text('以下是原创论证段落示例，不是史料原话，也非高考真题范文。'),
      for(final u in card.guide.uses)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(u.topic,style:const TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:6),SelectableText(u.paragraph,style:const TextStyle(height:1.7)),
        Wrap(alignment:WrapAlignment.end,children:[
          TextButton.icon(onPressed:()=>copy(context,u.paragraph),icon:const Icon(Icons.copy),label:const Text('复制示例')),
          if(study!=null)TextButton(onPressed:()async{
            try{final old=await study!.get('excerpt',card.id,u.paragraph);if(old==null)await study!.save('excerpt',card.id,card.source.name,content:u.paragraph);if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(old==null?'已摘抄到学习本':'这段已收藏')));}
            catch(_){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('摘抄失败')));}
          },child:const Text('摘抄示例')),
        ]),
      ]))),
      Text('常见误用与边界',style:Theme.of(context).textTheme.titleLarge),SelectableText(card.source.note),
      const Divider(),
      Text('出处与核查',style:Theme.of(context).textTheme.titleLarge),
      SelectableText(card.source.source),SelectableText(card.source.url),
      TextButton.icon(onPressed:()=>copy(context,card.source.source+'\n'+card.source.url),icon:const Icon(Icons.copy),label:const Text('复制出处')),
      if(card.poems.isNotEmpty)...[
        const Divider(),
        Text('可搭配诗词',style:Theme.of(context).textTheme.titleLarge),
        const Text('为现代写作的主题联想，并非诗词原本描写此事。请先说明事例与诗意的联系。'),
        for(final poem in card.poems)Card(child:ListTile(title:SelectableText(poem.quote),subtitle:Text(poem.dynasty+' · '+poem.author+'《'+poem.title+'》'),trailing:IconButton(icon:const Icon(Icons.copy),tooltip:'复制诗句及出处',onPressed:()=>copy(context,poem.quote+' —— '+poem.author+'《'+poem.title+'》')))),
      ],
      Text('关联范文',style:Theme.of(context).textTheme.titleLarge),
      if(card.essays.isEmpty)const Text('独立素材，尚未关联现有完整范文。可在审题与立意中按主题组合使用。'),
      for(final essay in card.essays)ListTile(title:Text(essay.title),subtitle:Text(essay.topic+' · '+essay.genre),trailing:const Icon(Icons.chevron_right),onTap:()=>openEssay(context,essay)),
    ]),
  );
}

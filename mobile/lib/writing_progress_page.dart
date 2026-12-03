import 'package:flutter/material.dart';
import 'essay_library.dart';
import 'language_training.dart';
import 'language_training_page.dart';
import 'material_library.dart';
import 'store.dart';
import 'writing_study.dart';
import 'writing_drafts.dart';
import 'writing_progress.dart';

class WritingProgressPage extends StatefulWidget{
  const WritingProgressPage({super.key,required this.library,required this.store,required this.openEssay});
  final EssayLibrary library;
  final PoetryStore store;
  final OpenLanguageEssay openEssay;
  @override State<WritingProgressPage> createState()=>_WritingProgressPageState();
}
class _WritingProgressPageState extends State<WritingProgressPage>{
  late final LanguageLibrary language=LanguageLibrary(widget.library);
  late Future<WritingProgress> data;
  @override void initState(){super.initState();data=load();}
  Future<WritingProgress> load()async{
    language.validate();
    final materials=MaterialLibrary.fromEssays(widget.library);
    final study=await WritingStudyStore(widget.store.db).rows();
    final drafts=await DraftStore(widget.store.db).rows();
    return WritingProgress(essays:widget.library,lessons:language.lessons,study:study,revisions:drafts,
      materialIds:materials.cards.map((c)=>c.id).toSet());
  }
  void refresh()=>setState(()=>data=load());
  Future<void> practice(LanguageLesson lesson)async{
    await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>LanguageLessonPage(
      library:language,lesson:lesson,store:widget.store,openEssay:widget.openEssay)));
    if(mounted)refresh();
  }
  Widget metric(String title,String count)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title),Text(count,style:Theme.of(context).textTheme.headlineSmall),
    ])));
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('我的写作成长'),
    actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh),tooltip:'刷新学习记录')]),
    body:FutureBuilder<WritingProgress>(future:data,builder:(context,snapshot){
      if(snapshot.hasError)return Center(child:TextButton(onPressed:refresh,child:const Text('统计读取失败，点击重试')));
      if(snapshot.connectionState!=ConnectionState.done)return const Center(child:CircularProgressIndicator());
      if(!snapshot.hasData)return const Center(child:Text('暂无统计数据'));
      final p=snapshot.data!;
      return ListView(padding:const EdgeInsets.all(16),children:[
        const Text('基于本机已保存的学习活动统计。书签不等于读完，练习覆盖率不等于能力评分。'),
        LayoutBuilder(builder:(context,box){
          final two=box.maxWidth>=340&&MediaQuery.textScalerOf(context).scale(14)<=19;
          final width=two?(box.maxWidth-8)/2:box.maxWidth;
          return Wrap(spacing:8,runSpacing:4,children:[
            SizedBox(width:width,child:metric('有阅读书签的范文','${p.bookmarks} / ${p.essayTotal}')),
            SizedBox(width:width,child:metric('已保存的语言练习','${p.practicedCount} / ${p.lessonTotal}')),
            SizedBox(width:width,child:metric('收藏人物素材','${p.savedMaterials} 组')),
            SizedBox(width:width,child:metric('收藏范文 / 摘抄','${p.savedEssays} 篇 / ${p.excerptCount} 条')),
            SizedBox(width:width,child:metric('个人作文 / 历史版本','${p.draftCount} 篇 / ${p.versionCount} 个')),
            SizedBox(width:width,child:metric('含提纲 / 已有反馈的版本','${p.plannedVersions} / ${p.reviewedVersions}')),
          ]);
        }),
        const SizedBox(height:16),
        Text('专项练习覆盖',style:Theme.of(context).textTheme.titleLarge),
        for(final c in p.categories)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('${c.category} · ${c.saved}/${c.total}'),
            const SizedBox(height:4),LinearProgressIndicator(value:c.ratio),
          ])),
        const SizedBox(height:16),
        Text('建议下一步练习',style:Theme.of(context).textTheme.titleLarge),
        const Text('优先选择记录覆盖较少的类别，同类优先近期学习主题。不是对薄弱能力的诊断。'),
        if(p.recommendations.isEmpty)const Text('当前训练均已有保存记录，可以回顾或修改旧练习。'),
        for(final l in p.recommendations)Card(child:ListTile(title:Text(l.title),subtitle:Text(l.category+' · '+l.topic),
          trailing:const Icon(Icons.chevron_right),onTap:()=>practice(l))),
      ]);
    }));
}

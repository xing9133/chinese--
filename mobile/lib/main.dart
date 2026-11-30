import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'store.dart';
import 'poem_editions.dart';
import 'auto_builder_page.dart';
import 'auto_builder.dart';
import 'corpus_download_page.dart';
import 'anthology.dart';
import 'anthology_page.dart';
import 'scene_browser.dart';
import 'scene_pack.dart';
import 'bundled_preset.dart';
import 'scenes.dart';
import 'ai_pages.dart';
import 'notes_panel.dart';
import 'excerpt_page.dart';
import 'journal_page.dart';
import 'card_page.dart';
import 'usage_page.dart';
import 'recitation.dart';
import 'vision_page.dart';
import 'backup_page.dart';
import 'profile_page.dart';
import 'release_update.dart';
import 'essay_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StartupPage());
}

class StartupPage extends StatefulWidget {
  const StartupPage({super.key});
  @override State<StartupPage> createState()=>_StartupPageState();
}
class _StartupPageState extends State<StartupPage>{
  PoetryStore? store;
  String phase='正在打开本地诗库';
  bool busy=true;
  @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_)=>initialize());}
  Future<void> initialize()async{
    PoetryStore? opened;
    void step(String text){if(mounted)setState(()=>phase=text);}
    try{
      step('正在打开本地诗库');
      opened=await PoetryStore.open();
      step('正在加载人生百境');
      await initializeScenePacks(opened);
      step('正在检查经典选本');
      await installAnthology(opened);
      step('正在检查精选诗库');
      await BundledPreset.install(opened);
      step('正在检查推荐记录');
      await AutoBuilder(opened).pruneExisting();
      if(mounted)setState((){store=opened;busy=false;});
      else await opened.db.close();
    }catch(_){
      await opened?.db.close();
      if(mounted)setState((){busy=false;phase='本地诗库初始化失败，个人数据未主动删除。';});
    }
  }
  @override Widget build(BuildContext context){
    final ready=store;
    if(ready!=null)return PoetryApp(store:ready);
    return MaterialApp(debugShowCheckedModeBanner:false,home:Scaffold(backgroundColor:const Color(0xfff5f2e9),body:Center(child:Padding(padding:const EdgeInsets.all(32),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.auto_stories_outlined,size:52,color:Color(0xff486653)),
      const SizedBox(height:20),const Text('诗境',style:TextStyle(fontSize:36,letterSpacing:8,color:Color(0xff486653))),
      const SizedBox(height:6),const Text('一念一诗，一景一意'),
      const SizedBox(height:32),if(busy)const LinearProgressIndicator(),
      const SizedBox(height:12),Text(phase,textAlign:TextAlign.center),
      if(!busy)OutlinedButton(onPressed:(){setState(()=>busy=true);initialize();},child:const Text('重试')),
    ])))));
  }
}

class PoetryApp extends StatelessWidget {
  const PoetryApp({super.key, required this.store});
  final PoetryStore store;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '诗境',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff486653)), scaffoldBackgroundColor: const Color(0xfff5f2e9)),
    home: Home(store: store),
  );
}

String field(Map<String,Object?> row, String key) => (row[key] ?? '').toString();

class Home extends StatefulWidget {
  const Home({super.key,required this.store});
  final PoetryStore store;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab=0, revision=0;
  bool importing=false;
  Future<void> importCorpus() async {
    if (importing) return;
    setState(()=>importing=true);
    try {
      final selection=await FilePicker.platform.pickFiles(type: FileType.any,allowMultiple:false,withData:false);
      if (selection==null) return;
      final path=selection.files.single.path;
      if (path==null) throw const FormatException('无法读取文件');
      final count=await widget.store.importJsonl(path);
      if (!mounted) return;
      setState(()=>revision++);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('新增 $count 首诗词')));
    } catch (_) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('导入失败：请选择由 PoetryAtlas 导出的 JSONL 文件。')));
    } finally {
      if(mounted) setState(()=>importing=false);
    }
  }

  Future<void> importContent()async{
    if(importing)return;
    setState(()=>importing=true);
    try{
      final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:false);
      if(picked==null)return;
      final path=picked.files.single.path;
      if(path==null)throw const FormatException('无法读取文件');
      final n=await importScenePack(widget.store,path);
      final removed=await AutoBuilder(widget.store).pruneExisting();
      if(mounted){
        setState(()=>revision++);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('精选包已导入，新增 $n 条摘句；清理 $removed 条重复推荐')));
      }
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('精选包导入失败：格式、主题或ID冲突。')));}
    finally{if(mounted)setState(()=>importing=false);}
  }
  @override
  Widget build(BuildContext context) {
    final pages=<Widget>[
      Today(store:widget.store,onBrowse:()=>setState(()=>tab=1),onImport:importCorpus,importing:importing),
      Library(store:widget.store),
      Column(children:[
        ListTile(leading:const Icon(Icons.bookmark_outline),title:const Text('我的名句收藏'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ExcerptFavorites(store:widget.store)))),
        Expanded(child:Library(store:widget.store,onlyFavorites:true)),
      ]),
      ListView(padding:const EdgeInsets.all(20),children:[
        const Text('我的诗境',style:TextStyle(fontSize:24)),
        ListTile(leading:const Icon(Icons.edit_note),title:const Text('诗词日记'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>JournalPage(store:widget.store)))),
        ListTile(leading:const Icon(Icons.insights),title:const Text('文学偏好与推荐'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>LiteraryProfile(store:widget.store)))),
        const Divider(),
        ListTile(leading:const Icon(Icons.backup_outlined),title:const Text('个人数据备份与恢复'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>BackupPage(store:widget.store)))),
        const Divider(),
        ListTile(leading:const Icon(Icons.data_usage),title:const Text('AI用量与限额'),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>UsagePage(store:widget.store)))),
        const Text('精选内容管理',style:TextStyle(fontSize:24)),
        Text('基础精选摘句：${classics.length} 条 · 优先精选新增 ${BundledPreset.priorityCount} 条 · 内置自动精选 ${BundledPreset.count} 条主题关联（${BundledPreset.distinctExcerpts} 条不同原作与摘句组合）'),
        if(skippedScenePacks>0)Text('有 $skippedScenePacks 个旧精选包因冲突未加载，原文件仍保留。'),
        OutlinedButton.icon(onPressed:importing?null:importContent,icon:const Icon(Icons.library_add),label:const Text('导入精选诗词包 JSON')),
        const Divider(),
        const Text('本地诗词库',style:TextStyle(fontSize:24)),
        const SizedBox(height:12),
        FutureBuilder<int>(future:widget.store.count(),builder:(context,snapshot)=>Text('本地共有：${snapshot.data ?? "—"} 首')),
        const SizedBox(height:16),
        OutlinedButton.icon(onPressed:importing?null:()async{
          await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>CorpusDownloadPage(store:widget.store)));
          if(mounted)setState(()=>revision++);
        },icon:const Icon(Icons.cloud_download_outlined),label:const Text('下载并导入诗词库')),
        FilledButton.icon(onPressed:importing?null:importCorpus,icon:const Icon(Icons.download),label:Text(importing?'正在导入…':'导入诗词 JSONL')),
        OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const ProviderSettings())),icon:const Icon(Icons.settings),label:const Text('AI接口设置')),
        const Divider(),
        ListTile(leading:const Icon(Icons.system_update_alt),title:const Text('版本信息与检查更新'),subtitle:const Text('仅手动联网检查诗境正式发布版本'),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const ReleaseUpdatePage()))),
        const Padding(padding:EdgeInsets.symmetric(vertical:16),child:Text('原文、收藏及笔记保存在设备本地。AI寻诗需主动确认联网和费用。')),
      ]),
    ];
    return Scaffold(appBar:AppBar(title:const Text('诗境 · PoetryAtlas')),body:KeyedSubtree(key:ValueKey('$tab:$revision'),child:pages[tab]),
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:importing?null:(i)=>setState(()=>tab=i),destinations:const [
        NavigationDestination(icon:Icon(Icons.home_outlined),label:'首页'),
        NavigationDestination(icon:Icon(Icons.search),label:'诗库'),
        NavigationDestination(icon:Icon(Icons.favorite_border),label:'收藏'),
        NavigationDestination(icon:Icon(Icons.person_outline),label:'我的'),
      ]));
  }
}

class Today extends StatelessWidget {
  const Today({super.key,required this.store,required this.onBrowse,required this.onImport,required this.importing});
  final PoetryStore store;
  final VoidCallback onBrowse,onImport;
  final bool importing;
  void openPoem(BuildContext context, Map<String,Object?> row) {
    Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Detail(store:store,row:row)));
  }
  void openSearch(BuildContext context,[String query='']) {
    Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>FreeSeek(store:store,initialQuery:query,openPoem:(row)=>openPoem(context,row))));
  }
  @override
  Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(20),children:[
    Text('一念一诗，一景一意',style:Theme.of(context).textTheme.headlineSmall),
    const SizedBox(height:20),
    Card(child:ListTile(
      leading:const Icon(Icons.auto_stories),
      title:const Text('人生百境'),
      subtitle:Text('${sceneGroups.length}大类 · ${sceneGroups.fold<int>(0,(n,g)=>n+g.scenes.length)}种情境 · ${sceneGroups.fold<int>(0,(n,g)=>n+g.scenes.fold<int>(0,(m,s)=>m+s.ids.length+BundledPreset.topicCount(s.name)))}条主题摘句关联\n基础精选 ${classics.length} 条 · 优先精选新增 ${BundledPreset.priorityCount} 条'),
      trailing:const Icon(Icons.chevron_right),
      onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SceneBrowser(
        store:store,
        openPoem:(row)=>openPoem(context,row),
        openSearch:(query)=>openSearch(context,query),
      ))))),
    Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Wrap(spacing:8,runSpacing:4,children:[
      for(var i=0;i<sceneGroups.length;i++)ActionChip(label:Text(sceneGroups[i].name),onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SceneBrowser(store:store,initialGroup:i,openPoem:(row)=>openPoem(context,row),openSearch:(query)=>openSearch(context,query))))),
    ])),
    const SizedBox(height:12),
    FilledButton.icon(onPressed:()=>openSearch(context),icon:const Icon(Icons.auto_awesome),label:const Text('自由寻诗 · AI')),
    const SizedBox(height:20),
    OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>VisionPage(store:store,openPoem:(row)=>openPoem(context,row)))),icon:const Icon(Icons.photo_camera_outlined),label:const Text('以图寻诗')),
    const SizedBox(height:20),
    Card(child:ListTile(leading:const Icon(Icons.school_outlined),title:const Text('诗文入作文'),subtitle:const Text('高中写作 · 原创范文、诗词引用、结构拆解、素材迁移'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>EssayPage(store:store))))),
    const SizedBox(height:20),
    Card(child:ListTile(leading:const Icon(Icons.library_books),title:const Text('经典选本'),subtitle:const Text('唐诗三百首 · 水墨唐诗 · 离线阅读'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>AnthologyPage(store:store,openPoem:(row)=>openPoem(context,row)))))),
    const SizedBox(height:20),
    Card(child:ListTile(leading:const Icon(Icons.auto_fix_high),title:const Text('一键精选构建'),subtitle:const Text('本地自动匹配150种主题 · 无需AI费用'),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>AutoBuilderPage(store:store,openPoem:(row)=>openPoem(context,row)))))),
    const Text('每日诗词'),
    FutureBuilder<Map<String,Object?>?>(future:store.daily(),builder:(context,snapshot){
      if(snapshot.hasError) return const Text('读取诗词失败');
      if(snapshot.connectionState!=ConnectionState.done) return const LinearProgressIndicator();
      final row=snapshot.data;
      if(row==null) return Card(child:Padding(padding:const EdgeInsets.all(20),child:Column(children:[
        const Text('尚未导入诗词库'),
        FilledButton(onPressed:importing?null:onImport,child:Text(importing?'导入中…':'导入真实诗词')),
      ])));
      return Card(child:InkWell(onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Detail(store:store,row:row))),child:Padding(padding:const EdgeInsets.all(24),child:Column(children:[
        Text(field(row,'title'),style:Theme.of(context).textTheme.titleLarge),
        Text('${field(row,'dynasty')} · ${field(row,'author')}'),
        const SizedBox(height:18),
        Text(field(row,'content'),textAlign:TextAlign.center,style:const TextStyle(fontSize:20,height:1.8)),
      ]))));
    }),
    const SizedBox(height:20),
    OutlinedButton.icon(onPressed:onBrowse,icon:const Icon(Icons.search),label:const Text('浏览与搜索诗词')),
  ]);
}

class Library extends StatefulWidget {
  const Library({super.key,required this.store,this.onlyFavorites=false,this.initialQuery=''});
  final PoetryStore store;
  final bool onlyFavorites;
  final String initialQuery;
  @override
  State<Library> createState()=>_LibraryState();
}
class _LibraryState extends State<Library>{
  final query=TextEditingController();
  List<Map<String,Object?>> rows=[];
  bool busy=false,more=true;
  bool full=false,traditional=false,available=false;
  String? error;
  String activeQuery='';
  @override
  void initState(){super.initState(); query.text=widget.initialQuery; initialize();}
  Future<void> initialize()async{
    if(!widget.onlyFavorites){try{final n=await widget.store.upstreamCount();if(!mounted)return;setState((){available=n!=null;full=available;});}catch(_){}}
    if(mounted)await load(reset:true);
  }
  @override
  void dispose(){query.dispose();super.dispose();}
  Future<void> load({bool reset=false}) async {
    if(busy)return;
    setState((){
      busy=true;error=null;
      if(reset){rows=[];more=true;activeQuery=query.text;}
    });
    try{
      final data=widget.onlyFavorites?await widget.store.favorites(offset:rows.length):full?await widget.store.browseUpstream(query:activeQuery,traditional:traditional,offset:rows.length):await widget.store.browse(query:activeQuery,offset:rows.length);
      if(mounted)setState((){rows.addAll(data);more=data.length==50;});
    }catch(_){if(mounted)setState(()=>error='读取失败，请重试。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context)=>Column(children:[
    if(!widget.onlyFavorites&&available) Wrap(spacing:8,children:[
      ChoiceChip(label:const Text('完整诗库'),selected:full,onSelected:busy?null:(_){setState(()=>full=true);load(reset:true);}),
      ChoiceChip(label:const Text('内置及个人库'),selected:!full,onSelected:busy?null:(_){setState(()=>full=false);load(reset:true);}),
      if(full) ChoiceChip(label:Text(traditional?'繁体':'简体'),selected:traditional,onSelected:busy?null:(v){setState(()=>traditional=v);load(reset:true);}),
    ]),
    if(!widget.onlyFavorites) Padding(padding:const EdgeInsets.all(12),child:TextField(controller:query,maxLength:300,enabled:!busy,onSubmitted:(_)=>load(reset:true),decoration:InputDecoration(hintText:'诗名、作者、朝代或原句',counterText:'',suffixIcon:IconButton(onPressed:busy?null:()=>load(reset:true),icon:const Icon(Icons.search))))),
    Expanded(child:ListView.builder(itemCount:rows.length+1,itemBuilder:(context,i){
      if(i==rows.length){
        if(busy)return const Padding(padding:EdgeInsets.all(24),child:Center(child:CircularProgressIndicator()));
        if(error!=null)return TextButton(onPressed:()=>load(),child:Text(error!));
        if(rows.isEmpty)return const Center(child:Padding(padding:EdgeInsets.all(24),child:Text('暂无诗词')));
        return more?TextButton(onPressed:()=>load(),child:const Text('加载更多')):const Center(child:Text('已到底部'));
      }
      final row=rows[i];
      return ListTile(title:Text(field(row,'title')),subtitle:Text('${field(row,'dynasty')} · ${field(row,'author')}\n${field(row,'content')}',maxLines:3,overflow:TextOverflow.ellipsis),isThreeLine:true,trailing:const Icon(Icons.chevron_right),onTap:()async{
        await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Detail(store:widget.store,row:row)));
        if(mounted&&widget.onlyFavorites)await load(reset:true);
      });
    })),
  ]);
}

class Detail extends StatefulWidget{
  const Detail({super.key,required this.store,required this.row});
  final PoetryStore store;
  final Map<String,Object?> row;
  @override
  State<Detail> createState()=>_DetailState();
}
class _DetailState extends State<Detail>{
  bool saved=false,busy=true,showModern=true;
  double readingSize=23;
  bool centered=true;
  PoemEdition? get edition=>PoemEdition.match(field(widget.row,'author'),field(widget.row,'title'),field(widget.row,'content'));
  String get reading=>edition==null?field(widget.row,'content'):(showModern?edition!.modern:edition!.ancient);
  Map<String,Object?> get readingRow=>edition==null?widget.row:{...widget.row,'content':reading};
  String get id=>field(widget.row,'id');
  @override
  void initState(){super.initState();refresh();}
  Future<void> refresh()async{
    try{
      await widget.store.rememberPoem(widget.row);
      final value=await widget.store.isFavorite(id);
      if(mounted)setState(()=>saved=value);
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('读取收藏失败')));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> toggle()async{
    setState(()=>busy=true);
    try{
      if(saved){await widget.store.removeFavorite(id);}else{await widget.store.favorite(id);}
      await refresh();
    }catch(_){if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('收藏操作失败')));}}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(field(widget.row,'title')),actions:[
    IconButton(onPressed:busy?null:toggle,icon:Icon(saved?Icons.favorite:Icons.favorite_border)),
    IconButton(onPressed:()async{
      await Clipboard.setData(ClipboardData(text:'$reading\n——${field(widget.row,'author')}《${field(widget.row,'title')}》'));
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('已复制原文与出处')));
    },icon:const Icon(Icons.copy)),
  ]),body:ListView(padding:const EdgeInsets.all(24),children:[
    Text(field(widget.row,'title'),textAlign:TextAlign.center,style:Theme.of(context).textTheme.headlineMedium),
    Text('${field(widget.row,'dynasty')} · ${field(widget.row,'author')}',textAlign:TextAlign.center),
    const SizedBox(height:30),
    if(edition!=null)...[
      SegmentedButton<bool>(segments:const [ButtonSegment(value:true,label:Text('通行本')),ButtonSegment(value:false,label:Text('上游异文'))],selected:{showModern},onSelectionChanged:(v)=>setState(()=>showModern=v.single)),
      const SizedBox(height:12),Text(edition!.note,textAlign:TextAlign.center),
    ],
    ExpansionTile(title:const Text('阅读设置'),leading:const Icon(Icons.text_fields),children:[
      Row(children:[const Text('字号'),Expanded(child:Slider(value:readingSize,min:16,max:32,divisions:8,label:readingSize.round().toString(),onChanged:(v)=>setState(()=>readingSize=v)))]),
      SwitchListTile(title:const Text('居中排版'),subtitle:const Text('长篇古文可关闭居中'),value:centered,onChanged:(v)=>setState(()=>centered=v)),
    ]),
    Card(elevation:0,color:const Color(0xfffffcf4),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),side:const BorderSide(color:Color(0xffddd6c5))),child:Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:28),child:SelectableText(reading,textAlign:centered?TextAlign.center:TextAlign.start,style:TextStyle(fontSize:readingSize,height:1.95,letterSpacing:0.6,color:const Color(0xff273c31))))),
    if(field(widget.row,'retrieval').isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text('检索来源：'+field(widget.row,'retrieval'),style:Theme.of(context).textTheme.bodySmall,textAlign:TextAlign.center)),
    if(field(widget.row,'reason').isNotEmpty)...[
      const SizedBox(height:20),const Text('AI寻诗推荐理由（未人工审核）'),Text(field(widget.row,'reason')),
    ],
    const SizedBox(height:20),
    OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>JournalEditor(store:widget.store,poem:{...readingRow,'scope':'full'}))),icon:const Icon(Icons.edit_note),label:const Text('写入诗词日记')),
    OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>PoetryCardPage(store:widget.store,poem:{...readingRow,'scope':'full'}))),icon:const Icon(Icons.image_outlined),label:const Text('制作诗词卡片')),
    RecitationPanel(text:reading),
    NotesPanel(store:widget.store,cacheKey:edition==null?'poem:v1:$id':'poem:v1:$id:edition:$showModern',poem:{...readingRow,'scope':'full'}),
  ]));
}

import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

class PoetryCardPage extends StatefulWidget{
  const PoetryCardPage({super.key,required this.poem});
  final Map<String,Object?> poem;
  @override State<PoetryCardPage> createState()=>_PoetryCardPageState();
}
class _PoetryCardPageState extends State<PoetryCardPage>{
  final boundary=GlobalKey();
  late final TextEditingController quote;
  final note=TextEditingController();
  String selected='';
  int theme=0;
  bool square=false,busy=false;
  static const palettes=[
    [Color(0xfff3efe3),Color(0xff293c35),Color(0xffa13b36)],
    [Color(0xffe0ebe3),Color(0xff284d40),Color(0xff95733d)],
    [Color(0xff182d39),Color(0xffedf1e7),Color(0xffc5a577)],
    [Color(0xfffffaf0),Color(0xff46372b),Color(0xffa55439)],
  ];
  String get source=>widget.poem['content'].toString();
  String get attribution=>'${widget.poem['dynasty']} · ${widget.poem['author']}《${widget.poem['title']}》';
  @override void initState(){
    super.initState();
    final first=RegExp(r'[^。！？\n]+[。！？]?').firstMatch(source)?.group(0)?.trim()??source;
    selected=String.fromCharCodes(first.runes.take(60));
    if(widget.poem['scope']=='excerpt'&&source.runes.length<=120)selected=source;
    quote=TextEditingController(text:selected);
  }
  @override void dispose(){quote.dispose();note.dispose();super.dispose();}
  void message(String s)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));
  bool updateQuote(){
    final value=quote.text.trim();
    if(value.isEmpty||value.runes.length>120||!source.contains(value)){
      message('请选择原文中的连续摘句（最多120字，标点保持一致）');return false;
    }
    setState(()=>selected=value);return true;
  }
  Future<void> export()async{
    if(busy||!updateQuote())return;
    setState(()=>busy=true);
    ui.Image? image;
    try{
      await WidgetsBinding.instance.endOfFrame;
      if(!mounted)return;
      final box=boundary.currentContext?.findRenderObject();
      if(box is! RenderRepaintBoundary)throw StateError('预览未就绪');
      image=await box.toImage(pixelRatio:3);
      final data=await image.toByteData(format:ui.ImageByteFormat.png);
      if(data==null)throw StateError('PNG编码失败');
      final path=await FilePicker.platform.saveFile(dialogTitle:'保存诗词卡片',fileName:'poetryatlas.png',type:FileType.custom,allowedExtensions:['png'],bytes:data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));
      if(mounted&&path!=null)message('PNG已保存');
    }catch(_){if(mounted)message('导出失败，请重试或检查存储权限');}
    finally{image?.dispose();if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final colors=palettes[theme];
    return Scaffold(appBar:AppBar(title:const Text('诗词卡片')),body:ListView(padding:const EdgeInsets.all(16),children:[
      TextField(controller:quote,enabled:!busy,maxLength:120,maxLines:4,decoration:const InputDecoration(labelText:'原文摘句（须与原文一致）')),
      TextField(controller:note,enabled:!busy,maxLength:300,maxLines:3,decoration:const InputDecoration(labelText:'个人感悟（仅用于复制配文）')),
      Wrap(spacing:8,children:[
        for(int i=0;i<4;i++)ChoiceChip(label:Text(['水墨','青玉','夜色','古笺'][i]),selected:theme==i,onSelected:busy?null:(_)=>setState(()=>theme=i)),
        FilterChip(label:const Text('正方形'),selected:square,onSelected:busy?null:(v)=>setState(()=>square=v)),
      ]),
      const SizedBox(height:12),
      FittedBox(fit:BoxFit.scaleDown,child:RepaintBoundary(key:boundary,child:SizedBox(width:360,height:square?360:480,child:ColoredBox(color:colors[0],child:Padding(
        padding:const EdgeInsets.all(16),child:DecoratedBox(decoration:BoxDecoration(border:Border.all(color:colors[2])),child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
          Text('诗 境',style:TextStyle(color:colors[2],letterSpacing:5,fontSize:14)),
          Expanded(child:Center(child:FittedBox(fit:BoxFit.scaleDown,child:SizedBox(width:280,child:Text(selected,textAlign:TextAlign.center,style:TextStyle(fontSize:selected.runes.length>80?15:selected.runes.length>40?19:25,color:colors[1],height:1.65)))))),
          Text(attribution,textAlign:TextAlign.center,maxLines:3,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:colors[1])),
          const SizedBox(height:8),
          Text('POETRYATLAS',style:TextStyle(color:colors[2],fontSize:9,letterSpacing:2)),
        ])))))))),
      const SizedBox(height:12),
      OutlinedButton(onPressed:busy?null:()=>updateQuote(),child:const Text('更新预览')),
      FilledButton.icon(onPressed:busy?null:export,icon:const Icon(Icons.download),label:Text(busy?'导出中…':'保存高清PNG')),
      OutlinedButton.icon(onPressed:busy?null:()async{
        if(!updateQuote())return;
        final prefix=note.text.trim();
        await Clipboard.setData(ClipboardData(text:(prefix.isEmpty?'':prefix+'\n\n')+selected+'\n——'+attribution));
        if(mounted)message('已复制朋友圈配文');
      },icon:const Icon(Icons.copy),label:const Text('复制朋友圈配文')),
      const Text('图片与文字在本地生成，不调用模型。'),
    ]));
  }
}

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'ai.dart';
import 'ai_usage.dart';
import 'ai_pages.dart';
import 'store.dart';

Future<Uint8List> sanitizePhoto(XFile file)async{
  if(await file.length()>12*1024*1024)throw const FormatException('图片超过12 MiB');
  final bytes=await file.readAsBytes();
  final buffer=await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try{
    descriptor=await ui.ImageDescriptor.encoded(buffer);
    final w=descriptor.width,h=descriptor.height;
    if(w<=0||h<=0||w*h>40000000)throw const FormatException('图片尺寸过大');
    final scale=(w>h?w:h)>1024?1024/(w>h?w:h):1.0;
    codec=await descriptor.instantiateCodec(targetWidth:(w*scale).round().clamp(1,1024).toInt(),targetHeight:(h*scale).round().clamp(1,1024).toInt());
    image=(await codec.getNextFrame()).image;
    final png=await image.toByteData(format:ui.ImageByteFormat.png);
    if(png==null||png.lengthInBytes>5*1024*1024)throw const FormatException('图片转换失败');
    return png.buffer.asUint8List(png.offsetInBytes,png.lengthInBytes);
  }finally{image?.dispose();codec?.dispose();descriptor?.dispose();buffer.dispose();}
}

class VisionPage extends StatefulWidget{
  const VisionPage({super.key,required this.store,required this.openPoem});
  final PoetryStore store;
  final void Function(Map<String,Object?>) openPoem;
  @override State<VisionPage> createState()=>_VisionPageState();
}
class _VisionPageState extends State<VisionPage>{
  final picker=ImagePicker();
  final query=TextEditingController();
  Uint8List? photo;
  bool busy=false;
  String status='';
  List<Map<String,Object?>> rows=[];
  @override void dispose(){query.dispose();super.dispose();}
  Future<void> pick(ImageSource source)async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final file=await picker.pickImage(source:source,maxWidth:1600,maxHeight:1600,imageQuality:90);
      if(file==null)return;
      final sanitized=await sanitizePhoto(file);
      if(mounted)setState((){photo=sanitized;rows=[];status='已在本机缩小并重新编码图片，尚未发送。';});
    }catch(_){if(mounted)setState(()=>status='图片读取失败或尺寸过大');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> seek()async{
    if(busy||photo==null)return;
    final data=photo!;
    final input=query.text.trim();
    setState(()=>busy=true);
    try{
      final config=await ProviderConfig.load(vision:true);
      if(!mounted)return;
      if(config==null){setState(()=>status='请先配置支持图片输入的模型');return;}
      final count=await widget.store.count();
      if(!mounted)return;
      if(count==0){setState(()=>status='请先导入诗库');return;}
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('确认发送图片？'),content:Text('将缩小后的图片与描述发送到 ${config.endpoint.host}，可能计费。本地仅能核验 $count 首已收录作品。重新编码已移除原始EXIF，画面仍可能包含敏感信息。'),actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('确认发送')),
      ]));
      if(yes!=true||!mounted)return;
      final result=await seekAI(widget.store,config,input,imageDataUrl:'data:image/png;base64,${base64Encode(data)}');
      if(mounted)setState((){rows=result.rows;status='核验通过 ${rows.length} 条 · 未核验 ${result.rejected} 条 · Token ${result.usage['total_tokens']??'未报告'}';});
    }on DailyLimitReached{if(mounted)setState(()=>status='已达到每日AI请求上限');}
    catch(_){if(mounted)setState(()=>status='图片寻诗失败，请检查接口；若已发送请求，可能已计费。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('以图寻诗'),actions:[
    IconButton(onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const ProviderSettings(vision:true))),icon:const Icon(Icons.settings)),
  ]),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('选择风景或生活照片，AI理解景物后推荐诗词。图片仅在确认后发送。'),
    Wrap(spacing:8,children:[
      OutlinedButton.icon(onPressed:busy?null:()=>pick(ImageSource.gallery),icon:const Icon(Icons.photo_library),label:const Text('相册')),
      OutlinedButton.icon(onPressed:busy?null:()=>pick(ImageSource.camera),icon:const Icon(Icons.camera_alt),label:const Text('拍照')),
      if(photo!=null)TextButton(onPressed:busy?null:()=>setState((){photo=null;rows=[];status='';}),child:const Text('移除图片')),
    ]),
    if(photo!=null)Image.memory(photo!,height:220,fit:BoxFit.contain),
    TextField(controller:query,enabled:!busy,maxLength:2000,maxLines:3,decoration:const InputDecoration(hintText:'可补充此刻的心境（可选）')),
    FilledButton.icon(onPressed:busy||photo==null?null:seek,icon:const Icon(Icons.auto_awesome),label:const Text('根据图片寻诗')),
    if(busy)const LinearProgressIndicator(),
    Text(status),
    for(final row in rows)Card(child:ListTile(title:Text('${row['title']} · ${row['author']}'),subtitle:Text('${row['content']}\n${row['reason']??''}',maxLines:6,overflow:TextOverflow.ellipsis),onTap:()=>widget.openPoem(row))),
  ]));
}

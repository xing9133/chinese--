import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PoetryRelease {
  const PoetryRelease(this.tag,this.code,this.version);
  final String tag,version;
  final int code;
  static final pattern=RegExp(r'^poetryatlas-v(\d+\.\d+\.\d+)-build([1-9]\d{0,9})$');
  static PoetryRelease? latest(Object? raw){
    if(raw is! List)throw const FormatException('发布列表格式无效');
    PoetryRelease? best;
    for(final item in raw.take(100)){
      if(item is! Map||item['draft']!=false||item['prerelease']!=false)continue;
      final tag=item['tag_name'];
      if(tag is! String)continue;
      final match=pattern.firstMatch(tag);
      if(match==null)continue;
      final assets=item['assets'];
      if(assets is! List||!assets.any((a)=>a is Map&&a['name']=='PoetryAtlas-android-release.apk'&&a['state']=='uploaded'&&a['size'] is int&&(a['size'] as int)>0))continue;
      if(!assets.any((a)=>a is Map&&a['name']=='SHA256SUMS.txt'&&a['state']=='uploaded'))continue;
      final code=int.parse(match.group(2)!);
      if(code>2100000000)continue;
      if(best==null||code>best.code)best=PoetryRelease(tag,code,match.group(1)!);
    }
    return best;
  }
  static Future<PoetryRelease?> check()async{
    final client=HttpClient()..connectionTimeout=const Duration(seconds:15);
    try{
      return await (()async{
        final req=await client.getUrl(Uri.parse('https://api.github.com/repos/xing9133/chinese--/releases?per_page=100'));
        req.followRedirects=false;
        req.headers.set(HttpHeaders.acceptHeader,'application/vnd.github+json');
        req.headers.set(HttpHeaders.userAgentHeader,'PoetryAtlas-Android');
        final res=await req.close();
        if(res.statusCode!=200)throw StateError('GitHub请求失败（HTTP '+res.statusCode.toString()+'）');
        final bytes=<int>[];
        await for(final chunk in res){
          if(bytes.length+chunk.length>4*1024*1024)throw const FormatException('发布列表过大');
          bytes.addAll(chunk);
        }
        return latest(jsonDecode(utf8.decode(bytes)));
      })().timeout(const Duration(seconds:40),onTimeout:(){client.close(force:true);throw const HttpException('检查超时');});
    }finally{client.close(force:true);}
  }
}

class ReleaseUpdatePage extends StatefulWidget{
  const ReleaseUpdatePage({super.key});
  @override State<ReleaseUpdatePage> createState()=>_ReleaseUpdatePageState();
}
class _ReleaseUpdatePageState extends State<ReleaseUpdatePage>{
  static const channel=MethodChannel('poetryatlas/release');
  String name='未知',status='';
  int? code;
  bool busy=false;
  PoetryRelease? available;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    try{
      final info=await channel.invokeMapMethod<String,dynamic>('appInfo');
      if(mounted&&info!=null)setState((){name=info['name'].toString();code=info['code'] as int?;});
    }catch(_){if(mounted)setState(()=>status='无法读取当前安装版本');}
  }
  Future<void> check()async{
    if(busy||code==null)return;
    setState((){busy=true;available=null;status='正在检查GitHub正式版本';});
    try{
      final r=await PoetryRelease.check();
      if(!mounted)return;
      setState((){
        if(r==null){status='暂未发布符合规范的正式APK（仅检查最近100个发布记录）。';}
        else if(r.code<=code!){status='未发现更高构建号的正式版本。';}
        else{available=r;status='发现新版本 '+r.version+'（构建 '+r.code.toString()+'）';}
      });
    }catch(e){if(mounted)setState(()=>status=e is StateError?e.message.toString():'检查失败，请确认GitHub可访问后重试。');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> open()async{
    final r=available;if(r==null)return;
    try{await channel.invokeMethod<bool>('openRelease',{'tag':r.tag});}
    catch(_){if(mounted)setState(()=>status='无法打开浏览器，可手动访问GitHub发布页面。');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('版本信息与检查更新')),body:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('诗境 · PoetryAtlas',style:TextStyle(fontSize:24)),
    Text('当前版本：$name · 构建号：'+(code?.toString()??'未知')),
    const Text('仅主动检查GitHub公开发布信息，不发送收藏、日记、密钥或设备标识。不自动下载、安装或卸载。'),
    FilledButton(onPressed:busy||code==null?null:check,child:const Text('检查正式版本')),
    if(busy)const LinearProgressIndicator(),
    Text(status),
    if(available!=null)OutlinedButton(onPressed:open,child:const Text('打开正式发布页面')),
    const SizedBox(height:12),
    const Text('安装前请备份个人数据。Android仅允许同包名、同签名且构建号符合要求的覆盖安装；旧调试版通常与正式签名不同。'),
  ]));
}

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

class RecitationPanel extends StatefulWidget{
  const RecitationPanel({super.key,required this.text});
  final String text;
  @override State<RecitationPanel> createState()=>_RecitationPanelState();
}
class _RecitationPanelState extends State<RecitationPanel> with WidgetsBindingObserver{
  final tts=FlutterTts();
  double rate=.4;
  bool speaking=false;
  String status='';
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    tts.setCompletionHandler((){if(mounted)setState(()=>speaking=false);});
    tts.setErrorHandler((message){if(mounted)setState((){speaking=false;status='朗读失败，请检查系统中文语音服务';});});
  }
  Future<void> stop()async{
    try{await tts.stop();}catch(_){}
    if(mounted)setState(()=>speaking=false);
  }
  Future<void> start()async{
    if(speaking)return;
    if(widget.text.trim().isEmpty)return;
    if(widget.text.length>3000){setState(()=>status='长篇作品超过3000字符，暂不支持整篇朗读。');return;}
    setState((){speaking=true;status='';});
    try{
      final available=await tts.isLanguageAvailable('zh-CN');
      if(available!=true)throw StateError('中文语音不可用');
      await tts.setLanguage('zh-CN');
      await tts.setSpeechRate(rate);
      await tts.awaitSpeakCompletion(true);
      if(!mounted||!speaking)return;
      if(widget.text.length>3000)throw const FormatException('长篇作品暂不支持整篇朗读');
      await tts.speak(widget.text);
    }catch(_){if(mounted)setState(()=>status='无法朗读，请安装或启用支持普通话的系统语音引擎。');}
    finally{if(mounted)setState(()=>speaking=false);}
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state!=AppLifecycleState.resumed)stop();
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    tts.stop();
    super.dispose();
  }
  @override Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Wrap(spacing:8,children:[
      FilledButton.tonalIcon(onPressed:speaking?null:start,icon:const Icon(Icons.volume_up),label:const Text('普通话朗读')),
      OutlinedButton.icon(onPressed:speaking?stop:null,icon:const Icon(Icons.stop),label:const Text('停止')),
    ]),
    Row(children:[const Text('语速'),Expanded(child:Slider(value:rate,min:.25,max:.65,divisions:8,onChanged:speaking?null:(v)=>setState(()=>rate=v)))]),
    const Text('使用设备系统语音服务；离线能力取决于已安装语音包，不调用诗词AI接口。'),
    if(status.isNotEmpty)Text(status),
  ]);
}

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class VoiceInput extends StatefulWidget{
  const VoiceInput({super.key,required this.onResult,required this.enabled,required this.onListening});
  final ValueChanged<String> onResult;
  final ValueChanged<bool> onListening;
  final bool enabled;
  @override State<VoiceInput> createState()=>_VoiceInputState();
}
class _VoiceInputState extends State<VoiceInput> with WidgetsBindingObserver{
  final speech=stt.SpeechToText();
  bool busy=false,listening=false,accepting=false;
  String status='';
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  void change(bool value){
    if(!mounted)return;
    setState(()=>listening=value);
    widget.onListening(value);
  }
  Future<void> stop()async{
    accepting=false;
    try{await speech.cancel();}catch(_){}
    change(false);
  }
  Future<void> start()async{
    if(busy||listening)return;
    setState(()=>busy=true);
    widget.onListening(true);
    try{
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('使用普通话语音输入？'),
        content:const Text('麦克风仅在主动开启时使用。系统识别服务可能联网处理音频；识别文字可编辑，不会自动提交给寻诗模型。'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('开始'))]));
      if(yes!=true||!mounted)return;
      final ready=await speech.initialize(options:[stt.SpeechToText.androidNoBluetooth],onStatus:(s){if(s=='done'){accepting=false;change(false);}},onError:(e){accepting=false;change(false);if(mounted)setState(()=>status='语音识别失败，请检查权限和系统识别服务');});
      if(!mounted)return;
      if(!ready){setState(()=>status='麦克风或语音识别不可用');return;}
      final locales=await speech.locales();
      final chinese=locales.where((l)=>l.localeId.replaceAll('-','_').toLowerCase().startsWith('zh_cn')).toList();
      if(!mounted)return;
      if(chinese.isEmpty){setState(()=>status='系统未提供普通话识别，请安装中文语音服务或使用键盘输入。');return;}
      accepting=true;
      change(true);
      await speech.listen(localeId:chinese.first.localeId,listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:4),onResult:(r){
        if(mounted&&accepting&&r.recognizedWords.isNotEmpty)widget.onResult(r.recognizedWords);
      });
    }catch(_){accepting=false;change(false);if(mounted)setState(()=>status='无法启动语音识别');}
    finally{if(mounted){setState(()=>busy=false);if(!listening)widget.onListening(false);}}
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.paused||state==AppLifecycleState.detached)stop();}
  @override void dispose(){accepting=false;WidgetsBinding.instance.removeObserver(this);speech.cancel();super.dispose();}
  @override Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    OutlinedButton.icon(onPressed:listening?stop:widget.enabled&&!busy?start:null,icon:Icon(listening?Icons.stop:Icons.mic),label:Text(listening?'停止语音输入':'普通话语音输入')),
    if(status.isNotEmpty)Text(status),
  ]);
}

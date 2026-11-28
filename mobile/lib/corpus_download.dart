import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'store.dart';

class CorpusDownload {
  CorpusDownload(this.store);
  final PoetryStore store;
  bool cancelled=false;
  HttpClient? _client;
  void cancel(){cancelled=true;_client?.close(force:true);}
  static Uri checkedUrl(String text){
    final u=Uri.parse(text.trim());
    if(u.scheme!='https'||u.host.isEmpty||u.userInfo.isNotEmpty||u.hasFragment)throw const FormatException('仅支持HTTPS直接下载地址');
    return u;
  }
  Future<int> run(String url,String checksum,void Function(int,int?) progress,{required void Function() onImport})async{
    final uri=checkedUrl(url);
    if(!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(checksum))throw const FormatException('请输入完整SHA-256校验值');
    cancelled=false;
    final dir=await Directory.systemTemp.createTemp('poetryatlas-corpus-');
    final file=File(p.join(dir.path,'corpus.jsonl'));
    final client=HttpClient()..connectionTimeout=const Duration(seconds:30);
    _client=client;
    IOSink? sink;
    try{
      final req=await client.getUrl(uri);
      req.followRedirects=false;
      final res=await req.close().timeout(const Duration(seconds:60));
      if(res.statusCode!=200)throw HttpException('HTTP '+res.statusCode.toString());
      const cap=512*1024*1024;
      final length=res.contentLength;
      if(length>cap)throw const FormatException('文件超过512 MiB');
      sink=file.openWrite();
      int bytes=0;
      await for(final chunk in res.timeout(const Duration(seconds:60))){
        if(cancelled)throw const FileSystemException('下载取消');
        bytes+=chunk.length;
        if(bytes>cap)throw const FormatException('文件超过512 MiB');
        sink.add(chunk);
        // Bound buffered writes and yield to the UI.
        await sink.flush();
        progress(bytes,length>0?length:null);
      }
      await sink.close();sink=null;
      if(cancelled)throw const FileSystemException('下载取消');
      if(length>=0&&length!=bytes)throw const FormatException('文件长度不匹配');
      final digest=await sha256.bind(file.openRead()).first;
      if(digest.toString()!=checksum.toLowerCase())throw const FormatException('SHA-256校验失败');
      if(cancelled)throw const FileSystemException('下载取消');
      // Existing importer uses one SQLite transaction; no partial corpus on invalid JSONL.
      progress(bytes,bytes);
      onImport();
      return await store.importJsonl(file.path);
    }finally{
      client.close(force:true);_client=null;
      if(sink!=null)await sink.close();
      await dir.delete(recursive:true);
    }
  }
}

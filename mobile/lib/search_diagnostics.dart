import 'dart:io';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

/// User-safe errors: never echo request bodies, API keys, response bodies or paths.
class SearchDiagnostic implements Exception {
  const SearchDiagnostic(this.code,this.message);
  final String code,message;
  String get display=>'[$code] $message';
  static SearchDiagnostic http(int status){
    final message=switch(status){
      400=>'请求参数或模型配置不被接受',
      401=>'API Key无效或已失效',
      402=>'账户余额或额度不足',
      403=>'账户无权使用所选模型，或服务访问受限',
      404=>'接口或所选模型不可用',
      429=>'硅基流动请求限流，请稍后重试',
      503||504=>'模型服务繁忙或暂时不可用',
      _=>'硅基流动返回非成功状态',
    };
    return SearchDiagnostic('E_HTTP_$status',message);
  }
  static SearchDiagnostic from(Object e,String phase){
    if(e is SearchDiagnostic)return e;
    if(e is HandshakeException)return const SearchDiagnostic('E_TLS','云端HTTPS证书或TLS握手失败，请检查系统时间与网络');
    if(e is SocketException)return const SearchDiagnostic('E_NETWORK','无法连接硅基流动，请检查网络、DNS或代理');
    if(e is HttpException)return const SearchDiagnostic('E_HTTP','云端HTTP连接异常，请检查网络');
    if(e is PlatformException){
      if(e.code=='NATIVE_LIBRARY')return const SearchDiagnostic('E_NATIVE_LIB','Android原生向量库不可用，请更新APP');
      return SearchDiagnostic('E_NATIVE',phase+'失败；请记录此错误码及安装版本');
    }
    if(e is MissingPluginException)return const SearchDiagnostic('E_PLUGIN','Android原生检索接口未注册，请更新APP');
    if(e is DatabaseException)return SearchDiagnostic('E_SQLITE',phase+'时SQLite操作失败，请检查本地资源及可用空间');
    if(e is FormatException){
      // Only display fixed internal messages; JSON parser errors may include raw inputs.
      const safe={'Embedding响应结构不匹配','Embedding模型标识不匹配','Embedding向量不是1024维','Embedding向量结构不匹配','应只返回一个查询向量','向量维数或数值无效','零向量或非法范数','向量响应过大','向量候选格式无效','向量候选数量无效','向量作品ID不匹配','向量作品原文哈希不匹配','向量结果无效','请检查独立Embedding密钥和BGE-M3模型'};
      final m=safe.contains(e.message)?e.message:'数据格式无法解析';
      return SearchDiagnostic('E_FORMAT',phase+'：'+m);
    }
    if(e is StateError){
      const safe={'请先安装并核验向量库','请先安装并核验完整诗库及向量库','原始诗库不可用','向量库正在使用','检测期间向量库发生变化','本地向量库不可用'};
      return SearchDiagnostic('E_STATE',phase+'：'+(safe.contains(e.message)?e.message.toString():'当前资源状态异常'));
    }
    if(e is TypeError)return SearchDiagnostic('E_TYPE',phase+'：返回数据类型不符合预期');
    return SearchDiagnostic('E_OTHER',phase+'失败，请记录错误码与APP版本');
  }
}

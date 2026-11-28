import 'dart:convert';
import 'dart:io';
import 'store.dart';

class DailyLimitReached implements Exception {
  const DailyLimitReached();
}

class AiUsage {
  static Future<void> init(PoetryStore store)async{
    await store.db.execute("""CREATE TABLE IF NOT EXISTS ai_requests(
      id INTEGER PRIMARY KEY, day TEXT NOT NULL, kind TEXT NOT NULL, model TEXT NOT NULL,
      state TEXT NOT NULL, prompt_tokens INTEGER, completion_tokens INTEGER, total_tokens INTEGER,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""");
    await store.db.execute('CREATE INDEX IF NOT EXISTS ai_requests_day ON ai_requests(day)');
    await store.db.execute('CREATE TABLE IF NOT EXISTS ai_limits(id INTEGER PRIMARY KEY CHECK(id=1), daily_calls INTEGER NOT NULL)');
  }
  static String today()=>DateTime.now().toIso8601String().substring(0,10);
  static Future<int> limit(PoetryStore store)async{
    await init(store);
    final rows=await store.db.query('ai_limits',where:'id=1');
    return rows.isEmpty?20:rows.first['daily_calls'] as int;
  }
  static Future<void> setLimit(PoetryStore store,int value)async{
    if(value<0||value>1000)throw const FormatException('每日次数须为0至1000');
    await init(store);
    await store.db.rawInsert('INSERT INTO ai_limits(id,daily_calls) VALUES(1,?) ON CONFLICT(id) DO UPDATE SET daily_calls=excluded.daily_calls',[value]);
  }
  static Future<int> reserve(PoetryStore store,String kind,String model)async{
    await init(store);
    return store.db.transaction((txn)async{
      final day=today();
      final limits=await txn.query('ai_limits',where:'id=1');
      final cap=limits.isEmpty?20:limits.first['daily_calls'] as int;
      final count=(await txn.rawQuery('SELECT COUNT(*) AS n FROM ai_requests WHERE day=?',[day])).single['n'] as int;
      if(count>=cap)throw const DailyLimitReached();
      return txn.insert('ai_requests',{'day':day,'kind':kind,'model':model,'state':'reserved'});
    });
  }
  static Map<String,int> tokens(dynamic reported){
    final result=<String,int>{};
    if(reported is Map){
      for(final k in ['prompt_tokens','completion_tokens','total_tokens']){
        final v=reported[k];if(v is int&&v>=0)result[k]=v;
      }
    }
    return result;
  }
  static Future<List<Map<String,Object?>>> summary(PoetryStore store)async{
    await init(store);
    return store.db.rawQuery("""SELECT kind, COUNT(*) AS calls,
      SUM(CASE WHEN state='response' THEN 1 ELSE 0 END) AS responses,
      SUM(CASE WHEN total_tokens IS NULL THEN 1 ELSE 0 END) AS unknown,
      SUM(prompt_tokens) AS prompt_tokens,SUM(completion_tokens) AS completion_tokens,
      SUM(total_tokens) AS total_tokens FROM ai_requests WHERE day=? GROUP BY kind ORDER BY kind""",[today()]);
  }
}

// One request, no automatic retries. Count failed/unknown attempts conservatively.
Future<Map<String,dynamic>> trackedCompletion(PoetryStore store,{required Uri endpoint,required String key,required String model,required String kind,required List<Map<String,Object?>> messages,int maxTokens=2500})async{
  final id=await AiUsage.reserve(store,kind,model);
  final client=HttpClient()..connectionTimeout=const Duration(seconds:20);
  try{
    final response=await (()async{
      final request=await client.postUrl(endpoint);
      request.followRedirects=false;
      request.headers.set(HttpHeaders.authorizationHeader,'Bearer $key');
      request.headers.contentType=ContentType.json;
      request.write(jsonEncode({'model':model,'messages':messages,'max_tokens':maxTokens}));
      final res=await request.close();
      if(res.statusCode!=200)throw HttpException('HTTP ${res.statusCode}');
      final bytes=<int>[];
      await for(final chunk in res){
        if(bytes.length+chunk.length>2*1024*1024)throw const FormatException('响应过大');
        bytes.addAll(chunk);
      }
      return jsonDecode(utf8.decode(bytes)) as Map<String,dynamic>;
    })().timeout(const Duration(seconds:120),onTimeout:(){client.close(force:true);throw const HttpException('请求超时');});
    await store.db.update('ai_requests',{'state':'response',...AiUsage.tokens(response['usage'])},where:'id=?',whereArgs:[id]);
    return response;
  }catch(_){
    await store.db.update('ai_requests',{'state':'unknown'},where:'id=?',whereArgs:[id]);
    rethrow;
  }finally{client.close(force:true);}
}

import 'dart:convert';
import 'dart:io';
import 'store.dart';

class DailyLimitReached implements Exception {
  const DailyLimitReached();
}

class AiUsage {
  static const defaults={'embedding':500,'text':100,'vision':30};
  static String category(String kind)=>kind=='query_embedding'?'embedding':kind=='vision_seek'?'vision':'text';
  static String label(String category)=>const {'embedding':'BGE-M3向量','text':'文本AI','vision':'图片识别'}[category]??category;
  static String clause(String category)=>switch(category){'embedding'=>"kind='query_embedding'",'vision'=>"kind='vision_seek'",'text'=>"kind NOT IN ('query_embedding','vision_seek')",_=>throw const FormatException('未知AI类别')};
  static Future<void> init(PoetryStore store)async{
    await store.db.execute("""CREATE TABLE IF NOT EXISTS ai_requests(
      id INTEGER PRIMARY KEY, day TEXT NOT NULL, kind TEXT NOT NULL, model TEXT NOT NULL,
      state TEXT NOT NULL, prompt_tokens INTEGER, completion_tokens INTEGER, total_tokens INTEGER,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""");
    await store.db.execute('CREATE INDEX IF NOT EXISTS ai_requests_day ON ai_requests(day)');
    await store.db.execute('CREATE TABLE IF NOT EXISTS ai_limits(id INTEGER PRIMARY KEY CHECK(id=1), daily_calls INTEGER NOT NULL)');
    await store.db.execute('CREATE TABLE IF NOT EXISTS ai_category_limits(category TEXT PRIMARY KEY,daily_calls INTEGER NOT NULL)');
  }
  static String today()=>DateTime.now().toIso8601String().substring(0,10);
  static Future<Map<String,int>> limits(PoetryStore store)async{
    await init(store);
    final legacy=await store.db.query('ai_limits',where:'id=1');
    final inherited=legacy.isEmpty?null:legacy.first['daily_calls'] as int;
    final rows=await store.db.query('ai_category_limits');
    return {for(final c in defaults.keys)c:inherited??defaults[c]!,for(final r in rows)if(defaults.containsKey(r['category']))r['category'] as String:r['daily_calls'] as int};
  }
  static Future<int> limit(PoetryStore store)async=>(await limits(store))['text']!;
  static Future<void> setLimit(PoetryStore store,int value)=>setLimits(store,{for(final c in defaults.keys)c:value});
  static Future<void> setLimits(PoetryStore store,Map<String,int> values)async{
    if(values.keys.toSet().length!=defaults.length||!defaults.keys.every(values.containsKey)||values.values.any((v)=>v<0||v>1000))throw const FormatException('每类每日次数须为0至1000');
    await init(store);
    await store.db.transaction((txn)async{
      for(final e in values.entries){
        await txn.rawInsert('INSERT INTO ai_category_limits(category,daily_calls) VALUES(?,?) ON CONFLICT(category) DO UPDATE SET daily_calls=excluded.daily_calls',[e.key,e.value]);
      }
    });
  }
  static Future<int> remaining(PoetryStore store,String c)async{
    final cap=(await limits(store))[c]!;
    final used=(await store.db.rawQuery('SELECT COUNT(*) AS n FROM ai_requests WHERE day=? AND '+clause(c),[today()])).single['n'] as int;
    return used>=cap?0:cap-used;
  }
  static Future<int> reserve(PoetryStore store,String kind,String model)async{
    await init(store);
    return store.db.transaction((txn)async{
      final day=today(),c=category(kind);
      final rows=await txn.query('ai_category_limits',where:'category=?',whereArgs:[c]);
      final legacy=await txn.query('ai_limits',where:'id=1');
      final cap=rows.isNotEmpty?rows.single['daily_calls'] as int:legacy.isNotEmpty?legacy.single['daily_calls'] as int:defaults[c]!;
      final count=(await txn.rawQuery('SELECT COUNT(*) AS n FROM ai_requests WHERE day=? AND '+clause(c),[day])).single['n'] as int;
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
      request.headers.contentType=ContentType('application','json',charset:'utf-8');
      request.add(utf8.encode(jsonEncode({'model':model,'messages':messages,'max_tokens':maxTokens})));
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

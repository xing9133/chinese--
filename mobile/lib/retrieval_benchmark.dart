import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'cloud_embedding.dart';
import 'hybrid_search.dart';
import 'store.dart';
import 'upstream_corpus.dart';

class BenchmarkCase {
  const BenchmarkCase(this.category,this.query,this.author,this.title);
  final String category,query,author,title;
}
class BenchmarkRow {
  const BenchmarkRow(this.item,this.vectorRank,this.keywordRank,this.hybridRank,this.embeddingMs,this.searchMs);
  final BenchmarkCase item;
  final int vectorRank,keywordRank,hybridRank,embeddingMs,searchMs;
}
class RetrievalBenchmark {
  // Reference titles are illustrative relevance anchors, not exhaustive labels.
  static const cases=<BenchmarkCase>[
    BenchmarkCase('思乡','客居异地夜晚望着天空想起家乡','李白','静夜思'),
    BenchmarkCase('思乡','节日独自在外，想念登高的兄弟','王维','九月九日忆山东兄弟'),
    BenchmarkCase('思乡','年少离乡多年后归来，孩子已经不认识自己','贺知章','回乡偶书'),
    BenchmarkCase('思乡','春风吹来，想要早日回到江南故居','王安石','泊船瓜洲'),
    BenchmarkCase('思乡','夜里听到笛声触发故园之情','李白','春夜洛城闻笛'),
    BenchmarkCase('离别','友人即将远赴他乡，不必因为距离而悲伤','王勃','送杜少府之任蜀州'),
    BenchmarkCase('离别','送别朋友时在江边以深水比喻友情','李白','赠汪伦'),
    BenchmarkCase('离别','清晨在渭城送朋友出关，再劝喝一杯酒','王维','送元二使安西'),
    BenchmarkCase('离别','远望友人的帆船消失在天际','李白','黄鹤楼送孟浩然之广陵'),
    BenchmarkCase('离别','劝即将远行的朋友不要担心无人赏识','高适','别董大'),
    BenchmarkCase('亲情','母亲临行前为儿子缝衣，恩情难以报答','孟郊','游子吟'),
    BenchmarkCase('亲情','盼望亲人平安，即使远隔千里也共享月色','苏轼','水调歌头'),
    BenchmarkCase('亲情','战乱中家人的书信格外珍贵','杜甫','春望'),
    BenchmarkCase('亲情','临终仍盼望国家统一，嘱托儿孙告知','陆游','示儿'),
    BenchmarkCase('亲情','秋夜听到雁声，思念分散各地的弟兄','杜甫','月夜忆舍弟'),
    BenchmarkCase('励志','遭遇人生阻碍仍相信有一天能施展抱负','李白','行路难'),
    BenchmarkCase('励志','岩石缝中生长的植物经受风雨仍不屈服','郑燮','竹石'),
    BenchmarkCase('励志','历经艰辛最终发现前方另有出路','陆游','游山西村'),
    BenchmarkCase('励志','身处高处才能不被眼前的遮蔽所困','王安石','登飞来峰'),
    BenchmarkCase('励志','立志攀登最高处俯瞰群山','杜甫','望岳'),
    BenchmarkCase('旷达','旅途中遭遇风雨，却从容面对不以为意','苏轼','定风波'),
    BenchmarkCase('旷达','远离喧嚣，悠闲在篱边采花','陶渊明','饮酒'),
    BenchmarkCase('旷达','走到溪流尽头便坐下欣赏云起','王维','终南别业'),
    BenchmarkCase('旷达','遭遇贬谪却看到新生力量不断涌现','刘禹锡','酬乐天扬州初逢席上见赠'),
    BenchmarkCase('旷达','感慨年华易逝却仍想珍惜眼前的酒','李白','将进酒'),
    BenchmarkCase('春景','一夜春雨之后清晨醒来听到鸟声','孟浩然','春晓'),
    BenchmarkCase('春景','春日江边鸭子最先感知水温变暖','苏轼','惠崇春江晚景'),
    BenchmarkCase('春景','初春湖边早莺争树，新燕衔泥','白居易','钱塘湖春行'),
    BenchmarkCase('春景','细雨使草色若有若无，早春尤为美好','韩愈','早春呈水部张十八员外'),
    BenchmarkCase('春景','春风像剪刀裁出细长的柳叶','贺知章','咏柳'),
    BenchmarkCase('山水','秋日雨后山中清泉流淌，月光照着松树','王维','山居秋暝'),
    BenchmarkCase('山水','远看瀑布从高处飞落如银河','李白','望庐山瀑布'),
    BenchmarkCase('山水','山林空寂只听到人声与光照入深林','王维','鹿柴'),
    BenchmarkCase('山水','舟行江面，两岸猿鸣，行船极快','李白','早发白帝城'),
    BenchmarkCase('山水','登楼望见太阳落山，希望再上一层看得更远','王之涣','登鹳雀楼'),
    BenchmarkCase('孤独','雪中江面只有一个披蓑衣的渔翁','柳宗元','江雪'),
    BenchmarkCase('孤独','独自在竹林弹琴长啸，与月光为伴','王维','竹里馆'),
    BenchmarkCase('孤独','举杯与月亮影子作伴，没有亲友相陪','李白','月下独酌'),
    BenchmarkCase('孤独','夜里船停在苏州城外，听到寺庙钟声','张继','枫桥夜泊'),
    BenchmarkCase('孤独','独自登上高楼，面对秋风与落叶','杜甫','登高'),
    BenchmarkCase('爱情','红豆寄托远方的思念','王维','相思'),
    BenchmarkCase('爱情','离别后望着昔日经历，感慨一切难以替代','元稹','离思'),
    BenchmarkCase('爱情','七夕相会，认为长久的感情不必朝夕相伴','秦观','鹊桥仙'),
    BenchmarkCase('爱情','分别后难以相见，蜡烛燃尽象征绵长思念','李商隐','无题'),
    BenchmarkCase('爱情','寻觅许久的人在灯火稀疏处出现','辛弃疾','青玉案'),
    BenchmarkCase('人生','昔日繁华的王谢旧宅如今已成为普通人家','刘禹锡','乌衣巷'),
    BenchmarkCase('人生','感叹时间流逝，花落燕归引起惆怅','晏殊','浣溪沙'),
    BenchmarkCase('人生','多年后回忆往事，感情已难以追寻','李商隐','锦瑟'),
    BenchmarkCase('人生','夕阳虽然美丽却已接近黄昏','李商隐','乐游原'),
    BenchmarkCase('人生','年轻时不努力，到老年只能悲伤后悔','佚名','长歌行'),
  ];
  static String norm(String s)=>s.replaceAll(RegExp(r'[\s\p{P}]',unicode:true),'');
  static bool matches(BenchmarkCase item,Map<String,Object?> row){
    final a=row['author'],t=row['title'];
    return a is String&&t is String&&norm(a)==norm(item.author)&&norm(t).startsWith(norm(item.title));
  }
  static int rank(BenchmarkCase item,List<Map<String,Object?>> rows){
    final i=rows.indexWhere((r)=>matches(item,r));
    return i<0?0:i+1;
  }
  static double hitRate(List<int> ranks,{int k=10})=>ranks.isEmpty?0:ranks.where((r)=>r>0&&r<=k).length/ranks.length;
  static double mrr(List<int> ranks,{int k=30})=>ranks.isEmpty?0:ranks.fold<double>(0,(s,r)=>s+(r>0&&r<=k?1/r:0))/ranks.length;
  static Future<bool> referenceExists(Database db,BenchmarkCase item)async{
    final rows=await db.rawQuery("SELECT p.title,a.name AS author FROM poems_zh_hans p JOIN authors_zh_hans a ON p.author_id=a.id WHERE a.name=? AND instr(p.title,?)=1 LIMIT 100",[item.author,item.title]);
    return rows.any((r)=>matches(item,r));
  }
  static Future<BenchmarkRow> run(PoetryStore store,CloudEmbedding config,BenchmarkCase item)async{
    final watch=Stopwatch()..start();
    final vector=await config.embed(store,item.query,forceNetwork:true);
    final ms=watch.elapsedMilliseconds;
    watch.reset();
    final result=await HybridSearch.search(vector,item.query);
    return BenchmarkRow(item,rank(item,result.vectorRows),rank(item,result.keywordRows),rank(item,result.rows),ms,watch.elapsedMilliseconds);
  }
  static String report(List<BenchmarkRow> rows,List<BenchmarkCase> missing,String model,String fingerprint){
    return jsonEncode({'mode':'reference_anchor_not_exhaustive','model':model,'fingerprint':fingerprint,'created':DateTime.now().toUtc().toIso8601String(),
      'rows':[for(final r in rows){'category':r.item.category,'query':r.item.query,'author':r.item.author,'title':r.item.title,'vector_rank':r.vectorRank,'keyword_rank':r.keywordRank,'hybrid_rank':r.hybridRank,'embedding_ms':r.embeddingMs,'search_ms':r.searchMs}],
      'missing':[for(final r in missing){'author':r.author,'title':r.title}]});
  }
}

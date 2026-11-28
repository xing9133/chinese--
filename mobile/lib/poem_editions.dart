import 'dart:convert';
import 'seed_poems.dart';

/// Explicit, small editorial registry. Never rewrite the upstream source text.
class PoemEdition {
  const PoemEdition(this.author,this.title,this.modern,this.ancient,this.note,{this.dynasty='唐'});
  final String author,title,modern,ancient,note,dynasty;
  static const entries=[
    PoemEdition('李白','静夜思','床前明月光，疑是地上霜。\n举头望明月，低头思故乡。','床前看月光，疑是地上霜。\n举头望山月，低头思故乡。','现代通行本；古籍异文为上游语料及项目评测文档所载。'),
  ];
  static List<PoemEdition> matchingQuery(String query){
    final q=norm(query);
    if(q.runes.length<4)return [];
    return entries.where((e)=>norm(e.modern).contains(q)||norm(e.ancient).contains(q)).toList();
  }
  static String norm(String s)=>s.replaceAll(RegExp(r'[\s\p{P}]',unicode:true),'');
  static PoemEdition? match(String author,String title,String body){
    final n=norm(body);
    for(final e in entries){
      if(e.author==author&&e.title==title&&(n==norm(e.modern)||n==norm(e.ancient)))return e;
    }
    return null;
  }
  static String workKey(String author,String title,String body){
    final e=match(author,title,body);
    return jsonEncode([author,title,norm(e?.modern??body)]);
  }
  static List<String> searchTerms(String query){
    final q=norm(query);
    if(q.runes.length<4)return [query];
    final terms=<String>{query};
    for(final e in entries){
      if(norm(e.modern).contains(q)||norm(e.ancient).contains(q))terms.add(e.title);
    }
    return terms.toList();
  }
  static Map<String,Object?>? verifiedModern(String author,String title,String quote){
    final q=norm(quote);
    if(q.runes.length<4)return null;
    for(final e in entries){
      if(e.author==author&&e.title==title&&norm(e.modern).contains(q))return SeedPoem(e.dynasty,author,title,e.modern).row;
    }
    return null;
  }
}

import 'essay_library.dart';
import 'material_library.dart';
import 'poetry_transfer.dart';

class WritingAngle {
  const WritingAngle(this.topic,this.claim,this.boundary,this.title,this.opening,this.points,this.ending);
  final String topic,claim,boundary,title,opening,ending;
  final List<String> points;
}
class AngleHit {
  const AngleHit(this.topic,this.evidence,this.score);
  final String topic;
  final List<String> evidence;
  final int score;
}
class MaterialMatch {
  const MaterialMatch(this.card,this.use);
  final WritingMaterial card;
  final MaterialUse use;
}
class WritingPlanLibrary {
  WritingPlanLibrary(this.essays,this.poems,this.materials);
  final EssayLibrary essays;
  final TransferLibrary poems;
  final MaterialLibrary? materials;
  List<String> get topics=>{...poems.topics,...?materials?.topics}.toList()..sort();
  List<AngleHit> analyze(String prompt){
    final q=TransferLibrary.normalize(prompt);
    if(q.isEmpty)return [];
    final terms=<String,Set<String>>{for(final t in topics)t:{t}};
    for(final c in poems.cards){
      for(final u in c.guide.uses){
        terms[u.topic]!.addAll(u.aliases);
      }
    }
    for(final entry in angleAliases.entries){
      if(terms.containsKey(entry.key))terms[entry.key]!.addAll(entry.value);
    }
    final hits=<AngleHit>[];
    for(final e in terms.entries){
      final matched=e.value.where((w)=>TransferLibrary.normalize(w).length>=2&&q.contains(TransferLibrary.normalize(w))).toList();
      // Repeated words and nested synonyms do not multiply the same evidence.
      matched.sort((a,b)=>b.length.compareTo(a.length));
      final unique=<String>[];
      for(final w in matched){if(!unique.any((v)=>v.contains(w)))unique.add(w);}
      if(unique.isEmpty)continue;
      final score=unique.fold<int>(0,(sum,w)=>sum+(w==e.key?12:4));
      hits.add(AngleHit(e.key,List.unmodifiable(unique),score));
    }
    hits.sort((a,b){final s=b.score.compareTo(a.score);return s!=0?s:a.topic.compareTo(b.topic);});
    return hits.take(6).toList();
  }
  List<TransferMatch> poemMatches(String topic)=>topic.isEmpty?[]:poems.search('',topic:topic);
  List<MaterialMatch> materialMatches(String topic)=>topic.isEmpty?[]:[
    for(final c in materials?.cards??<WritingMaterial>[])
      for(final u in c.guide.uses)if(u.topic==topic)MaterialMatch(c,u),
  ];
  List<StudyEssay> essayMatches(String topic)=>topic.isEmpty?[]:essays.forTopic(topic);
}

const angleAliases=<String,List<String>>{
  '坚持与变通':['改变路径','换一种方法','原来的方法','方法失效','守住目标'],
  '知行合一':['书本知识','实际能力','学用结合','实践检验'],
  '换位思考':['不同角度','不同立场','多种看法','看问题'],
  '传承与创新':['传统文化','推陈出新','守正创新','文化创新'],
  '责任担当':['社会责任','公共责任','青年担当','岗位职责'],
  '珍惜当下':['把握今天','时间流逝','珍惜时间'],
  '理性判断':['信息辨别','事实依据','独立判断','盲从'],
  '接纳不完美':['接受遗憾','事与愿违','允许失败'],
};

const writingAngles=<String,WritingAngle>{
  '坚持与变通':WritingAngle('坚持与变通','值得坚守的是目标，方法需要接受现实检验。','不要把变通写成轻易放弃，也不要许诺坚持必有成功。','路可以转弯，方向不必改变','同一个难题反复做错时，继续埋头还是停下来找出错误？从这一具体困境入题。',['先辨明坚持的对象：目标、原则还是习惯。','用具体例子说明旧方法失效后如何重新判断。','讨论改变方法的边界：仍需尊重目标和事实。'],'回到开头的难题，用一次具体调整收束，而非喊口号。'),
  '遭遇挫折':WritingAngle('遭遇挫折','失败值得分析，但不必成为对整个人生的判决。','不美化苦难，不保证逆境必然带来成功。','失意之后，仍有生活','从落榜、练习失败等具体情景写起，让读者先看见受挫者的处境。',['承认失败带来的真实损失。','分辨可改变的因素，提出下一步行动。','接受不能挽回的结果，重新寻找值得投入的事情。'],'以一个可实行的小行动代替宏大的成功宣言。'),
  '知行合一':WritingAngle('知行合一','知识要经过实践检验，实践也需要理论指引。','不能把实践与读书对立。','从书页走向生活','写一次以为已经学会、实际操作却遇到困难的经历。',['解释书本知识为什么有价值。','展示实践如何暴露理解中的不足。','说明修正认识后再实践，形成往复过程。'],'回到最初的操作，让具体变化说明理解的加深。'),
  '换位思考':WritingAngle('换位思考','理解不同位置的观察，才能减少仓促判断。','理解不等于赞同一切观点；事实仍需核对。','山的另一面','从两人看同一件事却得出不同判断的场景入题。',['先写自身经验的局限。','理解对方处境与判断依据。','比较证据，形成兼顾事实与理解的结论。'],'写出经过对话而改变的一项具体判断。'),
  '传承与创新':WritingAngle('传承与创新','传承需要理解内在价值，创新需要检验新的表达和方法。','既不把传统神圣化，也不把新奇等同于进步。','让旧书翻出新页','从一种仍在使用、但形式有所变化的传统技艺或文化实践写起。',['辨析哪些价值值得保留。','讨论为什么需要改变表达或方法。','用可靠实例说明创新如何服务于传承。'],'让开头的文化实践在今日生活中获得具体回应。'),
  '责任担当':WritingAngle('责任担当','担当落实在履行职责、接受约束与承担后果。','不把牺牲或宏大口号当作责任的唯一标准。','把该做的事做好','从一件无人监督却仍需认真完成的普通任务写起。',['解释责任与个人意愿的区别。','讨论在困难中如何履行承诺。','指出担当还需要能力、规则和对结果负责。'],'回到具体任务，以完成它的过程表现担当。'),
  '理性判断':WritingAngle('理性判断','判断应建立在可核实的证据和对自身局限的认识上。','独立思考不等于凡事反对别人。','先问一句凭什么','从两条相互矛盾的信息或一次误解写起。',['识别信息来源和自身偏见。','用事实与不同证据检验初步判断。','在新证据出现时允许修正结论。'],'用一次改变判断的经历照应开头。'),
  '珍惜当下':WritingAngle('珍惜当下','珍惜时间是把注意力放在真正值得做的事情上。','不等于每一分钟都必须有效率。','今日有今日的光','写一个被拖延或忽略的日常时刻。',['认识时光不可逆。','区别忙碌和有价值的投入。','在责任、休息与关怀之间找到实际安排。'],'以今天能够完成的一件小事收束。'),
  '接纳不完美':WritingAngle('接纳不完美','接纳无法改变的部分，同时认真改善可以改变的部分。','接纳不是逃避责任，也不要求立即释怀。','给缺憾留一处位置','从一次无法重来的失误或未能实现的愿望写起。',['承认遗憾而不急于赋予其意义。','分辨哪些事情仍能改变。','把注意力重新放回当下的生活。'],'不强行安排圆满结局，写出真实的下一步。'),
};

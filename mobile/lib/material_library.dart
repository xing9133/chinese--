import 'essay_library.dart';
import 'scenes.dart';
import 'seed_poems.dart';

part 'material_expansion_18_2.dart';
part 'material_expansion_18_2b.dart';
part 'material_expansion_18_2c.dart';
part 'material_expansion_18_2d.dart';
part 'material_expansion_18_2e.dart';
part 'material_synthesis_18_2e.dart';
part 'material_synthesis.dart';

class MaterialUse {
  const MaterialUse(this.topic,this.paragraph);
  final String topic,paragraph;
}
class MaterialGuide {
  const MaterialGuide(this.id,this.summary,this.uses,{this.poemIds=const []});
  final String id,summary;
  final List<MaterialUse> uses;
  final List<String> poemIds;
}
class WritingMaterial {
  const WritingMaterial(this.source,this.guide,this.essays);
  final EssayMaterial source;
  final MaterialGuide guide;
  final List<StudyEssay> essays;
  String get id=>guide.id;
  List<ClassicExcerpt> get poems=>[for(final id in guide.poemIds)baseClassics[id]!];
  List<String> get topics=>{...essays.map((e)=>e.topic),...guide.uses.map((u)=>u.topic)}.toList();
  bool matches(String query){
    final haystack=[source.name,source.kind,source.source,source.note,guide.summary,...poems.map((p)=>p.author+' '+p.title+' '+p.quote),
      ...topics,...guide.uses.map((u)=>u.paragraph),...essays.map((e)=>e.title)].join(' ').toLowerCase();
    final words=query.trim().toLowerCase().split(RegExp(r'[\s，、,]+')).where((w)=>w.isNotEmpty);
    return words.every(haystack.contains);
  }
}

class MaterialLibrary {
  const MaterialLibrary._(this.cards);
  final List<WritingMaterial> cards;
  static const kinds=['古史传说','寓言典故','古代文献','历史事例','近现代事例','当代事例'];
  List<MaterialSynthesis> get syntheses=>materialSyntheses;
  List<String> get synthesisTopics=>syntheses.map((s)=>s.topic).toSet().toList()..sort();
  List<MaterialSynthesis> searchSyntheses({String query='',String topic=''}) {
    final words=query.trim().toLowerCase().split(RegExp(r'[\s，、,]+')).where((w)=>w.isNotEmpty);
    final names={for(final c in cards)c.id:c.source.name};
    return syntheses.where((s){
      if(topic.isNotEmpty&&s.topic!=topic)return false;
      final haystack=[s.title,s.topic,s.paragraph,s.technique,...s.materialIds.map((id)=>names[id]??'')].join(' ').toLowerCase();
      return words.every(haystack.contains);
    }).toList();
  }
  List<String> get topics=>cards.expand((c)=>c.topics).toSet().toList()..sort();
  List<WritingMaterial> search({String query='',String kind='',String topic=''})=>cards.where((c)=>
    (kind.isEmpty||c.source.kind==kind)&&(topic.isEmpty||c.topics.contains(topic))&&c.matches(query)).toList();

  // Preserve essay-derived provenance; append independent, separately sourced cards.
  static MaterialLibrary fromEssays(EssayLibrary library){
    final grouped=<String,List<StudyEssay>>{}, sources=<String,EssayMaterial>{};
    for(final essay in library.essays){
      for(final source in essay.materials){
        final previous=sources[source.name];
        if(previous!=null&&(previous.kind!=source.kind||previous.source!=source.source||
          previous.url!=source.url||previous.note!=source.note)){
          throw FormatException('同名素材出处不一致：'+source.name);
        }
        sources[source.name]=source;
        final list=grouped.putIfAbsent(source.name,()=>[]);
        if(!list.any((e)=>e.id==essay.id))list.add(essay);
      }
    }
    final cards=<WritingMaterial>[],ids=<String>{};
    for(final entry in sources.entries){
      final guide=materialGuides[entry.key];
      if(guide==null||!ids.add(guide.id)||guide.summary.trim().isEmpty||
        guide.uses.length<2||guide.uses.map((u)=>u.topic).toSet().length!=guide.uses.length||
        guide.uses.any((u)=>u.topic.trim().isEmpty||u.paragraph.trim().isEmpty)){
        throw FormatException('素材缺少有效写作指导：'+entry.key);
      }
      cards.add(WritingMaterial(entry.value,guide,List.unmodifiable(grouped[entry.key]!)));
    }
    if(materialGuides.keys.any((name)=>!sources.containsKey(name)))throw const FormatException('存在未关联范文的素材指导');
    final names=sources.keys.toSet();
    for(final card in [...standaloneMaterials,...contemporaryMaterials,...thirdBatchMaterials,...fourthBatchMaterials,...fifthBatchMaterials]){
      final g=card.guide,s=card.source,uri=Uri.tryParse(card.source.url);
      if(!RegExp(r'^[a-z0-9-]+$').hasMatch(g.id)||!ids.add(g.id)||!names.add(s.name)||
        !kinds.contains(s.kind)||uri==null||uri.scheme!='https'||uri.host.isEmpty||uri.userInfo.isNotEmpty||
        [s.name,s.source,s.note,g.summary].any((v)=>v.trim().isEmpty)||
        g.uses.length<2||g.uses.map((u)=>u.topic).toSet().length!=g.uses.length||
        g.uses.any((u)=>u.topic.trim().isEmpty||u.paragraph.trim().isEmpty)||
        g.poemIds.isEmpty||g.poemIds.toSet().length!=g.poemIds.length||card.essays.isNotEmpty){
        throw FormatException('独立素材字段无效：${g.id}');
      }
      for(final id in g.poemIds){
        final p=baseClassics[id];
        if(p==null||!seedPoems.any((x)=>x.author==p.author&&x.title==p.title&&x.content.contains(p.quote)))throw FormatException('素材关联诗词未匹配：${g.id}/$id');
      }
      cards.add(card);
    }
    final synthesisIds=<String>{};
    for(final s in materialSyntheses){
      if(!synthesisIds.add(s.id)||(s.materialIds.length<2||s.materialIds.length>3)||
        s.materialIds.toSet().length!=s.materialIds.length||
        s.materialIds.any((id)=>!ids.contains(id))||
        [s.title,s.topic,s.paragraph,s.technique].any((v)=>v.trim().isEmpty)){
        throw FormatException('组合论证无效：'+s.id);
      }
    }
    return MaterialLibrary._(List.unmodifiable(cards));
  }
}

// Original learning examples, not historical quotations or actual exam scripts.
const materialGuides=<String,MaterialGuide>{
  '鲧禹治水':MaterialGuide('gun-yu','古代治水叙事以鲧治水未成、禹承继治水为线索，后世常以堵疏之别说明顺应水势。故事属于古史传说，不是可以复原的现代工程记录。',[
    MaterialUse('遭遇挫折','治水传说中，鲧的失败与禹的继承，恰好让人看见挫折的另一重意义：它让旧有的办法暴露出不足，也给新的尝试留下了余地。遇到困境，不妨少一点固执，多一点审视；少一点盲目的消耗，多一点有方向的努力。'),
    MaterialUse('坚持与变通','禹承其志，却不必循其旧法。治水如此，求学亦然。方向可以坚定，脚步可以调整；目标值得守护，方法仍需推敲。真正的坚持，不是在一条路上走到力竭，而是在不断辨明方向之后，依然愿意出发。'),
    MaterialUse('尊重规律','水有流势，山有形貌，万物自有其规律。古代治水传说所蕴含的智慧，正在于认识条件、因势利导。面对自然，我们既要有改造环境的勇气，也要有认识自然的耐心，更要有敬畏规律的清醒。'),
  ]),
  '司马迁著《史记》':MaterialGuide('sima-qian','司马迁在遭受刑罚后仍继续史书写作。《报任安书》说明了他对著述使命的理解；《史记》的形成也依赖长期积累。',[
    MaterialUse('坚持初心','个人命运骤然转折，司马迁却没有让史书停在未竟之处。从搜集旧闻到整理史料，从追索往事到写成篇章，他以漫长的著述回应了自己的志向。所谓初心，不是顺境时许下的豪言，而是境遇改变之后，依然肯为值得的事落笔。'),
    MaterialUse('遭遇挫折','司马迁遭遇刑罚，仍继续撰写《史记》。值得敬重的并非苦难，而是他身处苦难之中，仍然有所牵挂、有所追求、有所作为。命运未必肯为人让路，但只要条件允许，人便可以为自己寻找一条新的路。'),
    MaterialUse('文化传承','帝王将相的兴衰、市井百姓的悲欢，都在《史记》的篇章中留下痕迹。司马迁保存的不只是往事，也是后人理解历史的一扇窗。记录有时比功名更长久，文字有时比声名更深远；文化传承，正需要这样的耐心与担当。'),
  ]),
  '廉颇晚年求用与赵王遣使':MaterialGuide('lian-po','《史记》载赵王遣使察看廉颇是否仍可任用；廉颇展示自己的状态，使者受郭开贿赂后作出不实回报，赵王没有召回廉颇。',[
    MaterialUse('怀才不遇','廉颇尚有求用之心，赵王却因使者的不实回报而未能识其才。才华未被看见，未必是才华不够；努力未获回响，也未必是努力无益。我们既要勉励身处困境的人继续成长，也要为人才创造更公正的评价机会。'),
    MaterialUse('公平评价','赵王欲知廉颇尚能任事，却未能听到真实的回报。评价若失其公，良才便可能失其所。识人须看事实，荐人须守公心，用人须察其能；只有减少私利对判断的干扰，公平才不至于停留在纸面。'),
    MaterialUse('辨别信息','一则不实的回报，足以改变廉颇的仕途。可见，传来的消息不等于事实，响亮的说法不等于真相，熟悉的面孔也不等于可靠的证人。面对关乎他人前途的信息，多一分核实，便可能少一分误判。'),
  ]),
  '宋濂求学经历':MaterialGuide('song-lian','宋濂在《送东阳马生序》中回忆少年时借书抄录、按期归还及远行求教的经历，表达了对知识的渴望。',[
    MaterialUse('勤奋学习','借书手录，负箧求师，宋濂求学之诚，见于一页页文字、一程程山路。勤奋之可贵，不在把日子熬得多苦，而在每一分光阴都有所求、每一番辛劳都有所获、每一次疑惑都有所问。'),
    MaterialUse('诚信','宋濂借书抄录，按期归还。纸页虽薄，承诺却重；一册书可以借出再还，一份信任却不能任意透支。守信使求学之路多一扇门，也让知识能够在人与人之间长久流转。'),
    MaterialUse('珍惜机会','宋濂曾为一册书奔走，为一位老师远行。今天的我们，翻开书便能与古人相遇，走进课堂便能向老师求教。珍惜机会，不必重走古人的苦路，却应继承他们求知的热忱，把便利化为学识，把光阴化为本领。'),
  ]),
  '屠呦呦与青蒿素研究':MaterialGuide('tu-youyou','屠呦呦及团队从传统医药文献获得启发，调整青蒿提取方法，推进实验与临床研究。此事涉及多方科研人员贡献。',[
    MaterialUse('责任担当','一味青蒿，从古籍中的线索走向现代药物，背后是屠呦呦和众多科研人员的探索。对患者的关切，要落实为严谨的实验；对生命的敬重，要落实为可靠的证据；对社会的承诺，要落实为经得起检验的成果。'),
    MaterialUse('传承与创新','青蒿素的发现告诉我们，古老的智慧并非只能供人凭吊。古籍提供线索，实验辨明真伪，创新赋予线索新的价值。传承让我们不忘来处，求证让我们不困于旧说，而创新让传统走向更广阔的天地。'),
    MaterialUse('科学精神','屠呦呦团队从传统医药文献中寻找线索，又在实验中调整提取方法。科学探索贵在肯追问、肯求证、肯修正。面对不尽如意的结果，少一点对旧答案的依恋，多一点对新证据的尊重，才可能真正接近问题的答案。'),
  ]),
  '诸葛亮《前出师表》':MaterialGuide('zhuge-liang','《前出师表》讨论听取劝谏、公正赏罚、任用贤才与出师责任，并提出若使命不成应追究自己的责任。',[
    MaterialUse('责任担当','一篇《出师表》，既陈治国之策，又论赏罚之公，还把未竟之责归于自身。担当不只是站出来说一句愿意，更是接过任务时尽其力，遇到困难时谋其解，面对结果时担其责。'),
    MaterialUse('虚心纳谏','《出师表》劝君主广开言路、亲贤纳谏。个人见识终有边界，再周密的筹划也可能有所疏漏。听得进不同的声音，看得见自己的不足，改得了已经发现的错误，才是对共同事业真正负责。'),
    MaterialUse('公平与公正','诸葛亮在《出师表》中强调赏罚不宜因内外有别。置于今日，规则之所以令人信服，在于它不因亲疏而轻重有异，不因身份而随意改变。公平不是对所有差异视而不见，而是让有理可循、有据可依成为共同准则。'),
  ]),
  '林觉民《与妻书》':MaterialGuide('lin-jue-min','林觉民在1911年广州起义前夕给妻子写信，回忆夫妻情感，并将私人牵挂与时代处境相联系。',[
    MaterialUse('家国情怀','林觉民的《与妻书》，一面是对妻子的眷恋，一面是对时代的忧思。家国从来不是远离人间烟火的词语：它是窗前等候亲人的灯，是一家人安稳度日的愿望，也是无数普通人免于离散的期盼。珍重家国，首先要珍重生活在其中的人。'),
    MaterialUse('亲情','读《与妻书》，令人动容的不仅是历史中的抉择，还有字里行间难以割舍的牵挂。伟大与平凡并非彼此隔绝：一个关切时代的人，也有深爱的家人，也有不舍的往事，也有对安稳生活的向往。'),
    MaterialUse('和平','一封《与妻书》，把历史的沉重留在了寻常人家的悲欢里。今天重读这些文字，不是为了赞美离别本身，而是为了珍惜相聚的平常、守护生活的安宁、理解和平的分量。'),
  ]),
  '管仲与鲍叔牙的交往':MaterialGuide('guan-bao','《史记·管晏列传》记载鲍叔了解管仲的贫困和才能，没有仅凭一时得失判断他，并向齐桓公举荐管仲。',[
    MaterialUse('友情','鲍叔牙知管仲，不以一时困窘轻其才，不以个人得失损其交，反而愿意向齐桓公荐贤。知己之难得，正在于见其困而不轻，察其长而不妒，明其志而愿相助。'),
    MaterialUse('人才评价','真正识才的人，眼里不只有一时的名声，心中不只有一己的得失。鲍叔牙举荐管仲，让我们看见识人的另一种境界：能辨其所长，能容其处境，能为合适的人创造施展才华的机会。'),
    MaterialUse('宽容待人','鲍叔牙能够理解管仲的贫困与处境，而不只计较眼前的得失。待人宽厚，是看见别人未曾说出口的难处；待人清醒，是不因亲近便舍弃是非。理解与原则同行，宽容才有真正的分量。'),
  ]),
  '漂母饭韩信':MaterialGuide('piao-mu','《史记》记载漂母见韩信饥饿而供饭，不以报偿为目的；韩信后来显贵，以千金相赠。',[
    MaterialUse('感恩','韩信显贵后以千金相赠，漂母当初给出的却只是困顿时的一碗饭。金银可以计数，善意却难以称量。铭记恩情，不妨从记住那一次伸手、回应那一份温暖、照亮另一个需要帮助的人开始。'),
    MaterialUse('善意传递','漂母所见，是眼前饥饿的韩信，而不是后来显贵的将军。真正的善意，不问来者有何地位，不计援手能换几分回报，只在他人确有难处时，愿意伸出力所能及的手。'),
    MaterialUse('尊重他人','一碗饭的温热，不因受助者后来是否显贵而改变。帮助困顿的人，应当尊重他的当下、体谅他的难处、保留他的尊严，而不是把善意变成一笔押注未来的生意。'),
  ]),
  '陶渊明辞彭泽令':MaterialGuide('tao-yuan-ming','陶渊明在《归去来兮辞》序中自述家贫而出仕，任彭泽令后辞官归家。其选择涉及性情、生计及具体家庭处境。',[
    MaterialUse('人生选择','从彭泽官舍到田园篱下，陶渊明选择了另一种生活。读懂这份选择，既要看见归去的自在，也要看见生计的牵绊和耕作的辛劳。人生的道路不必人人相同，重要的是明白自己所爱、所求与所能承担。'),
    MaterialUse('坚持初心','官舍可以离开，生活可以改变，内心所珍重的东西却未必要丢掉。陶渊明辞彭泽令，启发我们区分外在道路和内在价值：坚持初心，有时恰恰需要重新选择一条路。'),
    MaterialUse('理想与现实','田园有菊花，也有躬耕之劳；归隐有清风，也有生计之忧。陶渊明的选择之所以值得细读，正在于它并非只有诗意而无现实。向往理想，需要勇气；承担理想的代价，更需要清醒。'),
  ]),
  '徐霞客考察与游记':MaterialGuide('xu-xia-ke','徐霞客长期行旅，观察山川、河流、洞穴等地理现象，留下游记。后世整理保存了相关记录。',[
    MaterialUse('知行合一','纸上可见山川之名，脚下方知山川之形。徐霞客一路观察，一路辨认，一路记录，把眼前所见留在游记之中。读书让我们知道世界辽阔，行走让我们理解辽阔何在，记录则让个人见闻成为后人可以借鉴的知识。'),
    MaterialUse('人生选择','远行不仅有山水之美，还有路途之艰；探究不仅有发现之喜，还有记录之细。徐霞客的游记让我们明白，选择自己热爱的道路，不只要愿意欣赏沿途的风景，也要愿意承担行走本身的辛劳。'),
    MaterialUse('文化传承','山川不会因为人的离去而停止变化，留下的文字却能让后来者追寻往昔的踪迹。徐霞客的观察与后人的整理，共同延长了知识的生命。有人走向山水，有人伏案记录，有人守护文献，传承便在这些工作中延续。'),
  ]),
};

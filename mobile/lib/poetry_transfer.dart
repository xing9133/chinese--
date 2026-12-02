import 'essay_library.dart';
import 'scenes.dart';
import 'seed_poems.dart';

part 'poetry_transfer_expansion.dart';
part 'poetry_transfer_forms.dart';
part 'poetry_transfer_expansion_b.dart';
part 'poetry_transfer_ensembles.dart';

class TransferUse {
  const TransferUse(this.topic,this.aliases,this.bridge,this.example,this.caution,{this.direct=false});
  final String topic,bridge,example,caution;
  final List<String> aliases;
  final bool direct;
}
class TransferGuide {
  const TransferGuide(this.context,this.uses);
  final String context;
  final List<TransferUse> uses;
}
class TransferCard {
  const TransferCard(this.id,this.source,this.original,this.guide,this.essays);
  final String id,original;
  final ClassicExcerpt source;
  final TransferGuide guide;
  final List<StudyEssay> essays;
}
class TransferMatch {
  const TransferMatch(this.card,this.use,this.score,this.matched);
  final TransferCard card;
  final TransferUse use;
  final int score;
  final List<String> matched;
}
class TransferLibrary {
  TransferLibrary._(this.cards,this.essayLibrary);
  final List<TransferCard> cards;
  final EssayLibrary essayLibrary;
  List<TransferEnsemble> ensemblesFor(String id,String topic)=>transferEnsembles.where((e)=>e.topic==topic&&e.poemIds.contains(id)).toList();
  List<TransferForm> formsFor(String id,String topic)=>transferForms.where((f)=>f.poemId==id&&f.topic==topic).toList();
  List<String> get topics=>cards.expand((c)=>c.guide.uses.map((u)=>u.topic)).toSet().toList()..sort();
  static TransferLibrary fromEssays(EssayLibrary library){
    final cards=<TransferCard>[];
    for(final entry in {...transferGuides,...expandedTransferGuides,...secondTransferGuides}.entries){
      if(entry.value.context.trim().isEmpty||entry.value.uses.length<2||entry.value.uses.map((u)=>u.topic).toSet().length!=entry.value.uses.length||entry.value.uses.any((u)=>[u.topic,u.bridge,u.example,u.caution].any((s)=>s.trim().isEmpty)))throw FormatException('迁移指导无效：'+entry.key);
      final source=baseClassics[entry.key];
      if(source==null)throw FormatException('未知摘句：${entry.key}');
      final originals=seedPoems.where((p)=>p.author==source.author&&p.title==source.title&&p.content.contains(source.quote)).toList();
      if(originals.isEmpty)throw FormatException('摘句未匹配内置原文：${entry.key}');
      final essays=library.essays.where((e)=>e.refs.any((r)=>r.id==entry.key)).toList();
      cards.add(TransferCard(entry.key,source,originals.first.content,entry.value,List.unmodifiable(essays)));
    }
    if(cards.length!=transferGuides.length+expandedTransferGuides.length+secondTransferGuides.length)throw const FormatException('重复诗词指导ID');
    final byId={for(final c in cards)c.id:c};
    final ids=<String>{};
    for(final f in transferForms){
      if(!ids.add(f.id)||byId[f.poemId]?.guide.uses.any((u)=>u.topic==f.topic)!=true||
        !['诗词开篇','诗词结尾','诗意化用','诗词人物论证'].contains(f.kind)||
        f.text.trim().isEmpty||f.technique.trim().isEmpty||
        (f.kind=='诗词人物论证')!=f.materialId.isNotEmpty)throw FormatException('写法示范无效：'+f.id);
    }
    final ensembleIds=<String>{};
    for(final e in transferEnsembles){
      if(!ensembleIds.add(e.id)||e.poemIds.length<2||e.poemIds.length>3||
        e.poemIds.toSet().length!=e.poemIds.length||
        e.poemIds.any((id)=>byId[id]?.guide.uses.any((u)=>u.topic==e.topic)!=true)||
        e.materialIds.toSet().length!=e.materialIds.length||
        [e.title,e.topic,e.text,e.technique].any((s)=>s.trim().isEmpty)){
        throw FormatException('组合诗词指导无效：'+e.id);
      }
    }
    return TransferLibrary._(List.unmodifiable(cards),library);
  }
  // Only explicit curated matches; no fabricated embeddings or confidence percentages.
  static String normalize(String value)=>value.toLowerCase().replaceAll(RegExp(r'[\s，。！？、；：,.!?;:“”‘’《》「」（）()]+'),'');
  List<TransferMatch> search(String query,{String topic='',int limit=30}){
    final q=normalize(query);
    if(q.isEmpty&&topic.isEmpty)return [];
    final results=<TransferMatch>[];
    for(final c in cards){
      TransferMatch? best;
      for(final u in c.guide.uses){
        if(topic.isNotEmpty&&u.topic!=topic)continue;
        final hits=<String>[];
        var score=topic.isNotEmpty?10:0;
        if(q.isNotEmpty){
          if(q.contains(normalize(u.topic))){score+=12;hits.add(u.topic);}
          for(final a in u.aliases.toSet()){
            if(a!=u.topic&&normalize(a).length>=2&&q.contains(normalize(a))){score+=4;hits.add(a);}
          }
          if(q==normalize(c.source.quote)||q==normalize(c.source.title)||q==normalize(c.source.author)){score+=8;hits.add('原句或出处');}
          else if(q.length>=4&&normalize(c.source.quote).contains(q)){score+=8;hits.add('摘句片段');}
          if(hits.isEmpty)continue;
        }
        if(u.direct)score+=1;
        final m=TransferMatch(c,u,score,List.unmodifiable(hits));
        if(best==null||m.score>best.score)best=m;
      }
      if(best!=null)results.add(best);
    }
    results.sort((a,b){final s=b.score.compareTo(a.score);return s!=0?s:a.card.id.compareTo(b.card.id);});
    return results.take(limit.clamp(0,100).toInt()).toList();
  }
  List<TransferMatch> related(TransferCard card,String topic)=>search('',topic:topic).where((m)=>m.card.id!=card.id).take(6).toList();
}

// Modern applications and original examples are editorial drafts, not the poets' intentions.
const transferGuides=<String,TransferGuide>{
  'youshan':TransferGuide('山村行旅中，山水曲折，行人由疑无路到发现村落。',[
    TransferUse('遭遇挫折',['困境','逆境','失败','走出低谷','山重水复'],'从眼前受阻转向寻找尚未发现的可能。','山重水复疑无路，妙处正在一个疑字。眼前的阻隔未必就是道路的尽头，手中失效的办法也未必就是唯一的办法。肯回望来路，肯辨明困局，肯寻找此前忽略的方向，才可能在曲折中重新发现出路。','不能把转机写成成功必然。'),
    TransferUse('坚持与变通',['改变方法','坚持还是放弃','坚持','变通','换个角度','另辟蹊径','转弯'],'山路的曲折可以引出目标与路径的区别。','远方不变，脚下的路却可以改变。山重水复之际，若只执意向前，便可能一次次回到原处；若肯辨认地形，调整脚步，转弯也许正是另一种前进。','诗中没有主动改换方法的明确记载，应标明现代引申。'),
    TransferUse('创新思维',['创新','突破惯性','新思路','新方法'],'从看似无路的经验联想到发现新可能。','山路曲折，一眼望不见的地方，未必没有新的风景。创新也常始于这样的追问：旧办法为何失效？还有什么条件未曾利用？能否换一种方式解决同一个问题？','不能当成发明或创新成功的历史证据。'),
    TransferUse('人生选择',['选择','转折','岔路','重新开始'],'以行旅比喻人生道路。','人生有直路，也有岔路；有顺遂的行程，也有不得不重新辨认的方向。一段路未能走通，不必急着否定整个旅程。看清所求，衡量所能，再决定下一步往何处走。','并非所有选择都能带来理想结果。'),
  ]),
  'zhushi':TransferGuide('以石缝中的竹子承受风雨，呈现坚韧的形象。',[
    TransferUse('坚持初心',['坚守','信念','初心','持之以恒'],'竹的扎根和坚劲可引申为原则与信念。','咬定青山，是竹的根；任尔东西南北风，是竹的劲。人的坚守亦然，须先辨明值得扎根的原则，才谈得上风雨中的定力。守其正而不固执，知其错而敢改，方能使坚韧不失清醒。','不要把固执误作坚韧。'),
    TransferUse('遭遇挫折',['磨难','逆境','困难','抗挫'],'从风雨中的竹子写承受压力的力量。','风有来去，竹有屈伸。郑燮写石间之竹，令人想到身处困顿仍可保有自己的方向。面对压力，既需坚忍的心，也需扶助的手，更需合宜的办法。困难不能证明人的价值，认真应对困难却自有意义。','苦难本身并不自动造就成长。'),
  ]),
  'xinglu':TransferGuide('诗中先写仕途困顿和行路艰难，结尾转向对前途的信心。',[
    TransferUse('理想与信念',['梦想','理想','信心','志向','青年志向'],'结尾的扬帆意象可写困境中的志向。','冰塞黄河，雪满太行，李白笔下的路并非一帆风顺，却仍有长风与云帆的想象。理想不在于遮去眼前的冰雪，而在于看清冰雪之后，仍愿为远方积蓄力量。','信念不是结果保证。'),
    TransferUse('遭遇挫折',['失败','逆境','困境','低谷'],'先承认艰难再写重新出发。','拔剑四顾，是茫然；直挂云帆，是对未来的期许。人生的低谷里，允许自己暂时看不清方向，也可以从一个能够完成的小目标重新起步。路未必立即开阔，脚步却可以渐渐恢复。','不能截去前文把全诗解释为一帆风顺。'),
  ]),
  'choutian':TransferGuide('久遭贬谪之后与白居易相逢，诗中并置个人伤痛与世间新景。',[
    TransferUse('遭遇挫折',['困顿','失意','逆境','低谷'],'从个人失意转向更广阔的生活。','沉舟在侧，千帆依然行过；病树在前，万木又逢新春。刘禹锡没有抹去个人遭际的沉重，却也看见了世界仍在生长。受挫之后，可以记取昨日的伤痛，也可以给明日留一点希望。','不能说诗人已经毫无痛苦。'),
    TransferUse('传承与创新',['新旧交替','时代变化','创新','新生'],'借并置的新旧意象讨论变化。','一边是沉舟病树，一边是千帆万木。借刘禹锡诗中的新旧并置谈时代变化，应当看到旧经验的积累与新事物的成长并非总是相斥。让经验得到理解，让新知得到检验，让值得传承的价值获得新的表达，更新才有深厚根基。','不应把个人遭际直接解释为淘汰落后者的主张。'),
  ]),
  'dongye':TransferGuide('陆游勉励子女读书求学，强调亲身实践。',[
    TransferUse('知行合一',['实践','学以致用','动手','躬行','纸上谈兵'],'由书本认识走向亲身实践。','地图能指明山川所在，却不能代替脚步走过山川。陆游劝子躬行，正道出读书与实践的关系：书中所得为行动指路，亲身所见使认识深入，反思所得又能照亮下一次求知。','不等于否定读书和理论。',direct:true),
    TransferUse('勤奋学习',['学习','求知','治学','学习方法'],'勤学不仅积累知识，也检验理解。','背下原理，是求学的一步；能解释现象，是更深的一步；能用原理解答新的问题，才使所学逐渐化为本领。纸上之知若能与实践相接，一页书便可能打开更广阔的天地。','不能简单解释为延长学习时间。'),
  ]),
  'yuan':TransferGuide('庐山因观察位置而呈现不同面貌，诗人指出身处其中的局限。',[
    TransferUse('换位思考',['换个角度','多角度','视角','换位','立场'],'有限观察引出对不同视角的理解。','同一座庐山，横看成岭，侧看成峰。与人相处，也不能只凭自己的位置断定别人所见。肯听对方的讲述，肯了解不同的处境，肯回到共同的事实，才可能从各自的一面走向较为完整的认识。','不同视角不意味着所有判断同样正确。'),
    TransferUse('理性判断',['独立思考','认知局限','辨别信息','判断','偏见'],'由观察局限引出补充证据。','身在山中，眼前的景象最为真切，却未必是山的全部。理性判断贵在肯离开熟悉的角度，补充尚未掌握的材料，再让不同的解释接受事实检验。不轻信自己的第一眼，也不轻信旁人的最后一句。','不能据此否定获得可靠认识的可能。'),
  ]),
  'guanshu':TransferGuide('方塘的清澈与源头活水相联，以景物寄寓读书所得。',[
    TransferUse('勤奋学习',['读书','学习','求知','积累'],'不断求知可以更新理解。','一方清塘有赖源头活水，求知亦须不断更新。读书不仅是记住更多答案，更要让新见闻与旧认识相遇，让新疑问与旧答案相辨，让日积月累的知识真正流动起来。','不应把机械积累当成理解。',direct:true),
    TransferUse('传承与创新',['创新','文化传承','新知识','更新'],'从活水比喻引出文化持续更新。','源头活水不断注入，方塘才得以保持清澈。借朱熹诗意谈文化，传承不是将往昔封存在柜中，创新也不是割断来处。读懂旧有的智慧，以新的工具研究它、传播它，传统便能在新的生活中延续。','这是现代引申，并非朱熹直接讨论现代创新。'),
  ]),
  'wangan':TransferGuide('登临高处，视野超越遮眼浮云，寄寓志意与眼界。',[
    TransferUse('理性判断',['眼界','格局','独立思考','辨别信息','长远'],'从高度与视野谈超越局部遮蔽。','浮云虽在眼前，山外仍有辽阔天地。遇到纷杂的议论，不妨先把一时的声音放回长久的事实中辨认。看清事情的来由，辨明材料的分量，再作自己的判断，才不会被眼前浮云遮住全部视野。','不能把身份地位等同于认知正确。'),
    TransferUse('理想与信念',['志向','理想','信念'],'借登高意象写志向与定力。','登临高处，所见愈远；心怀远志，亦当认真看待眼前的得失。不为一时掌声忘其所求，不为一次失意轻弃其志，不为纷杂议论丢失判断，理想才不只是挂在嘴边的愿望。','有远志仍需核实事实。'),
  ]),
  'chunyu':TransferGuide('春雨随夜风而来，悄然滋润万物。',[
    TransferUse('教育与成长',['教育','成长','老师','潜移默化','陪伴'],'从春雨的滋养写不张扬的教育影响。','春雨随风潜入夜，润物细无声。教育中有些影响亦如此，不在惊天动地的一句话，而在一次耐心的讲解、一个及时的提问、一份恰到好处的鼓励。让知识渐入心间，让本领逐渐扎根，成长自有它的时节。','原诗写春雨，教育属于引申；不等同放任不管。'),
    TransferUse('感恩',['恩情','关爱','善意','帮助'],'留意日常中不显眼的照料。','有些恩情不曾敲锣打鼓，只像夜雨那样悄然来过。清晨看见新叶，方知昨夜有雨；长大后懂得照料，才明白往日许多寻常举动的分量。记得这些温暖，也愿在力所能及之处将温暖传递下去。','不要把所有帮助都说成无条件付出。'),
  ]),
  'shuidiao':TransferGuide('词人中秋怀念亲人，从人间离合和月相变化体会人生难全。',[
    TransferUse('接纳不完美',['遗憾','不完美','释怀','接受','得失'],'由离合难全引出对有限性的理解。','月有圆缺，人有聚散。苏轼由中秋望月写出人生难全的感慨。承认有些愿望难以如期实现，并不妨碍我们珍重已经拥有的事物；不必强求昨日圆满，也不必放弃今日可以努力的部分。','接纳不等于停止改善可以改变的事情。'),
    TransferUse('亲情',['思念','亲人','离别','团聚'],'从月相写亲人离合与思念。','不能相聚的夜晚，明月仍照着远方的人。苏轼借月写离合，今日的我们则可以用问候与倾听回应牵挂。亲情之深，不只在团圆时满堂欢笑，也在分别时仍愿认真关心彼此的生活。','不能把亲人离别一概写成无足轻重。',direct:true),
  ]),
  'zhiyou':TransferGuide('送别友人时，王勃以开阔的胸襟写知己之间不受距离阻隔的情谊。',[
    TransferUse('友情',['知己','朋友','友谊','远方','离别'],'距离不必成为情谊的终点。','海内存知己，天涯若比邻。毕业之后，朋友或将各奔远方，但情谊未必止于一间旧教室。相聚时珍重彼此，分别后保持联络，遇到困难愿意相助，才能使诗中的祝愿有了现实的温度。','不等于友谊可以完全不经营。',direct:true),
    TransferUse('沟通与理解',['沟通','隔阂','理解','心灵距离'],'从空间之远引申为理解之近。','相隔千里的人可以彼此理解，同坐一室的人也可能各怀心事。沟通之贵，不只在说得多，更在听得进、问得明、愿意体察对方的处境。距离未必能由人缩短，理解却可以由一次真诚的交谈开始。','不能说沟通不需要实际行动。'),
  ]),
  'yousong':TransferGuide('游子吟以母亲缝衣写母爱，并感叹子女难以报答。',[
    TransferUse('感恩',['报答','恩情','感恩','母爱'],'从生活细节理解所受照料。','临行密密缝，缝进衣裳的是一针一线，也是对远行人的牵挂。孟郊以寸草与春晖写母恩，令人想到感恩不必总用宏大的言辞表达。记得问候，分担日常，认真回应亲人的需要，便是可以从今日做起的珍重。','不应把亲情简化为等价偿还。',direct:true),
    TransferUse('亲情',['父母','家人','母亲','家庭'],'用细小动作写深厚亲情。','离家时的一件衣裳，往往比许多关于亲情的道理更有温度。孟郊写慈母缝衣，将深厚情意安放在具体的动作里。写亲情，也应当先看见生活中的手与眼、话与行，让真实的细节承载感情。','不必将所有家庭关系理想化。',direct:true),
  ]),
  'chunwang':TransferGuide('安史之乱中，诗人面对沦陷的都城写山河、草木与忧思。',[
    TransferUse('家国情怀',['家国','爱国','山河','国家','时代责任'],'联系个人感受与国家处境。','国破山河在，城春草木深。山河依旧，人的生活却已因战乱而改变。读杜甫的忧思，便更懂得家国并非远离人间烟火的宏词：它关乎家庭的安稳、孩子的求学、百姓得以踏实度过的日子。','不可将战乱的哀痛写成单纯赏景。',direct:true),
    TransferUse('和平',['战争','和平','珍惜和平'],'从战乱造成的伤痛引出维护和平。','城中的草木依旧生长，昔日的生活却已不复原样。春望中的哀痛提醒今人，和平有许多寻常而珍贵的模样：一盏按时亮起的灯，一条可以安心行走的路，一家人平平安安的相聚。','不是对现代冲突的直接历史论断。'),
  ]),
  'meihua':TransferGuide('陆游以梅花零落而香气不改的形象寄托坚贞。',[
    TransferUse('坚持初心',['坚守','初心','原则','品格'],'处境改变而价值选择不改。','梅花可以零落，香气却仍如故。陆游以梅寄托坚贞，借来写今日的原则之守，贵在不因一时得失而轻易改其志，不因旁人评价而随意弃其节。真正的坚守也须有清醒的辨别，而非盲目的执拗。','不要把自我牺牲当成唯一的道德尺度。'),
    TransferUse('怀才不遇',['不被认可','失意','怀才不遇'],'从不随外界评价而改写自我价值。','花开未必有人赏，花落也未必有人知。陆游笔下的梅花给失意者另一种想象：不急于用外界掌声衡量自己，仍认真磨炼本领，也愿意从真实的意见中发现不足。','不能据此断言所有不被认可的人都具有才能。'),
  ]),
  'dengguan':TransferGuide('登楼远眺，在更高处寻求更广阔的视野。',[
    TransferUse('勤奋学习',['进步','学习','求知','精进'],'以登楼写不断拓展认识。','欲穷千里目，更上一层楼。学习的层次不只在答对更多题，也在看懂此前不懂的现象，提出此前想不到的问题。今日积累一分认识，明日便可能多见一分天地。','进步不只等于排名提高。'),
    TransferUse('理性判断',['眼界','视野','格局','长远'],'借登高写扩大观察范围。','站在楼下，只能看见近处的街巷；登楼之后，才可能将局部放进更大的图景。判断亦然，既要认真看清细节，也要了解事情所处的背景。远望不是忽略近处，而是让近处有了可以理解的位置。','登高不保证判断正确。'),
  ]),
  'guo':TransferGuide('文天祥在被俘后写下此诗，以山河破碎、个人遭际及最后的丹心表达忠贞。',[
    TransferUse('家国情怀',['家国','爱国','山河','国家'],'从诗人的家国之忧理解其价值选择。','山河破碎之际，文天祥以丹心写下自己的历史选择。今日读他的诗，不仅要理解忠贞的分量，也要珍视普通人安稳生活的价值。家国之情可以见于求学之勤、履职之诚、服务社会之实。','须保留具体历史语境，不鼓励把牺牲本身当作目标。',direct:true),
    TransferUse('责任担当',['责任','担当','职责','使命','承担'],'由忠贞引申到面对困难仍履行责任。','文天祥的丹心属于特定历史处境。今日的担当不必模仿古人的生死选择，却可以体现在平常的职责中：有事不推诿，有诺不轻弃，有错肯承担。将眼前的责任认真完成，也是一种值得敬重的坚守。','现代责任不等于仿效古人的生死选择。'),
  ]),
  'changge':TransferGuide('汉乐府以春日葵叶、时序变化和百川东流比拟时光流逝，末尾勉励年少努力。',[
    TransferUse('珍惜当下',['时间','珍惜','光阴','年华','拖延'],'借不可逆的时间说明及时行动。','百川东到海，何时复西归？时间的可贵，在于逝去之后难以重来。给值得学习的知识留出时间，给值得珍惜的人留出时间，也给身心休息留出时间，才能让光阴真正服务于生活。','珍惜时间不等于拒绝休息或把年龄当成人生界限。',direct:true),
    TransferUse('勤奋学习',['努力','勤学','学习','求学'],'由少壮努力引出当下的积累。','少壮不努力，老大徒伤悲，是古人对及时求学的劝勉。与其把未来的愿望留给未来，不如今日读懂一页书，练好一个步骤，弄清一个疑问。细小的积累若有方向，便可能成为日后行路的本领。','不可推导为晚年学习没有意义。'),
  ]),
  'wangjiang':TransferGuide('词人在超然台上触景生情，以试新茶与诗酒趁年华宽解思乡之愁。',[
    TransferUse('珍惜当下',['当下','年华','时光','生活','及时'],'从眼前可以珍重的生活写起。','且将新火试新茶，诗酒趁年华。思念远方并不妨碍珍惜眼前，未竟的愿望也不必夺走今日的所有光彩。试一盏新茶，读一卷好书，与身边的人认真交谈，便可让寻常的一日有自己的温度。','不应将诗酒趁年华解释成不顾责任的享乐。'),
    TransferUse('接纳不完美',['释怀','得失','遗憾','思乡'],'从无法立即改变的处境转向仍可经营的生活。','超然台上的苏轼仍有思乡之愁，却也愿试新茶、惜年华。有些不能立即改变的事情，可以先承认它的存在；眼前尚可经营的生活，也值得认真照料。心有牵挂，脚下仍可有路。','不等于不必解决现实困难。'),
  ]),
};

class TransferContrast {
  const TransferContrast(this.wrong,this.reason,this.revision);
  final String wrong,reason,revision;
}
const transferContrasts=<String,TransferContrast>{
  'youshan|坚持与变通':TransferContrast('只要坚持不懈，就一定会迎来柳暗花明。','把可能的转机写成必然成功，还忽略了题目中的变通。','陆游说山重水复疑无路，一个疑字提醒我们：眼前的困难未必已经穷尽所有可能。守住目标，换一种办法，也许就能发现此前未见的路。'),
  'zhushi|坚持初心':TransferContrast('千磨万击还坚劲，所以我们永远不能改变自己的想法。','把坚守原则混同于拒绝修正错误。','郑燮写竹在风中仍然坚劲。值得坚守的是扎根的信念，而不必是每一次具体的判断。'),
  'dongye|知行合一':TransferContrast('纸上得来终觉浅，可见读书没有用。','把对实践的强调变成对知识的否定。','陆游所说的躬行，是要把书中获得的认识放到实际生活中检验。读书让人明理，实践使人知其深浅。'),
  'yuan|换位思考':TransferContrast('不识庐山真面目，所以每个人的意见都正确。','观察位置有限并不能证明互相矛盾的判断都正确。','身在山中，只能看见山的一面。听取不同意见，再核对共同的事实，才可能逐渐接近事情的全貌。'),
  'chunyu|教育与成长':TransferContrast('杜甫认为最好的教育就是润物细无声，老师不必干预学生。','原诗写春雨；既错误归因给诗人，又把不张扬误解为不作为。','杜甫笔下的春雨悄然滋润万物。借此形容教育，恰可说明有些耐心的引导并不显眼，却能在学生心中留下长久的影响。'),
  'choutian|传承与创新':TransferContrast('沉舟病树代表落后的人，千帆万木说明我们应淘汰他们。','将诗人的个人遭际套成排斥他人的现代主张。','沉舟与千帆、病树与万木同时存在。借这一新旧并置的意象，可以讨论社会变化，却不能否认既往经验与人的价值。'),
};

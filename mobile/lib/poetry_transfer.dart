import 'essay_library.dart';
import 'scenes.dart';
import 'seed_poems.dart';

part 'poetry_transfer_expansion.dart';
part 'poetry_transfer_forms.dart';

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
  List<TransferForm> formsFor(String id,String topic)=>transferForms.where((f)=>f.poemId==id&&f.topic==topic).toList();
  List<String> get topics=>cards.expand((c)=>c.guide.uses.map((u)=>u.topic)).toSet().toList()..sort();
  static TransferLibrary fromEssays(EssayLibrary library){
    final cards=<TransferCard>[];
    for(final entry in {...transferGuides,...expandedTransferGuides}.entries){
      if(entry.value.context.trim().isEmpty||entry.value.uses.length<2||entry.value.uses.map((u)=>u.topic).toSet().length!=entry.value.uses.length||entry.value.uses.any((u)=>[u.topic,u.bridge,u.example,u.caution].any((s)=>s.trim().isEmpty)))throw FormatException('迁移指导无效：'+entry.key);
      final source=baseClassics[entry.key];
      if(source==null)throw FormatException('未知摘句：${entry.key}');
      final originals=seedPoems.where((p)=>p.author==source.author&&p.title==source.title&&p.content.contains(source.quote)).toList();
      if(originals.isEmpty)throw FormatException('摘句未匹配内置原文：${entry.key}');
      final essays=library.essays.where((e)=>e.refs.any((r)=>r.id==entry.key)).toList();
      cards.add(TransferCard(entry.key,source,originals.first.content,entry.value,List.unmodifiable(essays)));
    }
    if(transferGuides.keys.any(expandedTransferGuides.containsKey))throw const FormatException('重复诗词指导ID');
    final byId={for(final c in cards)c.id:c};
    final ids=<String>{};
    for(final f in transferForms){
      if(!ids.add(f.id)||byId[f.poemId]?.guide.uses.any((u)=>u.topic==f.topic)!=true||
        !['诗词开篇','诗词结尾','诗意化用','诗词人物论证'].contains(f.kind)||
        f.text.trim().isEmpty||f.technique.trim().isEmpty||
        (f.kind=='诗词人物论证')!=f.materialId.isNotEmpty)throw FormatException('写法示范无效：'+f.id);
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
    TransferUse('遭遇挫折',['困境','逆境','失败','走出低谷','山重水复'],'从眼前受阻转向寻找尚未发现的可能。','一道题解不出来，不妨先回看走错的那一步。陆游写下的柳暗花明，珍贵之处恰在一个疑字：眼前看不到路，未必真的无路。','不能把转机写成成功必然。'),
    TransferUse('坚持与变通',['改变方法','坚持还是放弃','坚持','变通','换个角度','另辟蹊径','转弯'],'山路的曲折可以引出目标与路径的区别。','向着同一个远方，未必只能走同一条路。山重水复时，拐过一道弯，也许比原地等待更接近村庄。','诗中没有主动改换方法的明确记载，应标明现代引申。'),
    TransferUse('创新思维',['创新','突破惯性','新思路','新方法'],'从看似无路的经验联想到发现新可能。','当熟悉的答案不再奏效，先问问自己是否漏看了一个方向。','不能当成发明或创新成功的历史证据。'),
    TransferUse('人生选择',['选择','转折','岔路','重新开始'],'以行旅比喻人生道路。','走错一段路并不等于走错一生，山外仍有可供选择的道路。','并非所有选择都能带来理想结果。'),
  ]),
  'zhushi':TransferGuide('以石缝中的竹子承受风雨，呈现坚韧的形象。',[
    TransferUse('坚持初心',['坚守','信念','初心','持之以恒'],'竹的扎根和坚劲可引申为原则与信念。','竹之所以经得起风，是因为根扎在岩中。人的坚守也须有值得坚守的原则。','不要把固执误作坚韧。'),
    TransferUse('遭遇挫折',['磨难','逆境','困难','抗挫'],'从风雨中的竹子写承受压力的力量。','风雨不能由人选择，却可以在风雨中守住自己的方向。','苦难本身并不自动造就成长。'),
  ]),
  'xinglu':TransferGuide('诗中先写仕途困顿和行路艰难，结尾转向对前途的信心。',[
    TransferUse('理想与信念',['梦想','理想','信心','志向','青年志向'],'结尾的扬帆意象可写困境中的志向。','冰塞川、雪满山之后仍有云帆。李白的诗使我们看见，信心并不来自对困难的无视。','信念不是结果保证。'),
    TransferUse('遭遇挫折',['失败','逆境','困境','低谷'],'先承认艰难再写重新出发。','一个人可以有拔剑四顾的茫然，也可以在茫然之后继续寻找出路。','不能截去前文把全诗解释为一帆风顺。'),
  ]),
  'choutian':TransferGuide('久遭贬谪之后与白居易相逢，诗中并置个人伤痛与世间新景。',[
    TransferUse('遭遇挫折',['困顿','失意','逆境','低谷'],'从个人失意转向更广阔的生活。','沉舟还在，千帆也在。人不必忘记自己的伤痛，才有资格重新看见春天。','不能说诗人已经毫无痛苦。'),
    TransferUse('传承与创新',['新旧交替','时代变化','创新','新生'],'借并置的新旧意象讨论变化。','旧经验值得记取，新事物也值得认真观察；两者不必互相抹去。','不应把个人遭际直接解释为淘汰落后者的主张。'),
  ]),
  'dongye':TransferGuide('陆游勉励子女读书求学，强调亲身实践。',[
    TransferUse('知行合一',['实践','学以致用','动手','躬行','纸上谈兵'],'由书本认识走向亲身实践。','读懂一份地图不等于走过那片山川。陆游劝子躬行，正提醒我们让知识经得起真实生活的检验。','不等于否定读书和理论。',direct:true),
    TransferUse('勤奋学习',['学习','求知','治学','学习方法'],'勤学不仅积累知识，也检验理解。','背下原理之后再亲手做一次实验，有些原来似懂非懂的地方便清楚了。','不能简单解释为延长学习时间。'),
  ]),
  'yuan':TransferGuide('庐山因观察位置而呈现不同面貌，诗人指出身处其中的局限。',[
    TransferUse('换位思考',['换个角度','多角度','视角','换位','立场'],'有限观察引出对不同视角的理解。','同一座山，在不同方向有不同的形状。听到与自己不同的意见时，不妨先问对方站在何处。','不同视角不意味着所有判断同样正确。'),
    TransferUse('理性判断',['独立思考','认知局限','辨别信息','判断','偏见'],'由观察局限引出补充证据。','身在问题之中，最需要的是走出已有判断，再看看那些此前被忽略的事实。','不能据此否定获得可靠认识的可能。'),
  ]),
  'guanshu':TransferGuide('方塘的清澈与源头活水相联，以景物寄寓读书所得。',[
    TransferUse('勤奋学习',['读书','学习','求知','积累'],'不断求知可以更新理解。','一方池水若无活水，清澈便难以长久。读书也是不断为自己的认识补充新鲜来源。','不应把机械积累当成理解。',direct:true),
    TransferUse('传承与创新',['创新','文化传承','新知识','更新'],'从活水比喻引出文化持续更新。','传统的生命力不只在保存，也在后人认真理解之后重新运用。','这是现代引申，并非朱熹直接讨论现代创新。'),
  ]),
  'wangan':TransferGuide('登临高处，视野超越遮眼浮云，寄寓志意与眼界。',[
    TransferUse('理性判断',['眼界','格局','独立思考','辨别信息','长远'],'从高度与视野谈超越局部遮蔽。','一时的喧嚣容易遮住眼前的路，判断事情还须把目光放到更长的时间里。','不能把身份地位等同于认知正确。'),
    TransferUse('理想与信念',['志向','理想','信念'],'借登高意象写志向与定力。','有了值得追求的远方，才不至于被路旁每一次得失牵住脚步。','有远志仍需核实事实。'),
  ]),
  'chunyu':TransferGuide('春雨随夜风而来，悄然滋润万物。',[
    TransferUse('教育与成长',['教育','成长','老师','潜移默化','陪伴'],'从春雨的滋养写不张扬的教育影响。','老师有时只是问了一句为什么，却让学生多年以后仍愿追问。这样的影响恰如春雨，来得安静。','原诗写春雨，教育属于引申；不等同放任不管。'),
    TransferUse('感恩',['恩情','关爱','善意','帮助'],'留意日常中不显眼的照料。','有些恩情像夜雨，清晨看见新叶时，才知道它曾经来过。','不要把所有帮助都说成无条件付出。'),
  ]),
  'shuidiao':TransferGuide('词人中秋怀念亲人，从人间离合和月相变化体会人生难全。',[
    TransferUse('接纳不完美',['遗憾','不完美','释怀','接受','得失'],'由离合难全引出对有限性的理解。','月有缺时，人亦有不能如愿的时候。承认缺憾，并不妨碍我们珍重仍然拥有的生活。','接纳不等于停止改善可以改变的事情。'),
    TransferUse('亲情',['思念','亲人','离别','团聚'],'从月相写亲人离合与思念。','不能同桌吃饭的夜晚，抬头看见同一轮月亮，依然会想起远方的人。','不能把亲人离别一概写成无足轻重。',direct:true),
  ]),
  'zhiyou':TransferGuide('送别友人时，王勃以开阔的胸襟写知己之间不受距离阻隔的情谊。',[
    TransferUse('友情',['知己','朋友','友谊','远方','离别'],'距离不必成为情谊的终点。','毕业之后，同桌会各赴远方；真正的友谊却不只属于那间教室。','不等于友谊可以完全不经营。',direct:true),
    TransferUse('沟通与理解',['沟通','隔阂','理解','心灵距离'],'从空间之远引申为理解之近。','相隔千里仍能彼此理解，同坐一室也可能各怀心事。','不能说沟通不需要实际行动。'),
  ]),
  'yousong':TransferGuide('游子吟以母亲缝衣写母爱，并感叹子女难以报答。',[
    TransferUse('感恩',['报答','恩情','感恩','母爱'],'从生活细节理解所受照料。','那件缝过又补的衣服，比许多关于母爱的道理更能让我记起她的手。','不应把亲情简化为等价偿还。',direct:true),
    TransferUse('亲情',['父母','家人','母亲','家庭'],'用细小动作写深厚亲情。','离家时才发现，母亲塞进行李的那些小东西，装的是一路上的牵挂。','不必将所有家庭关系理想化。',direct:true),
  ]),
  'chunwang':TransferGuide('安史之乱中，诗人面对沦陷的都城写山河、草木与忧思。',[
    TransferUse('家国情怀',['家国','爱国','山河','国家','时代责任'],'联系个人感受与国家处境。','杜甫笔下草木依然生长，而城中人的生活已被战乱改变。爱国之情，也包含对普通人安稳生活的珍重。','不可将战乱的哀痛写成单纯赏景。',direct:true),
    TransferUse('和平',['战争','和平','珍惜和平'],'从战乱造成的伤痛引出维护和平。','读到国破城春，才更能懂得今日寻常的上学路何以值得珍惜。','不是对现代冲突的直接历史论断。'),
  ]),
  'meihua':TransferGuide('陆游以梅花零落而香气不改的形象寄托坚贞。',[
    TransferUse('坚持初心',['坚守','初心','原则','品格'],'处境改变而价值选择不改。','花瓣落了，香气仍在。真正的坚守，往往在没有掌声的时候才看得清楚。','不要把自我牺牲当成唯一的道德尺度。'),
    TransferUse('怀才不遇',['不被认可','失意','怀才不遇'],'从不随外界评价而改写自我价值。','无人赏识的日子里，仍可以认真做值得做的事。','不能据此断言所有不被认可的人都具有才能。'),
  ]),
  'dengguan':TransferGuide('登楼远眺，在更高处寻求更广阔的视野。',[
    TransferUse('勤奋学习',['进步','学习','求知','精进'],'以登楼写不断拓展认识。','学会一个公式之后，试着看看它能解释哪些原来不懂的现象。每上一层楼，所见便多一些。','进步不只等于排名提高。'),
    TransferUse('理性判断',['眼界','视野','格局','长远'],'借登高写扩大观察范围。','在一件小事上争论不休时，不妨把它放回整个问题中再看。','登高不保证判断正确。'),
  ]),
  'guo':TransferGuide('文天祥在被俘后写下此诗，以山河破碎、个人遭际及最后的丹心表达忠贞。',[
    TransferUse('家国情怀',['家国','爱国','山河','国家'],'从诗人的家国之忧理解其价值选择。','读文天祥的诗，不只记住最后的丹心，也要看见山河破碎时一个人的处境。','须保留具体历史语境，不鼓励把牺牲本身当作目标。',direct:true),
    TransferUse('责任担当',['责任','担当','职责','使命','承担'],'由忠贞引申到面对困难仍履行责任。','今天的担当大多不在惊天动地之处，而在自己的岗位上，把答应过的事情认真做完。','现代责任不等于仿效古人的生死选择。'),
  ]),
  'changge':TransferGuide('汉乐府以春日葵叶、时序变化和百川东流比拟时光流逝，末尾勉励年少努力。',[
    TransferUse('珍惜当下',['时间','珍惜','光阴','年华','拖延'],'借不可逆的时间说明及时行动。','与其等到来日再翻开那本书，不如今日读完几页。时间不会因我们的许愿而停留。','珍惜时间不等于拒绝休息或把年龄当成人生界限。',direct:true),
    TransferUse('勤奋学习',['努力','勤学','学习','求学'],'由少壮努力引出当下的积累。','少年时读过的书、练过的字，也许多年以后才显出它们的用处。','不可推导为晚年学习没有意义。'),
  ]),
  'wangjiang':TransferGuide('词人在超然台上触景生情，以试新茶与诗酒趁年华宽解思乡之愁。',[
    TransferUse('珍惜当下',['当下','年华','时光','生活','及时'],'从眼前可以珍重的生活写起。','思念远方并不妨碍我们珍惜今天。试一盏新茶，认真过好这一日，也是对时光的回应。','不应将诗酒趁年华解释成不顾责任的享乐。'),
    TransferUse('接纳不完美',['释怀','得失','遗憾','思乡'],'从无法立即改变的处境转向仍可经营的生活。','有些路今日还不能走，有些人今日还不能见，但手中的一日仍值得认真度过。','不等于不必解决现实困难。'),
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

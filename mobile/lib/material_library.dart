import 'essay_library.dart';
import 'scenes.dart';
import 'seed_poems.dart';

part 'material_expansion_18_2.dart';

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
    for(final card in standaloneMaterials){
      final g=card.guide,s=card.source,uri=Uri.tryParse(card.source.url);
      if(!RegExp(r'^[a-z0-9-]+
  }
}

// Original learning examples, not historical quotations or actual exam scripts.
const materialGuides=<String,MaterialGuide>{
  '鲧禹治水':MaterialGuide('gun-yu','古代治水叙事以鲧治水未成、禹承继治水为线索，后世常以堵疏之别说明顺应水势。故事属于古史传说，不是可以复原的现代工程记录。',[
    MaterialUse('遭遇挫折','治水传说中值得思索的是方法的转变。若面对同一个问题只肯重复旧办法，投入再多也未必有益；辨明问题的性质，才可能找到新的出路。'),
    MaterialUse('坚持与变通','禹承继的是治理水患的任务，并非必须沿用前人的每一种办法。守住目的与修正手段并不矛盾。'),
    MaterialUse('尊重规律','借治水故事谈尊重规律，比将其写成一味征服自然更有说服力。今日的实际治理仍须依据观测与科学证据。'),
  ]),
  '司马迁著《史记》':MaterialGuide('sima-qian','司马迁在遭受刑罚后仍继续史书写作。《报任安书》说明了他对著述使命的理解；《史记》的形成也依赖长期积累。',[
    MaterialUse('坚持初心','司马迁没有让个人遭际成为著述的终点。他所坚持的并非一时的情绪，而是尚待完成的史学工作。长久的志向，要在具体的工作中才有分量。'),
    MaterialUse('遭遇挫折','苦难本身不能写成成就的保证。司马迁的事例真正值得关注的是他在处境改变以后，仍能投入有意义的著述。'),
    MaterialUse('文化传承','后人读《史记》，得以从个人命运看见一个时代。把散落的记录整理成可供后世阅读的著述，也是一种对未来的责任。'),
  ]),
  '廉颇晚年求用与赵王遣使':MaterialGuide('lian-po','《史记》载赵王遣使察看廉颇是否仍可任用；廉颇展示自己的状态，使者受郭开贿赂后作出不实回报，赵王没有召回廉颇。',[
    MaterialUse('怀才不遇','廉颇未能再获任用，提醒我们人才的处境不仅取决于其能力，也受评价渠道和政治环境影响。不能把所有失意都归咎于个人。'),
    MaterialUse('公平评价','赵王所依据的信息受到了干扰。评价一个人，应尽量让事实经由可靠渠道抵达判断者，而不是任由利害关系左右结论。'),
    MaterialUse('辨别信息','廉颇的故事说明，信息的提供者并非总是中立。面对影响他人前途的判断，核实来源比轻率接受一面之词更重要。'),
  ]),
  '宋濂求学经历':MaterialGuide('song-lian','宋濂在《送东阳马生序》中回忆少年时借书抄录、按期归还及远行求教的经历，表达了对知识的渴望。',[
    MaterialUse('勤奋学习','宋濂求学之可贵，不只在严寒中的坚持，更在主动寻找书籍和老师。勤奋若能指向真正的问题，便不只是时间的堆积。'),
    MaterialUse('诚信','借书手录之后依约归还，是求学故事里容易被忽略的细节。守信使知识得以在不同的人手中流转。'),
    MaterialUse('珍惜机会','今日获得书籍比古时便利，恰好意味着我们可以把更多精力用在理解与运用上。珍惜条件，不等于刻意重现古人的困苦。'),
  ]),
  '屠呦呦与青蒿素研究':MaterialGuide('tu-youyou','屠呦呦及团队从传统医药文献获得启发，调整青蒿提取方法，推进实验与临床研究。此事涉及多方科研人员贡献。',[
    MaterialUse('责任担当','药物最终面对的是患者。青蒿素研究让人看到，济世之心必须与严谨实验相结合，善意才可能转化为可靠的医疗成果。'),
    MaterialUse('传承与创新','古籍中的用法提供了值得追问的线索，现代实验则承担检验的任务。传统与创新之间，并不是简单的取舍关系。'),
    MaterialUse('科学精神','研究遇到困难时，应把注意力放在可检验的条件上。调整提取方法的历程，正可说明科学进步需要证据和不断修正。'),
  ]),
  '诸葛亮《前出师表》':MaterialGuide('zhuge-liang','《前出师表》讨论听取劝谏、公正赏罚、任用贤才与出师责任，并提出若使命不成应追究自己的责任。',[
    MaterialUse('责任担当','《前出师表》中关于赏罚和自请追责的文字，使担当有了具体尺度。承担职务不仅要努力办事，也要愿意接受约束。'),
    MaterialUse('虚心纳谏','诸葛亮重视听取意见。一个负责的人未必能独自洞察所有问题，因此让不同意见有表达的机会，也是做好工作的条件。'),
    MaterialUse('公平与公正','表文所论赏罚不宜因内外而异。联系现代生活，可以讨论一致的规则何以有助于共同体建立信任，而不必照搬古代政治制度。'),
  ]),
  '林觉民《与妻书》':MaterialGuide('lin-jue-min','林觉民在1911年广州起义前夕给妻子写信，回忆夫妻情感，并将私人牵挂与时代处境相联系。',[
    MaterialUse('家国情怀','《与妻书》的动人之处，在于关切时代的人仍有难以割舍的亲情。真正值得珍重的山河，包含其中一个个希望安稳生活的家庭。'),
    MaterialUse('亲情','家书中的回忆使历史人物重新成为有情感、有牵挂的普通人。读史不能只看宏大事件，也应理解事件给家庭带来的代价。'),
    MaterialUse('和平','面对历史中的离别，今日的回应可以落实于尊重生命、维护和平与改善公共生活，而非将牺牲本身当作追求。'),
  ]),
  '管仲与鲍叔牙的交往':MaterialGuide('guan-bao','《史记·管晏列传》记载鲍叔了解管仲的贫困和才能，没有仅凭一时得失判断他，并向齐桓公举荐管仲。',[
    MaterialUse('友情','鲍叔之知管仲，贵在能看到行为背后的处境。朋友之间真正需要的，并非一味赞同，而是耐心理解和诚恳判断。'),
    MaterialUse('人才评价','鲍叔荐贤说明识人的眼光不应局限于个人得失。把合适的人推荐到合适的位置，也是在承担公共责任。'),
    MaterialUse('宽容待人','理解一个人的具体困难，能够避免仓促地给他定性。但宽容不等于纵容错误，仍需要原则与事实。'),
  ]),
  '漂母饭韩信':MaterialGuide('piao-mu','《史记》记载漂母见韩信饥饿而供饭，不以报偿为目的；韩信后来显贵，以千金相赠。',[
    MaterialUse('感恩','千金之赠不能穷尽一碗饭的分量。记得自己曾经得到的照料，并愿意把这份善意传递给别人，比计较等价偿还更重要。'),
    MaterialUse('善意传递','漂母帮助的是眼前饥饿的人，而不是等待日后显贵的韩信。善意之可贵，正在于它不以受助者的将来作为条件。'),
    MaterialUse('尊重他人','帮助困顿中的人，不应以他的成就决定是否值得。珍视人的尊严，与期待一个人的未来回报，是两件不同的事。'),
  ]),
  '陶渊明辞彭泽令':MaterialGuide('tao-yuan-ming','陶渊明在《归去来兮辞》序中自述家贫而出仕，任彭泽令后辞官归家。其选择涉及性情、生计及具体家庭处境。',[
    MaterialUse('人生选择','读陶渊明辞官，既要看见归去的自在，也要看见出仕之前的生计之忧。成熟的选择不是只凭一时喜好，而是明白自己愿意承担什么。'),
    MaterialUse('坚持初心','从出仕到归田，生活方式有所改变，诗人对自身性情的认识却更清楚。坚持可以体现为重新选择合适的生活。'),
    MaterialUse('理想与现实','归田并没有使耕作和贫乏凭空消失。追求理想需要理解现实代价，不能把文学中的田园意象当作不必承担责任的生活。'),
  ]),
  '徐霞客考察与游记':MaterialGuide('xu-xia-ke','徐霞客长期行旅，观察山川、河流、洞穴等地理现象，留下游记。后世整理保存了相关记录。',[
    MaterialUse('知行合一','山川的形貌并非只靠想象便能明白。徐霞客的观察与记录说明，实地体验和可靠文字可以使知识更接近真实。'),
    MaterialUse('人生选择','远游不只是欣赏风景，还意味着承担行路的艰辛与记录的琐碎。喜欢一件事，往往要看是否愿意长期做它的普通部分。'),
    MaterialUse('文化传承','行旅会结束，认真留下的记录却能使后来人继续认识山川。知识的传承，需要有人观察，也需要有人整理和保存。'),
  ]),
};
).hasMatch(g.id)||!ids.add(g.id)||!names.add(s.name)||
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
    return MaterialLibrary._(List.unmodifiable(cards));
  }
}

// Original learning examples, not historical quotations or actual exam scripts.
const materialGuides=<String,MaterialGuide>{
  '鲧禹治水':MaterialGuide('gun-yu','古代治水叙事以鲧治水未成、禹承继治水为线索，后世常以堵疏之别说明顺应水势。故事属于古史传说，不是可以复原的现代工程记录。',[
    MaterialUse('遭遇挫折','治水传说中值得思索的是方法的转变。若面对同一个问题只肯重复旧办法，投入再多也未必有益；辨明问题的性质，才可能找到新的出路。'),
    MaterialUse('坚持与变通','禹承继的是治理水患的任务，并非必须沿用前人的每一种办法。守住目的与修正手段并不矛盾。'),
    MaterialUse('尊重规律','借治水故事谈尊重规律，比将其写成一味征服自然更有说服力。今日的实际治理仍须依据观测与科学证据。'),
  ]),
  '司马迁著《史记》':MaterialGuide('sima-qian','司马迁在遭受刑罚后仍继续史书写作。《报任安书》说明了他对著述使命的理解；《史记》的形成也依赖长期积累。',[
    MaterialUse('坚持初心','司马迁没有让个人遭际成为著述的终点。他所坚持的并非一时的情绪，而是尚待完成的史学工作。长久的志向，要在具体的工作中才有分量。'),
    MaterialUse('遭遇挫折','苦难本身不能写成成就的保证。司马迁的事例真正值得关注的是他在处境改变以后，仍能投入有意义的著述。'),
    MaterialUse('文化传承','后人读《史记》，得以从个人命运看见一个时代。把散落的记录整理成可供后世阅读的著述，也是一种对未来的责任。'),
  ]),
  '廉颇晚年求用与赵王遣使':MaterialGuide('lian-po','《史记》载赵王遣使察看廉颇是否仍可任用；廉颇展示自己的状态，使者受郭开贿赂后作出不实回报，赵王没有召回廉颇。',[
    MaterialUse('怀才不遇','廉颇未能再获任用，提醒我们人才的处境不仅取决于其能力，也受评价渠道和政治环境影响。不能把所有失意都归咎于个人。'),
    MaterialUse('公平评价','赵王所依据的信息受到了干扰。评价一个人，应尽量让事实经由可靠渠道抵达判断者，而不是任由利害关系左右结论。'),
    MaterialUse('辨别信息','廉颇的故事说明，信息的提供者并非总是中立。面对影响他人前途的判断，核实来源比轻率接受一面之词更重要。'),
  ]),
  '宋濂求学经历':MaterialGuide('song-lian','宋濂在《送东阳马生序》中回忆少年时借书抄录、按期归还及远行求教的经历，表达了对知识的渴望。',[
    MaterialUse('勤奋学习','宋濂求学之可贵，不只在严寒中的坚持，更在主动寻找书籍和老师。勤奋若能指向真正的问题，便不只是时间的堆积。'),
    MaterialUse('诚信','借书手录之后依约归还，是求学故事里容易被忽略的细节。守信使知识得以在不同的人手中流转。'),
    MaterialUse('珍惜机会','今日获得书籍比古时便利，恰好意味着我们可以把更多精力用在理解与运用上。珍惜条件，不等于刻意重现古人的困苦。'),
  ]),
  '屠呦呦与青蒿素研究':MaterialGuide('tu-youyou','屠呦呦及团队从传统医药文献获得启发，调整青蒿提取方法，推进实验与临床研究。此事涉及多方科研人员贡献。',[
    MaterialUse('责任担当','药物最终面对的是患者。青蒿素研究让人看到，济世之心必须与严谨实验相结合，善意才可能转化为可靠的医疗成果。'),
    MaterialUse('传承与创新','古籍中的用法提供了值得追问的线索，现代实验则承担检验的任务。传统与创新之间，并不是简单的取舍关系。'),
    MaterialUse('科学精神','研究遇到困难时，应把注意力放在可检验的条件上。调整提取方法的历程，正可说明科学进步需要证据和不断修正。'),
  ]),
  '诸葛亮《前出师表》':MaterialGuide('zhuge-liang','《前出师表》讨论听取劝谏、公正赏罚、任用贤才与出师责任，并提出若使命不成应追究自己的责任。',[
    MaterialUse('责任担当','《前出师表》中关于赏罚和自请追责的文字，使担当有了具体尺度。承担职务不仅要努力办事，也要愿意接受约束。'),
    MaterialUse('虚心纳谏','诸葛亮重视听取意见。一个负责的人未必能独自洞察所有问题，因此让不同意见有表达的机会，也是做好工作的条件。'),
    MaterialUse('公平与公正','表文所论赏罚不宜因内外而异。联系现代生活，可以讨论一致的规则何以有助于共同体建立信任，而不必照搬古代政治制度。'),
  ]),
  '林觉民《与妻书》':MaterialGuide('lin-jue-min','林觉民在1911年广州起义前夕给妻子写信，回忆夫妻情感，并将私人牵挂与时代处境相联系。',[
    MaterialUse('家国情怀','《与妻书》的动人之处，在于关切时代的人仍有难以割舍的亲情。真正值得珍重的山河，包含其中一个个希望安稳生活的家庭。'),
    MaterialUse('亲情','家书中的回忆使历史人物重新成为有情感、有牵挂的普通人。读史不能只看宏大事件，也应理解事件给家庭带来的代价。'),
    MaterialUse('和平','面对历史中的离别，今日的回应可以落实于尊重生命、维护和平与改善公共生活，而非将牺牲本身当作追求。'),
  ]),
  '管仲与鲍叔牙的交往':MaterialGuide('guan-bao','《史记·管晏列传》记载鲍叔了解管仲的贫困和才能，没有仅凭一时得失判断他，并向齐桓公举荐管仲。',[
    MaterialUse('友情','鲍叔之知管仲，贵在能看到行为背后的处境。朋友之间真正需要的，并非一味赞同，而是耐心理解和诚恳判断。'),
    MaterialUse('人才评价','鲍叔荐贤说明识人的眼光不应局限于个人得失。把合适的人推荐到合适的位置，也是在承担公共责任。'),
    MaterialUse('宽容待人','理解一个人的具体困难，能够避免仓促地给他定性。但宽容不等于纵容错误，仍需要原则与事实。'),
  ]),
  '漂母饭韩信':MaterialGuide('piao-mu','《史记》记载漂母见韩信饥饿而供饭，不以报偿为目的；韩信后来显贵，以千金相赠。',[
    MaterialUse('感恩','千金之赠不能穷尽一碗饭的分量。记得自己曾经得到的照料，并愿意把这份善意传递给别人，比计较等价偿还更重要。'),
    MaterialUse('善意传递','漂母帮助的是眼前饥饿的人，而不是等待日后显贵的韩信。善意之可贵，正在于它不以受助者的将来作为条件。'),
    MaterialUse('尊重他人','帮助困顿中的人，不应以他的成就决定是否值得。珍视人的尊严，与期待一个人的未来回报，是两件不同的事。'),
  ]),
  '陶渊明辞彭泽令':MaterialGuide('tao-yuan-ming','陶渊明在《归去来兮辞》序中自述家贫而出仕，任彭泽令后辞官归家。其选择涉及性情、生计及具体家庭处境。',[
    MaterialUse('人生选择','读陶渊明辞官，既要看见归去的自在，也要看见出仕之前的生计之忧。成熟的选择不是只凭一时喜好，而是明白自己愿意承担什么。'),
    MaterialUse('坚持初心','从出仕到归田，生活方式有所改变，诗人对自身性情的认识却更清楚。坚持可以体现为重新选择合适的生活。'),
    MaterialUse('理想与现实','归田并没有使耕作和贫乏凭空消失。追求理想需要理解现实代价，不能把文学中的田园意象当作不必承担责任的生活。'),
  ]),
  '徐霞客考察与游记':MaterialGuide('xu-xia-ke','徐霞客长期行旅，观察山川、河流、洞穴等地理现象，留下游记。后世整理保存了相关记录。',[
    MaterialUse('知行合一','山川的形貌并非只靠想象便能明白。徐霞客的观察与记录说明，实地体验和可靠文字可以使知识更接近真实。'),
    MaterialUse('人生选择','远游不只是欣赏风景，还意味着承担行路的艰辛与记录的琐碎。喜欢一件事，往往要看是否愿意长期做它的普通部分。'),
    MaterialUse('文化传承','行旅会结束，认真留下的记录却能使后来人继续认识山川。知识的传承，需要有人观察，也需要有人整理和保存。'),
  ]),
};

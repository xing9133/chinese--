import 'essay_library.dart';
import 'scenes.dart';
import 'seed_poems.dart';

part 'language_training_expansion.dart';
part 'language_close_reading.dart';
part 'language_training_expansion_b1.dart';
part 'language_training_expansion_b2.dart';

const languageCategories=['开篇训练','结尾训练','段落表达','诗词融入','专项仿写','修改训练','范文细读'];
class LanguageLesson {
  const LanguageLesson(this.id,this.category,this.title,this.topic,this.example,this.technique,this.task,this.checks,{this.before='',this.poemId='',this.essayId='',this.paragraph=-1});
  final String id,category,title,topic,example,technique,task,before,poemId,essayId;
  final int paragraph; // -1 means last paragraph for a linked essay.
  final List<String> checks;
  ClassicExcerpt? get poem=>baseClassics[poemId];
}
class LanguageLibrary{
  LanguageLibrary(this.essays);
  final EssayLibrary essays;
  List<LanguageLesson> get lessons=>languageLessons;
  StudyEssay? essayFor(LanguageLesson lesson){
    for(final e in essays.essays){if(e.id==lesson.essayId)return e;}
    return null;
  }
  String exampleFor(LanguageLesson lesson){
    if(lesson.essayId.isEmpty)return lesson.example;
    final e=essayFor(lesson);
    if(e==null)throw const FormatException('关联范文缺失');
    final paras=e.body.split('\n\n');
    final i=lesson.paragraph==-1?paras.length-1:lesson.paragraph;
    if(i<0||i>=paras.length)throw const FormatException('范文段落缺失');
    return paras[i];
  }
  void validate(){
    final ids=<String>{},texts=<String>{},linked=<String>{};
    for(final l in lessons){
      if(!RegExp(r'^lang-[a-z0-9-]+$').hasMatch(l.id)||!ids.add(l.id)||!languageCategories.contains(l.category)||l.checks.length<2||
        [l.title,l.topic,l.technique,l.task,...l.checks].any((s)=>s.trim().isEmpty)||exampleFor(l).trim().isEmpty)throw FormatException('语言训练卡无效：${l.id}');
      final example=exampleFor(l).replaceAll(RegExp(r'\s+'),'');
      if(!texts.add(example))throw FormatException('重复训练示范：${l.id}');
      if(l.essayId.isNotEmpty&&!linked.add(l.essayId+'|'+l.paragraph.toString()))throw FormatException('重复范文选段：${l.id}');
      if(l.poemId.isNotEmpty){
        final p=l.poem;
        if(p==null||!seedPoems.any((s)=>s.author==p.author&&s.title==p.title&&s.content.contains(p.quote)))throw FormatException('诗词原文未匹配：${l.id}');
      }
    }
  }
  List<LanguageLesson> search(String query,{String category=''}) {
    final q=query.trim().toLowerCase();
    return lessons.where((l)=>(category.isEmpty||l.category==category)&&
      (q.isEmpty||[l.title,l.topic,l.technique,l.category,l.task,l.poem?.quote??'',l.poem?.author??''].join(' ').toLowerCase().contains(q))).toList();
  }
}

// Original instructional examples and exercises, not real exam scripts.
// Linked essay passages are read from the existing original study corpus.
const languageLessons=<LanguageLesson>[
  LanguageLesson('lang-open-scene','开篇训练','让一个动作先发生','亲情',
    '车站的广播响了两遍。父亲还在我身边，低头把行李箱拉链上那根翘起的线头塞回去。我催他回家，他说，等你进了站再走。',
    '先写可观察的动作与对话，不急于说明父爱。两次广播构成时间压力，拉链细节使不舍有了形状。',
    '以一次送别为背景写80—150字开篇，不直接使用感动、伟大、无私等评价词。',['有具体时间或地点','至少有一个能表现人物的动作','没有提前讲完全文道理']),
  LanguageLesson('lang-open-question','开篇训练','从真实矛盾入题','坚持与变通',
    '同一道题，我用原来的解法试了三遍。草稿纸已经翻到背面，答案还是不对。再试一遍，还是先看看哪里出了问题？',
    '问题来自前文的具体困境，而不是空泛设问；它自然引向方法与目标的区别。',
    '写一次努力却没有成效的经历，用一个能够引出中心论点的问题结束开头。',['问题确实源于前文','避免连续反问','没有预先宣布唯一答案']),
  LanguageLesson('lang-open-contrast','开篇训练','用前后差异引出变化','感恩',
    '小时候，我嫌祖母每次出门都要在门口站一会儿。后来搬到外地，有一天回家，楼道里没有人等我，我才想起那几分钟。',
    '对照同一习惯在两个时期的不同意义，给后文理解的变化留出空间。',
    '选一个曾经不理解、后来才理解的生活细节，写出两个时期的不同感受。',['对照对象一致','变化具体可见','不虚构必须发生的悲剧']),
  LanguageLesson('lang-open-argument','开篇训练','先界定争论的对象','理性判断',
    '独立思考并不意味着凡事与人相反。如果一个判断只因别人赞同就被我们否定，它仍然受别人的意见支配。',
    '先提出可讨论的区别，再解释为什么区别重要；不使用时代洪流之类的泛化铺垫。',
    '围绕勇敢与鲁莽的区别写一个议论性开篇，并给出判断依据。',['定义清楚','理由紧扣观点','避免只换词重复观点']),
  LanguageLesson('lang-end-echo','结尾训练','让开头的细节再次出现','成长',
    '临走前，我把那张划满红线的草稿纸折好，夹进本子里。这次没有擦掉错题，也没有给自己规定一个必须考到的名次。',
    '以原来的物件照应开头；动作改变体现态度变化，比直接说我成长了更有效。',
    '给一篇写考试失利的文章拟结尾，让开篇出现的物件在结尾获得新意义。',['与开头同一细节','变化可感','不增加无关事例']),
  LanguageLesson('lang-end-image','结尾训练','用景物收束情绪','离别',
    '汽车转过街角，站台终于看不见了。窗外的树一棵棵向后退，我把母亲塞进书包的橘子拿出来，慢慢剥开。',
    '景物运动与人物动作共同收束情绪，没有再解释橘子象征什么。',
    '写离开熟悉地方后的一个结尾，只用景物与动作表达心情。',['景物符合所在场景','动作有情感关联','不另起新的情节']),
  LanguageLesson('lang-end-action','结尾训练','将论点落到行动','责任担当',
    '明天值日表仍会贴在黑板旁。没有人提醒的时候，我也会记得把最后一扇窗关好。',
    '把宏大的责任主题落回可做到的小事，让结论具有行为上的内容。',
    '为责任主题拟写50—100字结尾，给出一个能落实的行动，不喊口号。',['行动具体','回应前文中心','不夸大行动意义']),
  LanguageLesson('lang-end-open','结尾训练','允许事情还没有圆满','遭遇挫折',
    '比赛的结果没有改变。我仍然会遗憾，只是今晚终于愿意把琴盒打开，从那一小节重新练起。',
    '保留遗憾与新的行动并存，使转折可信；不强行安排成功。',
    '写一个尚未取得成功的人如何重新开始，避免从此一切顺利。',['承认未解决的困难','写出实际下一步','情绪转变有依据']),
  LanguageLesson('lang-para-character','段落表达','动作比形容词更能写人','亲情',
    '祖父把老花镜往鼻梁上推了推，手指压着字典的页角。他认得那个字，却还是把解释念给我听，末了又问一句：你写在这里是什么意思？',
    '用两个连贯动作和一句提问表现耐心，不直接罗列慈祥、亲切等标签。',
    '写一个帮助你的人，用两个动作和一句对话表现特点。',['动作前后连贯','对话符合人物身份','不依靠形容词堆叠']),
  LanguageLesson('lang-para-scenery','段落表达','景物描写要有观察顺序','珍惜当下',
    '雨刚停，屋檐还在滴水。石阶低处积了一小汪水，倒映着半扇窗。走近时，一阵风把窗影吹散了。',
    '从听觉附近的雨滴到视线下移，再到变化，景物不是无关名词的排列。',
    '描写清晨校园或雨后街道，按实际观察顺序写100字。',['视角一致','有可观察的变化','不堆叠比喻']),
  LanguageLesson('lang-para-argument','段落表达','事例之后必须有分析','知行合一',
    '第一次用显微镜，我照着书上的步骤调节焦距，却怎么也看不清。老师让我先检查标本和光线，我才找到问题。实践的价值正在这里：它让我们发现，知道步骤与理解每一步的条件，并不是一回事。',
    '事例提供了具体困难、修正动作和结果；最后解释它为何支持观点，不只是重复事例。',
    '写一段学习技能的事例，补上一句解释该事例如何支持论点。',['事例有具体过程','分析指出因果联系','不从一例推出普遍必然']),
  LanguageLesson('lang-para-nuance','段落表达','给论点加上必要边界','坚持初心',
    '有些事情值得坚持，因为它关系到已经作出的承诺。但如果事实证明原先的判断有误，修改做法反而可能更忠于承诺。守信与承认错误并不矛盾。',
    '用条件句限定立论范围，承认反面情况后再解释两者关系，使观点更严密。',
    '围绕自信写一段论证，说明何时自信有益、何时需要听取意见。',['包含具体条件','承认合理反面','结论没有自相矛盾']),
  LanguageLesson('lang-poem-direct','诗词融入','直接引用后解释关键字','遭遇挫折',
    '陆游写道：“山重水复疑无路，柳暗花明又一村。”我喜欢那个疑字。它不是说困难终会消失，而是提醒人，眼前所见未必就是全部。',
    '保留原句和作者，从疑字建立论点联系；这是现代引申，不是成功的证明。',
    '围绕一次遇阻经历引用这两句诗，再用自己的话解释一个关键词。',['原文和出处准确','解释紧扣题意','不把可能写成必然'],poemId:'youshan'),
  LanguageLesson('lang-poem-allusion','诗词融入','化用诗意而非硬贴名句','知行合一',
    '有些路，只有亲自走过才知道坡有多陡。书上画出的山川给我们方向，脚下的泥土却让我们懂得路途的真实。',
    '借陆游躬行之意重新组织表达，不加引号，也不声称这段文字是陆游原话。',
    '化用纸上得来终觉浅的诗意，写一次亲身学习的经历，不直接抄诗句。',['能看出诗意关联','不把原创文字写成引文','不否定理论价值'],poemId:'dongye'),
  LanguageLesson('lang-poem-image','诗词融入','迁移一个诗歌意象','教育与成长',
    '老师没有替我把作文重新写一遍。他只在一处句子旁画了一条细线。后来每次落笔，我都会停下来想一想那条线的意思。原来有些影响如夜雨，声音很轻，日子久了才看见新绿。',
    '从春雨的滋养迁移到长期教育影响，前文具体事例使比喻成立。原诗并非专谈教育。',
    '从春雨或灯火选择一个意象，写一段关于帮助的文字，先写具体事实再写意象。',['事例先于比喻','意象与事实有联系','不错误归因给古人'],poemId:'chunyu'),
  LanguageLesson('lang-poem-context','诗词融入','保留诗句里的情绪层次','接纳不完美',
    '“人有悲欢离合，月有阴晴圆缺，此事古难全。”苏轼从中秋的离合写到人生难全。承认有些事情无法如愿，并不意味着不再想念，也不意味着放弃能够改变的事。',
    '先交代原词语境，再明确现代应用的边界，不把复杂感情压缩成一句乐观口号。',
    '用这句词谈一次遗憾，写清不能改变什么、还能做什么。',['原文准确','承认遗憾本身','区分接纳与放弃'],poemId:'shuidiao'),
  LanguageLesson('lang-imitate-detail','专项仿写','学习细节递进','亲情',
    '他先把椅子搬到窗边，又拿来一只靠垫，最后才问我冷不冷。那天我只说了一句腰疼，他却一直记着。',
    '学习动作递进和最后补充背景的组织方式，不复制人物、物件或句式。',
    '换成校园生活中的另一人物，用三个有联系的小动作表现关心。',['使用自己的场景','动作指向同一情感','最后一句提供新信息']),
  LanguageLesson('lang-imitate-turn','专项仿写','写出自然的认识转折','成长',
    '以前我以为跑得快就能赢。后来陪同桌慢慢练完一圈，我才发现，原来同一条跑道也可以用来等一个人。',
    '前后两种认识由具体经历连接，结尾不必抽象总结。',
    '以等待、倾听或合作为主题，写一个前后认识发生变化的短段。',['前后认识有区别','中间有触发事件','不是机械照抄句式']),
  LanguageLesson('lang-imitate-reason','专项仿写','从概念区别到具体例子','理性判断',
    '节省不是一味少花钱。如果为了省下一点材料而让整个实验无法完成，损失的反而更多。',
    '先界定容易混淆的概念，再用反例说明差别。',
    '围绕勇气与冲动、节俭与吝啬之一，写一个不同的具体例子。',['两个概念有清楚区别','反例能支撑区别','不以极端事件代替论证']),
  LanguageLesson('lang-imitate-rhythm','专项仿写','长短句交替','友情',
    '我们各自收拾书桌，把借来的书一本本还回去，把夹在课本里的纸条装进书包。铃声响了。谁也没有立刻起身。',
    '较长句交代过程，短句制造停顿，节奏服务于情境而非形式炫技。',
    '写一次告别或等待，使用自然的长短句变化。',['句子长度有变化','停顿有情境依据','不刻意碎句']),
  LanguageLesson('lang-revise-abstract','修改训练','把抽象名词改成清楚的话','成长',
    '碰壁以后，我们有时才发现，原先认定的目标并不适合自己。',
    '删除重复的名词化表达，保留条件与认识改变，不引入新事实。',
    '先自行修改原句，再比较示范。',['删掉重复意思','保留原来观点','读起来像自然中文'],before:'我们应当在遭遇挫折的过程中实现对自身目标认知的重新调整与进一步深化。'),
  LanguageLesson('lang-revise-slogan','修改训练','用具体内容代替口号','责任担当',
    '小组活动结束后，负责记录的人还要检查数据、整理表格，把遗漏的地方补上。任务完成不能只看活动是否结束。',
    '用普通任务说明责任的含义，替代无法支撑的宏大宣言。',
    '修改下面的口号式段落，增加一个你熟悉的真实情境。',['有具体任务','结论由情境引出','不虚构成就'],before:'责任是时代赋予青年的使命，我们要勇担重任、砥砺前行，让青春绽放无限光芒。'),
  LanguageLesson('lang-revise-ornament','修改训练','删掉无效修辞','珍惜当下',
    '窗外的天一点点亮了。我关掉手机，翻开昨天没读完的书。',
    '只保留时间变化与具体行动，让画面自己说话。',
    '把下面的句子改写成朴素而有画面的表达。',['保留晨光与读书情境','不堆砌比喻','动作清楚'],before:'在璀璨晨曦编织的金色华章里，我以逐梦者的姿态开启知识海洋的绚烂征途。'),
  LanguageLesson('lang-revise-citation','修改训练','修正生硬引用','坚持与变通',
    '山重水复疑无路，柳暗花明又一村。陆游笔下的行旅转折给我一个提醒：还看不到出路时，或许可以先检查自己选择的办法。',
    '把绝对结论改成有限的启示，补出诗意与立意之间的联系。',
    '修改下面的论述，不必保留原有结论；解释诗句能够支持什么。',['不许诺一定成功','保留诗句原文','有清楚迁移依据'],before:'山重水复疑无路，柳暗花明又一村。这告诉我们任何事只要坚持就一定能成功。',poemId:'youshan'),
  LanguageLesson('lang-read-rain','范文细读','从雨景进入等待','遭遇挫折','','开头以水痕的细微变化和同桌带来的名单消息交代时间与事件，先有景物与动作，再让读者逐渐了解主人公的失意。','写一段等待消息的真实经历，以一个可见的细节起笔，不照搬雨水、名单或同桌。',['有明确情境','动作推进事件','避免复写原场景'],essayId:'setback-narrative-01',paragraph:0),
  LanguageLesson('lang-read-mountain','范文细读','以山路照应全文','遭遇挫折','','结尾回到开篇的山弯和村庄，却不强求每个人都遇见同样的转机；以今日一步与下一程风景收束。','为一篇挫折主题文章写结尾，回应开篇意象，同时留有现实的余地。',['回应正文细节','承认现实限制','不突然升华'],essayId:'setback-argument-01'),
  LanguageLesson('lang-read-clock','范文细读','让声音代替解释','坚持初心','','结尾只写空走廊、钟面、树影和余音，剪辑结束后主人公摘下耳机。声音与最初的拍摄愿望照应，人物的变化由此前行动自然显出。','用前文出现过的声音或物件收束一篇叙事，不直接解释全文主旨。',['意象在前文出现','动作自然','不过度解释象征意义'],essayId:'principle-narrative-01'),
  LanguageLesson('lang-read-bamboo','范文细读','从可见之叶写不可见之根','坚持初心','','开篇由新叶、水珠、竹竿在风中的俯仰写到看不见的地下根须；可见与不可见的对照，为后文守护与生长的议论作铺垫。','观察熟悉的植物或器物，写出外部形态及其支撑条件，再引出与观察有关的观点。',['观察真实具体','观点源于所写对象','不强行赋予所有细节象征'],essayId:'principle-philosophy-01',paragraph:0),
  ...expandedLanguageLessons,
  ...expandedCloseReadings,
  ...secondLanguageLessonsA,
  ...secondLanguageLessonsB,
];

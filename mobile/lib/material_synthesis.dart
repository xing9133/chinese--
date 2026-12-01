part of 'material_library.dart';

// Multi-case paragraphs are separate teaching examples, not additional source cards.
class MaterialSynthesis {
  const MaterialSynthesis(this.id,this.title,this.topic,this.materialIds,this.paragraph,this.technique);
  final String id,title,topic,paragraph,technique;
  final List<String> materialIds;
}

const materialSyntheses=<MaterialSynthesis>[
  MaterialSynthesis('synth-heritage','让古老智慧走进新的时代','传承与创新',['wu-wen-jun-method','wang-xuan-typesetting','fan-jin-shi-dunhuang'],
    '传统的生命力，从来不只在岁月的久远，更在它能否与新的时代相遇。吴文俊从古代数学的算法思想中汲取智慧，以现代计算工具开拓研究方向；王选带领团队攻克汉字照排难题，让古老的文字走向数字出版；樊锦诗参与推动数字敦煌，使石窟艺术获得新的记录和展示方式。从数理之思到文字之美，从书页之间到千年洞窟，改变的是技术与表达，延续的是文化的根脉。守得住来处，走得向远方，方是传承与创新相遇的意义。',
    '三则事例使用“传统对象—新方法—新价值”的同构句式，结尾提炼共同联系；不将三项不同成果混为同一技术。'),
  MaterialSynthesis('synth-practice','让学问走出书斋','知行合一',['xu-xia-ke','su-shi-stonebell','hua-luo-geng-applied'],
    '读书可以知天地之广，行路方能察天地之实。徐霞客踏遍山水，将地理见闻留于游记；苏轼访石钟山，借实地观察追问前人的解释；华罗庚走进工厂矿山，把数学方法带到生产实践。从山川到洞壑，从古人的行旅到现代的车间，求知者始终面对着同一个朴素的问题：所知之理，能否在现实中得到检验？书本给我们方向，实践给我们见识，反思则让二者彼此成全。',
    '先用对偶提出观点，再按时代与场景排列事例；末句解释读书、实践与反思的关系。苏轼的解释仍有历史局限。'),
  MaterialSynthesis('synth-science','从细微之处走向真实','科学精神',['zhu-ke-zhen-phenology','tu-youyou','chen-jing-run-number'],
    '科学之美，既在敢于追问未知，也在耐心叩问已知。竺可桢从四时物候的记录中寻找变化的线索；屠呦呦和团队从古籍得到启发，在实验中调整研究方法；陈景润沿着数论的难题不断推进，以严密的证明取得新的成果。观察须细，求证须实，推理须严。真正的科学精神，不在于结论说得多么响亮，而在于它能否经得起事实与逻辑的检验。',
    '以观察、实验、推理三种不同求知方式形成有内容的排比；不暗示陈景润已证明全部猜想。'),
  MaterialSynthesis('synth-labor','平凡岗位也能承载不凡价值','劳动与价值',['xu-zhen-chao-port','li-yun-he-restoration','li-bao-guo-agriculture'],
    '劳动的价值，不应只由岗位是否耀眼来衡量。港口之上，许振超与同事探索设备改进，让经验生长为技术；敦煌洞窟，李云鹤钻研壁画修复工艺，让岁月留下的色彩得到守护；太行山间，李保国把农业知识带向生产现场，让研究回应土地上的需要。一处岗位，一门技艺，一份责任，背后都是对具体问题的认真作答。平凡并非平庸，能把手中的事做深、做细、做实，便有自己的分量。',
    '地点领起三个分句，工作与价值一一对应，避免只罗列荣誉和职业名称。'),
  MaterialSynthesis('synth-duty','担当落在他人的真实需要上','责任担当',['zhang-gui-mei-school','gu-fang-zhou-vaccine','saihanba-forest'],
    '责任的分量，最终要在人的生活中看见。张桂梅与学校建设者努力拓宽女孩的求学之路；顾方舟与同事长期推进疫苗研究，为公共卫生事业尽力；塞罕坝几代建设者接续造林，改善当地生态。让求知者有学可上，让需要预防服务的人有机会获得帮助，让后来的生活拥有更好的生态条件——不同的岗位，回应的是不同的公共需要。担当不止于心中有愿，更在手中有事、行动有恒。',
    '三例各对应教育、卫生、生态，不将公共成果归于单人，也不以牺牲作为唯一的担当尺度。'),
  MaterialSynthesis('synth-exchange','文明因相知而更加辽阔','开放与交流',['zhang-qian-exchange','ji-xian-lin-translation','qian-zhong-shu-dialogue'],
    '文明的相遇，未必总在同一条道路上。张骞走向西域，为不同地域之间的联系开拓空间；季羡林译介印度史诗，让遥远的文学作品进入中文读者的视野；钱钟书在《管锥编》中参照中外著述，使不同传统中的思想彼此映照。脚步可以跨越山河，文字可以沟通语言，思想可以穿行于不同文化之间。珍重自己的来处，也愿意理解别人的世界，开放才有宽广而深厚的底蕴。',
    '三例从交通交往、文学翻译到思想比较，末段排比归纳不同层次；不抹平文明差异。'),
  MaterialSynthesis('synth-persistence','长路有尽，一志可相传','坚持初心',['sima-qian','nan-ren-dong-fast','saihanba-forest'],
    '岁月漫长，许多真正值得做的事并不能在一朝一夕之间完成。司马迁在处境改变后仍继续著述，使往昔进入《史记》的篇章；南仁东长期参与推动FAST工程，让仰望星空的科学愿景逐步走向现实；塞罕坝建设者一代代接过造林与管护的任务，让林木在岁月中渐渐生长。有人以笔记历史，有人以工程探苍穹，有人以双手护山河。不同的道路上，愿意持续为所珍视之事尽力的心意，却有相通之处。',
    '以事业需要时间为共同论点，用不同意象形成排比；不将苦难或损害健康写成成功的必要条件。'),
];

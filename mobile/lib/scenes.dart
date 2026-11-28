// Curated public-domain classical excerpts. Topic associations are editorial,
// not claims about the original author's intentions. No AI-generated poems.
class ClassicExcerpt {
  const ClassicExcerpt(this.dynasty,this.author,this.title,this.quote);
  final String dynasty,author,title,quote;
}
const classics=<String,ClassicExcerpt>{
  'dingfengbo':ClassicExcerpt('宋','苏轼','定风波','回首向来萧瑟处，归去，也无风雨也无晴。'),
  'zhushi':ClassicExcerpt('清','郑燮','竹石','千磨万击还坚劲，任尔东西南北风。'),
  'xinglu':ClassicExcerpt('唐','李白','行路难·其一','长风破浪会有时，直挂云帆济沧海。'),
  'choutian':ClassicExcerpt('唐','刘禹锡','酬乐天扬州初逢席上见赠','沉舟侧畔千帆过，病树前头万木春。'),
  'yintao':ClassicExcerpt('晋','陶渊明','饮酒·其五','采菊东篱下，悠然见南山。'),
  'wangyue':ClassicExcerpt('唐','杜甫','望岳','会当凌绝顶，一览众山小。'),
  'linjiang':ClassicExcerpt('宋','苏轼','临江仙·送钱穆父','人生如逆旅，我亦是行人。'),
  'shuidiao':ClassicExcerpt('宋','苏轼','水调歌头·明月几时有','人有悲欢离合，月有阴晴圆缺，此事古难全。'),
  'shuidiao2':ClassicExcerpt('宋','苏轼','水调歌头·明月几时有','但愿人长久，千里共婵娟。'),
  'wangan':ClassicExcerpt('宋','王安石','登飞来峰','不畏浮云遮望眼，自缘身在最高层。'),
  'youshan':ClassicExcerpt('宋','陆游','游山西村','山重水复疑无路，柳暗花明又一村。'),
  'zhuliguan':ClassicExcerpt('唐','王维','竹里馆','独坐幽篁里，弹琴复长啸。'),
  'shanju':ClassicExcerpt('唐','王维','山居秋暝','明月松间照，清泉石上流。'),
  'zhongnan':ClassicExcerpt('唐','王维','终南别业','行到水穷处，坐看云起时。'),
  'wuyi':ClassicExcerpt('唐','刘禹锡','乌衣巷','旧时王谢堂前燕，飞入寻常百姓家。'),
  'jinse':ClassicExcerpt('唐','李商隐','锦瑟','此情可待成追忆？只是当时已惘然。'),
  'quanyin':ClassicExcerpt('唐','李白','将进酒','天生我材必有用，千金散尽还复来。'),
  'jinjiu':ClassicExcerpt('唐','李白','将进酒','人生得意须尽欢，莫使金樽空对月。'),
  'guicui':ClassicExcerpt('汉','曹操','龟虽寿','老骥伏枥，志在千里。烈士暮年，壮心不已。'),
  'chusai':ClassicExcerpt('唐','王昌龄','出塞·其一','但使龙城飞将在，不教胡马度阴山。'),
  'shushi':ClassicExcerpt('宋','陆游','书愤','出师一表真名世，千载谁堪伯仲间。'),
  'pozh':ClassicExcerpt('宋','辛弃疾','破阵子·为陈同甫赋壮词以寄之','了却君王天下事，赢得生前身后名。可怜白发生！'),
  'duan':ClassicExcerpt('汉','曹操','短歌行','对酒当歌，人生几何！譬如朝露，去日苦多。'),
  'dongye':ClassicExcerpt('宋','陆游','冬夜读书示子聿','纸上得来终觉浅，绝知此事要躬行。'),
  'guanshu':ClassicExcerpt('宋','朱熹','观书有感·其一','问渠那得清如许？为有源头活水来。'),
  'chudong':ClassicExcerpt('唐','杜荀鹤','小松','时人不识凌云木，直待凌云始道高。'),
  'xiaosi':ClassicExcerpt('唐','李白','静夜思','举头望明月，低头思故乡。'),
  'yousong':ClassicExcerpt('唐','孟郊','游子吟','谁言寸草心，报得三春晖。'),
  'yueye':ClassicExcerpt('唐','杜甫','月夜','遥怜小儿女，未解忆长安。'),
  'jiuyue':ClassicExcerpt('唐','王维','九月九日忆山东兄弟','独在异乡为异客，每逢佳节倍思亲。'),
  'huanxiang':ClassicExcerpt('唐','贺知章','回乡偶书·其一','少小离家老大回，乡音无改鬓毛衰。'),
  'chunwang':ClassicExcerpt('唐','杜甫','春望','国破山河在，城春草木深。'),
  'shi':ClassicExcerpt('宋','陆游','示儿','王师北定中原日，家祭无忘告乃翁。'),
  'jiangcheng':ClassicExcerpt('宋','苏轼','江城子·乙卯正月二十日夜记梦','十年生死两茫茫。不思量，自难忘。'),
  'zhiyou':ClassicExcerpt('唐','王勃','送杜少府之任蜀州','海内存知己，天涯若比邻。'),
  'wanglun':ClassicExcerpt('唐','李白','赠汪伦','桃花潭水深千尺，不及汪伦送我情。'),
  'gaoshi':ClassicExcerpt('唐','高适','别董大·其一','莫愁前路无知己，天下谁人不识君。'),
  'weicheng':ClassicExcerpt('唐','王维','送元二使安西','劝君更尽一杯酒，西出阳关无故人。'),
  'xiangsi':ClassicExcerpt('唐','王维','相思','愿君多采撷，此物最相思。'),
  'queqiao':ClassicExcerpt('宋','秦观','鹊桥仙·纤云弄巧','两情若是久长时，又岂在朝朝暮暮。'),
  'qingsong':ClassicExcerpt('宋','柳永','蝶恋花·伫倚危楼风细细','衣带渐宽终不悔，为伊消得人憔悴。'),
  'qingyu':ClassicExcerpt('宋','辛弃疾','青玉案·元夕','众里寻他千百度。蓦然回首，那人却在，灯火阑珊处。'),
  'yuexiang':ClassicExcerpt('唐','李商隐','夜雨寄北','何当共剪西窗烛，却话巴山夜雨时。'),
  'chunxiao':ClassicExcerpt('唐','孟浩然','春晓','春眠不觉晓，处处闻啼鸟。'),
  'xiaohe':ClassicExcerpt('宋','杨万里','小池','小荷才露尖尖角，早有蜻蜓立上头。'),
  'shanhang':ClassicExcerpt('唐','杜牧','山行','停车坐爱枫林晚，霜叶红于二月花。'),
  'jiangxue':ClassicExcerpt('唐','柳宗元','江雪','孤舟蓑笠翁，独钓寒江雪。'),
  'leyou':ClassicExcerpt('唐','李商隐','登乐游原','夕阳无限好，只是近黄昏。'),
  'huanghelou':ClassicExcerpt('唐','崔颢','黄鹤楼','日暮乡关何处是？烟波江上使人愁。'),
  'wanglush':ClassicExcerpt('唐','李白','望庐山瀑布','飞流直下三千尺，疑是银河落九天。'),
  'chunyu':ClassicExcerpt('唐','杜甫','春夜喜雨','随风潜入夜，润物细无声。'),
  'tianmen':ClassicExcerpt('唐','李白','望天门山','两岸青山相对出，孤帆一片日边来。'),
  'guoguren':ClassicExcerpt('唐','孟浩然','过故人庄','开轩面场圃，把酒话桑麻。'),
  'wangjiang':ClassicExcerpt('宋','苏轼','望江南·超然台作','休对故人思故国，且将新火试新茶。诗酒趁年华。'),
  'wenjun':ClassicExcerpt('唐','白居易','问刘十九','晚来天欲雪，能饮一杯无？'),
  'zaofa':ClassicExcerpt('唐','李白','早发白帝城','两岸猿声啼不住，轻舟已过万重山。'),
  'wen':ClassicExcerpt('唐','杜甫','闻官军收河南河北','白日放歌须纵酒，青春作伴好还乡。'),
  'shengsheng':ClassicExcerpt('宋','李清照','声声慢·寻寻觅觅','寻寻觅觅，冷冷清清，凄凄惨惨戚戚。'),
  'chou':ClassicExcerpt('五代','李煜','虞美人·春花秋月何时了','问君能有几多愁？恰似一江春水向东流。'),
  'yuandan':ClassicExcerpt('宋','王安石','元日','爆竹声中一岁除，春风送暖入屠苏。'),
  'qingming':ClassicExcerpt('唐','杜牧','清明','清明时节雨纷纷，路上行人欲断魂。'),
  'duanwu':ClassicExcerpt('唐','文秀','端午','节分端午自谁言，万古传闻为屈原。'),
  'daibei':ClassicExcerpt('唐','刘希夷','代悲白头翁','年年岁岁花相似，岁岁年年人不同。'),
  'dengguan':ClassicExcerpt('唐','王之涣','登鹳雀楼','欲穷千里目，更上一层楼。'),
  'qingshan':ClassicExcerpt('唐','李白','山中问答','桃花流水窅然去，别有天地非人间。'),
  'bailu':ClassicExcerpt('唐','杜甫','月夜忆舍弟','露从今夜白，月是故乡明。'),
  'dian':ClassicExcerpt('宋','王安石','梅花','墙角数枝梅，凌寒独自开。'),
  'jueju':ClassicExcerpt('宋','李清照','夏日绝句','生当作人杰，死亦为鬼雄。'),
  'shihu':ClassicExcerpt('宋','范成大','四时田园杂兴·其三十一','童孙未解供耕织，也傍桑阴学种瓜。'),
  'qiuci':ClassicExcerpt('唐','刘禹锡','秋词·其一','自古逢秋悲寂寥，我言秋日胜春朝。'),
  'guo':ClassicExcerpt('宋','文天祥','过零丁洋','人生自古谁无死？留取丹心照汗青。'),
  'yuxing':ClassicExcerpt('唐','李白','侠客行','事了拂衣去，深藏身与名。'),
  'shan':ClassicExcerpt('唐','李白','独坐敬亭山','相看两不厌，只有敬亭山。'),
  'youzi':ClassicExcerpt('唐','王昌龄','芙蓉楼送辛渐','洛阳亲友如相问，一片冰心在玉壶。'),
  'yuan':ClassicExcerpt('宋','苏轼','题西林壁','不识庐山真面目，只缘身在此山中。'),
  'hui':ClassicExcerpt('唐','李商隐','无题·相见时难别亦难','春蚕到死丝方尽，蜡炬成灰泪始干。'),
  'qian':ClassicExcerpt('唐','白居易','赋得古原草送别','野火烧不尽，春风吹又生。'),
};
class Scene {
  const Scene(this.name,this.ids);
  final String name;
  final List<String> ids;
}
class SceneGroup {
  const SceneGroup(this.name,this.scenes);
  final String name;
  final List<Scene> scenes;
}
const sceneGroups=<SceneGroup>[
  SceneGroup('人生哲理',[
    Scene('人生如梦',['linjiang','duan']),Scene('岁月流逝',['daibei','duan']),Scene('世事无常',['wuyi','shuidiao']),Scene('得失随缘',['dingfengbo','zhongnan']),Scene('知足常乐',['yintao','guoguren']),Scene('人生选择',['zhongnan','dengguan']),Scene('珍惜当下',['jinjiu','wangjiang']),Scene('看淡名利',['yintao','yuxing']),Scene('人生遗憾',['jinse','pozh']),Scene('生命感悟',['linjiang','guicui']),
  ]),
  SceneGroup('逆境成长',[
    Scene('遭遇挫折',['youshan','choutian']),Scene('受到委屈',['dingfengbo','youzi']),Scene('不被理解',['chudong','quanyin']),Scene('逆境自勉',['zhushi','xinglu']),Scene('重新出发',['choutian','qian']),Scene('坚持初心',['zhushi','youzi']),Scene('等待时机',['xinglu','chudong']),Scene('突破困境',['youshan','zaofa']),Scene('坚定信念',['zhushi','wangan']),Scene('历经磨难',['zhushi','dian']),
  ]),
  SceneGroup('处世智慧',[
    Scene('豁达洒脱',['dingfengbo','wangjiang']),Scene('淡泊名利',['yintao','yuxing']),Scene('独善其身',['youzi','dian']),Scene('保持清醒',['yuan','wangan']),Scene('不争不抢',['yintao','zhongnan']),Scene('宽容待人',['shuidiao','dingfengbo']),Scene('宠辱不惊',['dingfengbo','youzi']),Scene('顺其自然',['zhongnan','yintao']),Scene('远离纷扰',['zhuliguan','qingshan']),Scene('保持本心',['youzi','zhushi']),
  ]),
  SceneGroup('工作事业',[
    Scene('怀才不遇',['chudong','quanyin']),Scene('仕途不顺',['xinglu','dingfengbo']),Scene('壮志未酬',['pozh','shushi']),Scene('积极进取',['wangyue','dengguan']),Scene('勤奋学习',['dongye','guanshu']),Scene('实现抱负',['wangyue','xinglu']),Scene('事业有成',['wen','zaofa']),Scene('责任担当',['guo','shi']),Scene('时不我待',['duan','daibei']),Scene('功成身退',['yuxing','yintao']),
  ]),
  SceneGroup('情感关系',[
    Scene('爱情',['queqiao','qingsong']),Scene('相思',['xiangsi','yuexiang']),Scene('初见',['qingyu']),Scene('久别重逢',['yuexiang','wenjun']),Scene('离别',['weicheng','gaoshi']),Scene('不舍',['weicheng','wanglun']),Scene('友情',['wanglun','zhiyou']),Scene('知己',['zhiyou','gaoshi']),Scene('孤独',['jiangxue','shan']),Scene('遗憾',['jinse','shuidiao']),
  ]),
  SceneGroup('家庭亲情',[
    Scene('思念父母',['yousong','jiuyue']),Scene('思念子女',['yueye']),Scene('思念故乡',['xiaosi','bailu']),Scene('异乡生活',['jiuyue','huanghelou']),Scene('归家',['huanxiang','wen']),Scene('感恩',['yousong','hui']),Scene('家国情怀',['shi','guo','chunwang']),Scene('亲友团聚',['guoguren','wenjun']),Scene('珍惜亲人',['shuidiao2','yousong']),Scene('怀念故人',['jiangcheng','jinse']),
  ]),
  SceneGroup('生活闲趣',[
    Scene('饮酒',['jinjiu','wenjun']),Scene('品茶',['wangjiang']),Scene('读书',['dongye','guanshu']),Scene('独处',['zhuliguan','shan']),Scene('闲居',['yintao','zhongnan']),Scene('田园生活',['guoguren','shihu']),Scene('旅行',['tianmen','zaofa']),Scene('夜晚',['shanju','zhuliguan']),Scene('清晨',['chunxiao','xiaohe']),Scene('享受自然',['shanju','qingshan']),
  ]),
  SceneGroup('四季风景',[
    Scene('春日',['chunxiao','chunyu']),Scene('夏日',['xiaohe']),Scene('秋日',['shanhang','qiuci']),Scene('冬日',['jiangxue','dian']),Scene('落日',['leyou']),Scene('明月',['shanju','shuidiao2']),Scene('山川',['wangyue','wanglush']),Scene('江河',['tianmen','zaofa']),Scene('雨景',['chunyu','yuexiang']),Scene('雪景',['jiangxue','wenjun']),
  ]),
  SceneGroup('情绪心境',[
    Scene('开心',['wen','jinjiu']),Scene('忧愁',['chou','shengsheng']),Scene('思念',['xiaosi','xiangsi']),Scene('迷茫',['yuan','youshan']),Scene('释然',['dingfengbo','zhongnan']),Scene('平静',['yintao','shanju']),Scene('豪迈',['xinglu','jueju']),Scene('感伤',['jinse','leyou']),Scene('期待',['xinglu','yuexiang']),Scene('寂寞',['jiangxue','shan']),
  ]),
  SceneGroup('时间节日',[
    Scene('春节',['yuandan']),Scene('元宵',['qingyu']),Scene('清明',['qingming']),Scene('端午',['duanwu']),Scene('七夕',['queqiao']),Scene('中秋',['shuidiao2','shuidiao']),Scene('重阳',['jiuyue']),Scene('新年展望',['yuandan','dengguan']),Scene('生日感悟',['guicui','daibei']),Scene('岁末回顾',['daibei','linjiang']),
  ]),
];

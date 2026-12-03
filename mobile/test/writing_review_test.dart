import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:poetry_atlas/writing_drafts.dart';
import 'package:poetry_atlas/writing_review.dart';
import 'package:poetry_atlas/backup.dart';

void main(){
  const body='坚持不是拒绝改变。\n\n有时需要换一种方法。';
  Map<String,Object?> report()=>{'scores':{'topic':10,'argument':8,'structure':9,'language':8,'integration':9},'summary':'总评','strength':'优点','priority':'训练','issues':[
    {'paragraph':1,'category':'语言拗口','evidence':'坚持不是拒绝改变','reason':'原因','suggestion':'建议','revision':'坚持并不等于拒绝改变。'},
  ]};
  test('paragraph indexing and source-bound feedback',(){
    expect(essayParagraphs(body).length,2);
    final checked=validateEssayReview(report(),body,hasPrompt:true);
    expect((checked['issues'] as List).length,1);
    final wrong=report();
    (wrong['issues'] as List).first['paragraph']=2;
    expect(()=>validateEssayReview(wrong,body,hasPrompt:true),throwsFormatException);
  });
  test('no prompt means no topic score; invalid scores rejected',(){
    final checked=validateEssayReview(report(),body,hasPrompt:false);
    expect((checked['scores'] as Map).containsKey('topic'),isFalse);
    final wrong=report();
    (wrong['scores'] as Map)['language']=13;
    expect(()=>validateEssayReview(wrong,body,hasPrompt:true),throwsFormatException);
  });
  test('quotes match local original, not invented text',(){
    final checks=checkEssayQuotes('“山重水复疑无路，柳暗花明又一村。” “不存在的量子诗句。”');
    expect(checks.first.matches.any((p)=>p.author=='陆游'&&p.title=='游山西村'),isTrue);
    expect(checks.last.matches,isEmpty);
  });
  test('plan snapshot identity, validation and legacy backup compatibility',(){
    const draft='0123456789abcdef0123456789abcdef',title='测试',prompt='坚持与变通',time='2026-01-01T00:00:00.000Z',plan='中心论点：目标与方法应区分';
    final oldId=revisionId(draft,title,prompt,body,time);
    final row=<String,Object?>{'id':oldId,'draft_id':draft,'title':title,'prompt':prompt,'body':body,'created_at':time,'review':'','review_model':''};
    expect(validateRevision(row)['plan'],'');
    expect(revisionId(draft,title,prompt,body,time,plan:''),oldId);
    final revised={...row,'id':revisionId(draft,title,prompt,body,time,plan:plan),'plan':plan};
    expect(revised['id'],isNot(oldId));
    expect(validateRevision(revised)['plan'],plan);
    expect(()=>validateRevision({...revised,'plan':'其他提纲'}),throwsFormatException);
    expect(()=>validateRevision({...revised,'plan':List.filled(maxWritingPlanLength+1,'字').join()}),throwsFormatException);
    final backup=<String,Object?>{'format':'poetryatlas-personal','version':1,for(final t in backupColumns.keys)t:[]};
    backup['writing_revisions']=[row,revised];
    final restored=parsePersonal(utf8.encode(jsonEncode(backup)))['writing_revisions']!;
    expect(restored.map((r)=>r['plan']).toList(),['',plan]);
  });
  test('revision identity binds title prompt body timestamp',(){
    const draft='0123456789abcdef0123456789abcdef',title='测试',prompt='坚持与变通',time='2026-01-01T00:00:00.000Z';
    final row=<String,Object?>{'id':revisionId(draft,title,prompt,body,time),'draft_id':draft,'title':title,'prompt':prompt,'body':body,'created_at':time,'review':jsonEncode(report()),'review_model':'test'};
    expect(validateRevision(row)['id'],row['id']);
    expect(()=>validateRevision({...row,'body':'已篡改'}),throwsFormatException);
    final backup=<String,Object?>{'format':'poetryatlas-personal','version':1,for(final t in backupColumns.keys)t:[]};
    backup['writing_revisions']=[row];
    expect(parsePersonal(utf8.encode(jsonEncode(backup)))['writing_revisions']!.length,1);
    backup.remove('writing_revisions');
    expect(parsePersonal(utf8.encode(jsonEncode(backup)))['writing_revisions'],isEmpty);
  });
}

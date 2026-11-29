import json
import sqlite3
import unittest
from pathlib import Path
from poetryatlas.preset import build, preset_score, context_candidates, choose_priority
from poetryatlas.storage import fingerprint

class PresetTests(unittest.TestCase):
    def test_title_corroboration_keeps_original_match_requirement(self):
        quote='长夜读书心未休，寒灯照影。'
        self.assertEqual(preset_score(quote,'无题',['读书']),64)
        self.assertEqual(preset_score(quote,'夜读书',['读书']),68)
        self.assertEqual(preset_score('春风又绿江南岸。','夜读书',['读书']),0)
        self.assertEqual(preset_score('□□读书。','夜读书',['读书']),0)

    def test_context_requires_independent_adjacent_terms_and_exact_source(self):
        body='夜深独坐。\n寒灯照影。\n窗前风雨。'
        rows=list(context_candidates(body,'无题',['独坐','寒灯']))
        self.assertEqual(len(rows),1)
        score,quote=rows[0]
        self.assertIn(quote,body)
        self.assertGreaterEqual(score,65)
        self.assertEqual(list(context_candidates(body,'无题',['独坐'])),[])
        self.assertEqual(list(context_candidates('寒灯独坐。寒灯未灭。','无题',['寒灯'])),[])
        self.assertEqual(list(context_candidates('寒灯照影。春风入户。独坐无言。','无题',['独坐','寒灯'])),[])
        self.assertEqual(list(context_candidates('□□独坐。寒灯照影。','无题',['独坐','寒灯'])),[])

    def test_priority_is_globally_distinct_balanced_and_not_new_content(self):
        originals={"a":{"author":"甲","content":"长夜读书心未休，寒灯照影。"},"b":{"author":"乙","content":"春日登山望远，清风入怀。"},"c":{"author":"丙","content":"长夜读书心未休，寒灯照影。"}}
        rows=[{"topic":"甲题","source_id":"a","quote":originals["a"]["content"],"score":80},{"topic":"乙题","source_id":"c","quote":originals["c"]["content"],"score":80},{"topic":"乙题","source_id":"b","quote":originals["b"]["content"],"score":75}]
        keys,counts=choose_priority(rows,originals,{},target=10)
        self.assertEqual(len(keys),2)
        self.assertEqual(counts,{"甲题":1,"乙题":1})
        keys,_=choose_priority(rows,originals,{"old":{"quote":originals["a"]["content"]}})
        self.assertEqual(keys,{("乙题","b")})
        self.assertNotIn("priority",rows[0])

    def test_rules_are_in_sync(self):
        root=Path(__file__).resolve().parent.parent
        a=json.loads((root/'mobile/assets/scene_rules.json').read_text(encoding='utf-8'))
        b=json.loads((root/'poetryatlas/scene_rules.json').read_text(encoding='utf-8'))
        self.assertEqual(a,b)
        self.assertEqual(len(a),150)
        self.assertIn('众口铄金',a['面对流言'])

    def test_source_verification_and_coverage(self):
        root=Path(__file__).resolve().parent.parent
        db=sqlite3.connect(':memory:')
        try:
            db.executescript("""
              CREATE TABLE poems_zh_hans(id INTEGER PRIMARY KEY,title TEXT,content TEXT,anthology INTEGER,author_id INTEGER,dynasty_id INTEGER);
              CREATE TABLE authors_zh_hans(id INTEGER PRIMARY KEY,name TEXT);
              CREATE TABLE dynasties_zh_hans(id INTEGER PRIMARY KEY,name TEXT);
              INSERT INTO authors_zh_hans VALUES(1,'测试作者');
              INSERT INTO dynasties_zh_hans VALUES(1,'测试朝代');
            """)
            # Synthetic fixture exclusively for tests, never shipped in a preset.
            body=['浮生若梦，浮世如寄，南柯梦觉。']
            db.execute('INSERT INTO poems_zh_hans VALUES(1,?,?,1,1,1)',('测试诗名',json.dumps(body,ensure_ascii=False)))
            result=build(db,root,limit=50,threshold=65)
            self.assertEqual(len(result['coverage']),150)
            self.assertEqual(result['mode'],'automatic_unreviewed')
            self.assertTrue(result['records'])
            sources={r['id']:r for r in result['originals']}
            for record in result['records']:
                source=sources[record['source_id']]
                self.assertIn(record['quote'],source['content'])
                self.assertEqual(source['id'],fingerprint(source))
            for count in result['coverage'].values():
                self.assertEqual(count['total'],count['existing']+count['added'])
                self.assertLessEqual(count['total'],max(50,count['existing']))
        finally:
            db.close()

if __name__=='__main__':
    unittest.main()

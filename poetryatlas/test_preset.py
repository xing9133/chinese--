import json
import sqlite3
import unittest
from pathlib import Path
from .preset import build
from .storage import fingerprint

class PresetTests(unittest.TestCase):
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

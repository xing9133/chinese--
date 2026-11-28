import sqlite3
import unittest
from pathlib import Path
from poetryatlas.featured import baseline,compile_pack

class FeaturedTests(unittest.TestCase):
    def setUp(self):
        self.db=sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.execute("CREATE TABLE source(id TEXT PRIMARY KEY,dynasty TEXT,author TEXT,title TEXT,content TEXT)")
        self.db.execute("INSERT INTO source VALUES(?,?,?,?,?)",("p1","唐","李白","静夜思","床前明月光，疑是地上霜。举头望明月，低头思故乡。"))
        self.row=dict(source_id="p1",dynasty="唐",author="李白",title="静夜思",quote="举头望明月，低头思故乡。",topic="思念故乡",approved=True)
        self.topics={"思念故乡":set(),"明月":set()}
    def test_requires_approval_and_deduplicates(self):
        pack,originals,links=compile_pack(self.db,[dict(self.row,approved=False),dict(self.row,approved=1)],{},self.topics,"test")
        self.assertEqual(links,set())
        pack,originals,links=compile_pack(self.db,[self.row,self.row,dict(self.row,topic="明月")],{},self.topics,"test")
        self.assertEqual(len(pack["records"]),1)
        self.assertEqual(len(links),2)
        self.assertEqual(len(originals),1)
    def test_reuses_existing_identifier(self):
        known={"old":dict(self.row,quote="举头望明月 低头思故乡")}
        pack,_,_=compile_pack(self.db,[self.row],known,self.topics,"test")
        self.assertEqual(pack["records"],[])
        self.assertEqual(pack["links"],[dict(id="old",topics=["思念故乡"])])
    def test_rejects_invalid_source(self):
        for row in [dict(self.row,quote="虚构文本"),dict(self.row,topic="未知主题"),dict(self.row,author="其他")]:
            with self.assertRaises(ValueError): compile_pack(self.db,[row],{},self.topics,"test")
    def test_bundled_catalog(self):
        records,topics=baseline(Path(__file__).resolve().parent.parent)
        self.assertEqual(len(records),367)
        self.assertEqual(len(topics),150)

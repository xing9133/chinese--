import sqlite3
import unittest
from poetryatlas.curate import candidates,build_pack

class CurateTests(unittest.TestCase):
    def test_review_gate(self):
        db=sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("CREATE TABLE source(id TEXT,dynasty TEXT,author TEXT,title TEXT,content TEXT)")
        db.execute("INSERT INTO source VALUES(?,?,?,?,?)",("p1","唐","李白","静夜思","床前明月光，疑是地上霜。举头望明月，低头思故乡。"))
        rows=candidates(db,{"思念故乡":["故乡"]},5)
        self.assertEqual(len(rows),1)
        self.assertFalse(rows[0]["approved"])
        self.assertEqual(build_pack(db,rows,"test")["records"],[])
        rows[0]["approved"]=True
        pack=build_pack(db,rows,"test")
        self.assertEqual(pack["records"][0]["quote"],"举头望明月，低头思故乡。")
        rows[0]["quote"]="虚构的诗句"
        with self.assertRaises(ValueError):build_pack(db,rows,"test")

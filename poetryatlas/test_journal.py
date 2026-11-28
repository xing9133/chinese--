import unittest
from poetryatlas.storage import connect, import_poems, pending
from poetryatlas.collection import add
from poetryatlas.journal import save_entry, delete_entry, entries, profile, recommendations

class JournalTests(unittest.TestCase):
    def setUp(self):
        self.db=connect(":memory:")
        self.addCleanup(self.db.close)
        import_poems(self.db,[
            dict(title="静夜思",author="李白",dynasty="唐",content="举头望明月，低头思故乡。"),
            dict(title="望庐山瀑布",author="李白",dynasty="唐",content="飞流直下三千尺，疑是银河落九天。"),
            dict(title="江雪",author="柳宗元",dynasty="唐",content="孤舟蓑笠翁，独钓寒江雪。")])
        self.ident=next(r["id"] for r in pending(self.db,10) if r["title"]=="静夜思")
    def test_journal_lifecycle(self):
        ident=save_entry(self.db,"2026-11-28","旅途","想家",self.ident,"低头思故乡")
        self.assertEqual(entries(self.db)[0]["poem_title"],"静夜思")
        save_entry(self.db,"2026-11-29","归家","更新",self.ident,"举头望明月",ident)
        self.assertEqual(entries(self.db)[0]["title"],"归家")
        delete_entry(self.db,ident)
        self.assertEqual(entries(self.db),[])
        self.assertEqual(len(pending(self.db,10)),3)
    def test_validation(self):
        for day,quote in [("2026-02-30","低头思故乡"),("2026-11-28","虚构的诗句")]:
            with self.assertRaises(ValueError):
                save_entry(self.db,day,"标题","正文",self.ident,quote)
        self.assertEqual(entries(self.db),[])
    def test_profile_and_recommendations(self):
        self.assertEqual(recommendations(self.db),[])
        add(self.db,self.ident,category="思乡")
        save_entry(self.db,"2026-11-28","日记","私人正文")
        p=profile(self.db)
        self.assertEqual(p["authors"],[("李白",1)])
        self.assertEqual(p["categories"],[("思乡",1)])
        self.assertEqual(p["journal_count"],1)
        self.assertNotIn("私人正文",str(p))
        self.assertEqual([r["title"] for r in recommendations(self.db)],["望庐山瀑布"])

if __name__=="__main__": unittest.main()

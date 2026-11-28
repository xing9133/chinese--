import unittest
from poetryatlas.storage import connect, import_poems, pending
from poetryatlas.search import rebuild, search
from poetryatlas.appreciation import appreciate

class AppreciationTests(unittest.TestCase):
    def setUp(self):
        self.db=connect(":memory:")
        self.addCleanup(self.db.close)
        import_poems(self.db,[dict(title="静夜思",author="李白",dynasty="唐",content="举头望明月，低头思故乡。")])
        self.ident=pending(self.db,1)[0]["id"]
        rebuild(self.db)
        self.provider=("https://example.invalid/v1","fixture","unused")
        self.calls=0
    def fake(self,provider,row):
        self.calls+=1
        return dict(id=row["id"],translation="望月思乡",summary="乡愁",emotions=["思念"],themes=["思乡"],scenes=["异地工作"],imagery=["明月"],modern_examples=["出差想家"],quotes=["低头思故乡"],background="背景不确定",appreciation="借月抒情",techniques="借景抒情",life_insight="珍惜亲情",uncertainties="具体创作时间待核实"),{"prompt_tokens":100,"completion_tokens":200}
    def test_cache_and_index(self):
        self.assertEqual(appreciate(self.db,self.ident,call=self.fake)["status"],"confirmation_required")
        self.assertEqual(self.calls,0)
        result=appreciate(self.db,self.ident,True,provider=self.provider,call=self.fake)
        self.assertEqual(result["status"],"generated")
        self.assertEqual(result["request_usage"]["completion_tokens"],200)
        self.assertEqual(search(self.db,"出差想家")[0]["id"],self.ident)
        self.assertEqual(appreciate(self.db,self.ident,True,provider=self.provider,call=self.fake)["status"],"cache_hit")
        self.assertEqual(self.calls,1)
        self.assertEqual(pending(self.db,10),[])
    def test_refresh_keeps_approved_and_history(self):
        appreciate(self.db,self.ident,True,provider=self.provider,call=self.fake)
        with self.db: self.db.execute("UPDATE enrichment SET review_status='approved'")
        original=self.db.execute("SELECT payload FROM enrichment").fetchone()[0]
        appreciate(self.db,self.ident,True,True,self.provider,self.fake)
        self.assertEqual(self.calls,2)
        self.assertEqual(self.db.execute("SELECT payload,review_status FROM enrichment").fetchone(),(original,"approved"))
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM appreciation_cache").fetchone()[0],2)
    def test_invalid_response_preserves_cache(self):
        appreciate(self.db,self.ident,True,provider=self.provider,call=self.fake)
        def bad(provider,row):
            item,usage=self.fake(provider,row); item["quotes"]=["虚构的诗句"]; return item,usage
        with self.assertRaises(ValueError): appreciate(self.db,self.ident,True,True,self.provider,bad)
        self.assertEqual(appreciate(self.db,self.ident)["status"],"cache_hit")
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM appreciation_inflight").fetchone()[0],0)
    def test_claim_and_rejected(self):
        appreciate(self.db,self.ident)
        with self.db: self.db.execute("INSERT INTO appreciation_inflight(poem_id) VALUES(?)",(self.ident,))
        self.assertEqual(appreciate(self.db,self.ident,True,provider=self.provider,call=self.fake)["status"],"in_progress")
        self.assertEqual(self.calls,0)
        with self.db: self.db.execute("DELETE FROM appreciation_inflight")
        appreciate(self.db,self.ident,True,provider=self.provider,call=self.fake)
        with self.db: self.db.execute("UPDATE enrichment SET review_status='rejected'")
        self.assertEqual(appreciate(self.db,self.ident,True,True,self.provider,self.fake)["status"],"review_required")
        self.assertEqual(self.calls,1)

if __name__=="__main__": unittest.main()

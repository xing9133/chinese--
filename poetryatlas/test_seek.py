import unittest
from poetryatlas.storage import connect,import_poems
from poetryatlas.search import rebuild
from poetryatlas.seek import seek,verified_quote

class SeekTests(unittest.TestCase):
    def setUp(self):
        self.db=connect(":memory:")
        self.addCleanup(self.db.close)
        import_poems(self.db,[
            dict(title="静夜思",author="李白",dynasty="唐",content="举头望明月，低头思故乡。"),
            dict(title="江雪",author="柳宗元",dynasty="唐",content="孤舟蓑笠翁，独钓寒江雪。")])
        rebuild(self.db)
        self.provider=("https://example.com/v1","test","unused")
    def test_local_no_network(self):
        def forbidden(*args): self.fail("Unexpected model call")
        result=seek(self.db,"明月",call=forbidden)
        self.assertEqual(result["results"][0]["title"],"静夜思")
        self.assertFalse(result["api_called"])
        result=seek(self.db,"明月",mode="global",call=forbidden)
        self.assertEqual(result["status"],"confirmation_required")
    def test_global_verifies_independent_results(self):
        def fake(*args):
            return [
                dict(title="江雪",author="柳宗元",quote="孤舟蓑笠翁独钓寒江雪",reason="独处"),
                dict(title="静夜思",author="杜甫",quote="低头思故乡"),
                dict(title="静夜思",author="李白",quote="明月落江海")],{"total_tokens":123}
        result=seek(self.db,"孤独",mode="global",execute=True,provider=self.provider,call=fake)
        self.assertEqual([r["title"] for r in result["results"]],["江雪"])
        self.assertEqual(result["results"][0]["quote"],"孤舟蓑笠翁，独钓寒江雪")
        self.assertEqual(len(result["unverified"]),2)
    def test_rerank_rejects_unknown_id(self):
        def fake(base,model,key,query,mode,candidates,limit):
            return [dict(id="fabricated",quote="举头望明月"),dict(id=candidates[0]["id"],quote="举头望明月")],None
        result=seek(self.db,"明月",mode="rerank",execute=True,provider=self.provider,call=fake)
        self.assertEqual(len(result["results"]),1)
        self.assertEqual(len(result["unverified"]),1)
    def test_empty_candidates_does_not_charge(self):
        def forbidden(*args): self.fail("Unexpected model call")
        result=seek(self.db,"zzzz",mode="rerank",execute=True,provider=self.provider,call=forbidden)
        self.assertFalse(result["api_called"])
        self.assertEqual(result["status"],"no_candidates_try_global")
    def test_quote_min_length(self):
        self.assertIsNone(verified_quote("月","举头望明月"))
        self.assertIsNone(verified_quote("。。。","举头望明月"))

if __name__=="__main__": unittest.main()

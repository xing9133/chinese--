import unittest
from poetryatlas.storage import connect,import_poems,pending
from poetryatlas.collection import add,edit,remove,entries

class CollectionTests(unittest.TestCase):
    def setUp(self):
        self.db=connect(":memory:")
        self.addCleanup(self.db.close)
        import_poems(self.db,[dict(title="静夜思",author="李白",dynasty="唐",content="举头望明月，低头思故乡。")])
        self.ident=pending(self.db,1)[0]["id"]
    def test_collection_lifecycle(self):
        add(self.db,self.ident,"举头望明月","思乡","旅途")
        add(self.db,self.ident)
        self.assertEqual(len(entries(self.db)),1)
        self.assertEqual(entries(self.db)[0]["note"],"旅途")
        edit(self.db,self.ident,"人生感悟","想念家乡")
        self.assertEqual(entries(self.db,"家乡")[0]["category"],"人生感悟")
        self.assertEqual(entries(self.db,"无匹配"),[])
        remove(self.db,self.ident)
        self.assertEqual(entries(self.db),[])
        self.assertEqual(len(pending(self.db,1)),1)
    def test_invalid_quote_and_unknown_id(self):
        with self.assertRaises(ValueError): add(self.db,self.ident,"不存在的诗句")
        with self.assertRaises(ValueError): add(self.db,"unknown")
        self.assertEqual(entries(self.db),[])

if __name__=="__main__": unittest.main()

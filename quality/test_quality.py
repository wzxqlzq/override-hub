import copy, re, unittest, yaml
from quality import digest,choose,render,expression,group,verified,HERE

class QualityTest(unittest.TestCase):
    def setUp(self):
        self.nodes=[dict(name="🇺🇸|test+(v1).|%02d"%i,server='proxy.invalid',port=8000+i,type='test') for i in range(8)]
        self.cfg=dict(proxies=self.nodes)
        self.r=dict(ts=9000,slot=9000,rows={digest(p):[288,5,2,863,30,9] for p in self.nodes})
    def pick(self):return choose(self.r,self.cfg,9001)
    def test_edges(self):
        self.assertEqual(len(self.pick()),8)
        for i,bad in enumerate([[288,6,2,863,30,9],[288,5,3,863,30,9],[288,5,2,863,31,9],[288,5,2,863,30,8],[200,1,1,850,1,10]]):
            self.r['rows'][digest(self.nodes[i])]=bad
            if i<4:self.assertEqual(len(self.pick()),7-i)
        self.assertRaises(ValueError,self.pick)
    def test_stale(self):
        self.r['slot']=8000
        self.assertRaises(ValueError,self.pick)
    def test_new_port(self):
        self.nodes[0]['port']+=999
        self.assertEqual(len(self.pick()),7)
    def test_regex(self):
        names=self.pick()
        pat=expression(names)
        self.assertTrue(all(re.fullmatch(pat,n) for n in names))
        self.assertFalse(re.search(pat,names[0]+'0'))
        self.assertFalse(re.search(pat,'🇺🇸'))
    def test_render(self):
        src=(HERE.parent.parent/'override-example.yaml')
        if not src.exists():
            src=HERE.parent/'yaml'/'ACL4SSR_custom.yaml'
        if not src.exists():
            src=HERE/'fixture.yaml'
        doc=src.read_bytes()
        out=render(doc,self.pick())
        self.assertEqual(out,render(out,self.pick()))
        self.assertEqual(group(yaml.safe_load(out))['filter'],expression(self.pick()))
    def test_invalid_signature(self):
        self.assertRaises(ValueError,verified,b'\x46'+b'x'*70+b'{}',HERE/'verify.pem')

if __name__=='__main__':unittest.main()

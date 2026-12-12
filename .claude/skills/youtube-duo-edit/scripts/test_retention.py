import unittest
from retention import example,review
class Tests(unittest.TestCase):
    def test_reference(self):
        x=example()
        r=review(x,40.04,3)
        self.assertEqual(r['logged'],dict(picture=6,sound=30))
        self.assertFalse(r['unplanned'])
        self.assertIn([13.12,34.44],r['review_windows']['picture'])
    def test_reference_only(self):
        x=example()
        for c in x['cues']:c['method']='reference'
        x['beats'].pop(1)
        r=review(x,40.04,3)
        self.assertEqual(r['unplanned'],[[5.08,11.48]])
        self.assertEqual(r['review_windows']['sound'],[[0,40.04]])
    def test_invalid(self):
        for k,v in [('end',52),('sha256','unknown'),('start',-1)]:
            x=example()
            x['cues'][0][k]=v
            with self.assertRaises(ValueError):review(x,40.04,3)
if __name__=='__main__':unittest.main()

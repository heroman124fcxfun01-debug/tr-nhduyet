import re,sys,xml.etree.ElementTree as ET,unicodedata
n=lambda s: unicodedata.normalize('NFC',s)
for e in ET.parse('/tmp/u.xml').iter('node'):
    if re.search(n(sys.argv[1]), n(e.get('content-desc','')+' '+e.get('text',''))):
        a,b,c,d=map(int,re.findall(r'\d+',e.get('bounds'))); print((a+c)//2,(b+d)//2); break

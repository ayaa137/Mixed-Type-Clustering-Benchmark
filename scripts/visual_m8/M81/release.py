from common import *
import re,base64
from PIL import Image
from xml.etree import ElementTree as ET
begin("release")
def get(k):return rows(out/(k+".csv"))
# A case-insensitive header is required by some spreadsheet and shell readers.
with (out/"scenarios_portable.csv").open("x",encoding="utf8",newline="") as f:
 s=get("scenarios")
 w=csv.writer(f);w.writerow(["datasets" if k=="N" else k for k in s[0]])
 for r in s:w.writerow(list(r.values()))
assert len(get("scenarios_portable"))==480
png=set()
for k in ["threshold_effects","membership_changes","repetitions","paired_fidelity"]:
 im=out/(k+".png");png.add(sha(im))
 with Image.open(im) as picture:
  assert picture.width>2000;picture.verify()
 doc=(out/(k+".pdf")).read_bytes()
 assert doc.startswith(b"%PDF") and doc.rstrip().endswith(b"%%EOF")
def fingerprint(x):return hashlib.sha256(x).hexdigest()
with zipfile.ZipFile(out/"M81.docx") as z:
 assert z.testzip() is None
 x=ET.fromstring(z.read("word/document.xml"))
 assert len(x.findall(".//{*}drawing"))==4
 assert {fingerprint(z.read(k)) for k in z.namelist() if k.startswith("word/media/")}==png
 word=" ".join(x.itertext())
html=(out/"M81.html").read_text(encoding="utf8")
assert {fingerprint(base64.b64decode(x)) for x in re.findall('data:image/png;base64,([^"]+)',html)}==png
md=(out/"M81.md").read_text(encoding="utf8")
tables=[t.splitlines()[2:] for t in md.split("\n\n") if t.startswith("|")]
assert len(tables)==len(x.findall(".//{*}tbl"))==html.count("<table")==7
def cells(row):return [k.strip() for k in row.strip("|").split("|")]
def numeric(i,cols,source):
 for line,row in zip(tables[i],source,strict=True):
  for x,k in zip(cells(line)[-len(cols):],cols,strict=True):assert abs(float(x.replace("−","-"))-float(row[k]))<=.0000501
numeric(1,"tail_pct all_four both_local both_global_rank local_only global_only".split(),[r for r in get("screens") if r["k"]=="15" and r["reference"]=="gower"])
for ref,row in zip(refs,tables[2],strict=True):
 assert list(map(int,cells(row)[1:]))==[int(r["all_four"]) for r in get("screens") if r["scope"]=="pooled" and r["tail_pct"]=="10" and r["reference"]==ref]
numeric(3,["N"]+flags,[r for r in get("factors") if r["scope"]=="pooled"])
numeric(5,"all_four both_local both_global_rank delta_local_mean delta_local_sd delta_global_mean delta_global_sd".split(),[r for r in get("scenarios") if r["scope"]=="pooled" and int(r["all_four"])])
for r,line in zip(get("cases"),tables[-1],strict=True):
 assert cells(line)[1]==r["dataset_id"].replace("v2_s","S").replace("_r"," / ")
 for j,s in enumerate(scores):assert cells(line)[j+2]==format(float(r[s]),".4f")
 assert int(cells(line)[-1])==int(r["frequency_all_four"])
for z in ["1,407","2,258","57.14","0.08759","0.36617","0.36433","0.36100","259,200"]:
 assert all(z in t for t in [md,html,word]),z
for p in out.glob("*.py"):compile(p.read_text(encoding="utf8"),p.name,"exec")
assert len(get("verified"))==1
print(len(tables),"tables, 4 embedded images verified in each format")

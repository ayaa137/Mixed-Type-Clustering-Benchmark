from sources import *
from xml.etree import ElementTree as ET
from PIL import Image
import base64,re
def fingerprint(buf):return hashlib.sha256(buf).hexdigest()
png=set()
for k,src in [("geometry",g),("interactions",g),("neighborhood",g),("seeds",b),("parameters",b)]:
 for ext in (".pdf",".png"):
  p=out/(k+ext);assert sha(p)==sha(src/p.name)
  if ext==".png":
   png.add(sha(p))
   with Image.open(p) as im:im.verify()
  else:assert p.read_bytes().strip().endswith(b"%%EOF")
for name,src in [("design",a/"certified"/"selection.csv"),("directions",g/"direction.csv"),("grid_intervals",g/"intervals.csv"),("reversals",b/"reversals.csv"),("sensitivity",b/"sensitivity.csv")]:assert sha(out/(name+".csv"))==sha(src)
with zipfile.ZipFile(out/"M7_Synthesis.docx") as z:
 assert z.testzip() is None
 x=ET.fromstring(z.read("word/document.xml"))
 assert [len(x.findall(".//{*}"+tag)) for tag in ["tbl","drawing","oMath"]]==[9,5,57]
 assert {fingerprint(z.read(k)) for k in z.namelist() if k.startswith("word/media/")}==png
 word=" ".join(x.itertext())
html=(out/"M7_Synthesis.html").read_text(encoding="utf8")
assert [html.count(tag) for tag in ("<table","<math","<img")]==[9,57,5]
assert {fingerprint(base64.b64decode(x)) for x in re.findall('data:image/png;base64,([^"]+)',html)}==png
md=(out/"M7.md").read_text(encoding="utf8")
for k in ["0.22173","0.02369","0.05287","0.42146","0.1682","0.02858","0.21920","0.22080","0.00496","0.01851","0.02374"]:
 assert all(k in text for text in [md,html,word]),k
for p in out.glob("*.py"):compile(p.read_text(encoding="utf8"),p.name,"exec")
for p in out.glob("*resources.csv"):
 q=rows(p);assert float(q[0]["available"])>=1024 and all(float(t["free_gib"])>22 for t in q)
T={r["target"]:r for r in rows(out/"grid_intervals.csv")}
S={(r["quantity"],r["condition"],r["metric"]):r for r in rows(out/"sensitivity.csv")}
assert len(T)==173 and len(S)==45
tables=[t.splitlines()[2:] for t in md.split("\n\n") if t.startswith("|")]
assert len(tables)==9
def numbers(i,j):
 return [float(s.replace("−","").replace(",",""))*(-1 if "−" in s else 1) for s in re.findall(r"[+−]?[0-9]+(?:,[0-9]{3})*(?:[.][0-9]+)?",tables[i-1][j].split("|",2)[2])]
def compare(v,r,names,n=5):
 for a,k in zip(v,names.split(),strict=True):assert abs(a-float(r[k]))<0.501*10**(-n),(a,r,k)
for j,k in enumerate(["gower/k15/preservation","gower/all_k/global"]):
 compare(numbers(2,j)[2:],T[k],"estimate lower upper")
 compare(numbers(3,j)[:3],T[k],"analytical_se raw_se corrected_se",6)
for i,r in enumerate(["gower","rms","unordered"]):
 for m,v in zip(["k15/preservation","k15/adjusted","k15/trust","k15/continuity","all_k/global"],numbers(4,i),strict=True):compare([v],T[r+"/"+m],"estimate")
for i,k in enumerate(["n*p","omega0.1*K","native*K","unordered-gower*O-C","relative-k15*n","omega0.1*native"]):
 vals=numbers(5,i);compare(vals[:3],T["preservation/"+k],"estimate lower upper",4)
 if i!=4:compare(vals[3:],T["global/"+k],"estimate lower upper",4)
for i,k in enumerate(["","/complete"]):compare(numbers(6,i+1)[1:],T["gower/k15/minority"+k],"estimate lower upper")
for i,m in enumerate(["local","global_rank","minority"]):compare(numbers(7,i)[-3:],S["seed_SD","umap",m],"mean lower upper")
for i,c in enumerate(["nn5","nn30","md01","md30"]):
 for m,v in zip(["local","global_rank","minority","residual"],numbers(8,i),strict=True):compare([v],S["parameter",c,m],"mean")
for i,c in enumerate(["seed","nn5","nn30","md01","md30"]):
 assert numbers(9,i)==[int(r["datasets_with_flip"]) for r in rows(out/"reversals.csv") if r["condition"]==c]
print("PASS: nine tables, five matching embedded figures, 57 mathematical elements per format and certified files")

"""Destructive test inputs are synthesized only inside an exclusive new fixture folder."""
from pathlib import Path
import json,time,os
import supervise_visual_diagnostics as driver
import visual_m63_check as c
root=Path("../VisualCertification-M63B")
config=c.identity("cert")
assert config==json.loads((root/"identity.json").read_text())
rows=c.registry()
id=c.CASES[0]
original=root/"completed"/id
c.sealed(original,rows[id],config)
out=root/("negative-"+str(time.time_ns()))
out.mkdir()
def reject(label,fn):
    try:fn()
    except (AssertionError,ValueError,FileNotFoundError,StopIteration) as error:
        print(label,"rejected",type(error).__name__)
        return
    raise RuntimeError(label+" accepted")
class NoComputation(driver.Run):
    def compute(self,id):raise RuntimeError("Unexpected computation")
    def run(self,*args):raise RuntimeError("Unexpected verification stage")
for kind in ("bitflip","incomplete","unsealed","wrong_mode","bad_schema","short","misaligned","parity","receipt"):
    fixture=out/kind
    dest=fixture/"completed"/id
    dest.mkdir(parents=True)
    for p in original.iterdir():
        if kind=="incomplete" and p.name=="clusters.csv":continue
        if kind=="unsealed" and p.name=="seal.json":continue
        data=p.read_bytes()
        if kind=="bitflip" and p.name=="supervised.csv":data=data[:-4]+bytes([data[-4]^1])+data[-3:]
        if kind=="wrong_mode" and p.name=="seal.json":
            obj=json.loads(data)
            obj["config"]["mode"]="production"
            data=json.dumps(obj).encode()
        if p.name=="unsupervised.csv" and kind in ("bad_schema","short","parity"):
            lines=data.splitlines(keepends=True)
            if kind=="bad_schema":lines[0]=lines[0].replace(b"chance",b"other")
            if kind=="short":lines.pop()
            if kind=="parity":
                fields=lines[3].split(b",")
                assert fields[4]==b"15"
                fields[6]=b"0.123456789"
                lines[3]=b",".join(fields)
            data=b"".join(lines)
        if p.name=="points_gower_famd.csv" and kind=="misaligned":
            lines=data.splitlines(keepends=True)
            lines[1],lines[2]=lines[2],lines[1]
            data=b"".join(lines)
        with (dest/p.name).open("xb") as h:h.write(data)
    if kind in ("bad_schema","short","misaligned","parity"):
        reject(kind,lambda:c.validate(dest,rows[id]))
    else:
        if kind=="receipt":driver.write(fixture/"batch-001.json",{id:"0"*64})
        reject(kind,lambda:NoComputation(fixture,config,fixture,rows,False).execute([id],1))
    driver.write(fixture/"REJECTED.json",{"test":kind,"rejected":True})
# Same-volume rename to an existing empty directory must fail on Windows.
one,two=out/"stage",out/"occupied"
one.mkdir();two.mkdir()
try:one.rename(two)
except FileExistsError:pass
else:raise RuntimeError("rename clobber")
assert one.exists() and two.exists()
c.sealed(original,rows[id],config)
driver.write(out/"PASS.json",{"checks":9,"no_replace":True})
print(out,"PASS")

from sources import *
import subprocess
begin("render")
pandoc=Path(os.environ["ProgramFiles"])/"Quarto"/"bin"/"tools"/"pandoc.exe"
assert pandoc.is_file()
for target,flags in [("docx",[]),("html",["--standalone","--embed-resources","--mathml","--toc","--toc-depth=2","--css=print.css"])]:
 dest=out/("M7_Synthesis."+target)
 assert not dest.exists()
 with dest.open("xb") as file:
  p=subprocess.Popen([str(pandoc),"M7.md","--from=markdown","--to="+target,"-o","-",*flags],cwd=out,stdout=file)
  try:
   while p.poll() is None:time.sleep(.5);guard()
  finally:p.wait()
 assert p.returncode==0
 print(dest.name,dest.stat().st_size)

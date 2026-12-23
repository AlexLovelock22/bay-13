"""Makes the launcher, builds/Bay13-Launcher.exe, with the compiler that comes with Windows. It only knows C# 5.

  python launcher/build.py
"""
import os, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "builds/Bay13-Launcher.exe"
OUT.parent.mkdir(exist_ok=True)
(OUT.parent / ".gdignore").touch()
compiler = Path(os.environ["WINDIR"]) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
ran = subprocess.run([compiler, "/nologo", "/target:winexe", "/optimize+", "/platform:anycpu", "/warnaserror+", f"/out:{OUT}",
    f"/win32icon:{HERE / 'bay13.ico'}", f"/win32manifest:{HERE / 'app.manifest'}", f"/resource:{HERE / 'back.jpg'},back.jpg",
    f"/resource:{HERE / 'bay13.ico'},bay13.ico", "/r:System.Windows.Forms.dll", "/r:System.Drawing.dll", "/r:System.Web.Extensions.dll",
    *map(str, sorted(HERE.glob("*.cs")))])
if ran.returncode:
    sys.exit("The launcher didn't build.")
print(f"{OUT}  {OUT.stat().st_size / 1e3:.0f} KB")

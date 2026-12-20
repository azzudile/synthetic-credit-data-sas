/* dpmm, step 0 (fourth version: reinstalls dpmm even if an earlier copy is in pylib). The Python of SAS Data and AI Studio is 3.12
   with pandas 3, and dpmm needs a small change to work with pandas 3: in
   models/base/mbi/graphical_model.py the records are generated group by group
   with groupby().indices instead of groupby().apply(), because pandas 3 no
   longer passes the grouping columns to apply. The changed source is in
   dpmm_patched.zip, which must be placed in programs/3_dpmm before running this.
   Tested outside SAS on Python 3.12 with numpy 2.5 and pandas 3.1.
   Reset the SAS session before running this program and again before step 1.
   No macro is used on purpose: PROC PYTHON code must not be inside a macro. */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */

proc python;
submit;
import sys, subprocess, os
from importlib.metadata import version
print("PYTHON VERSION:", sys.version)
for m in ["numpy", "pandas", "scipy", "scikit-learn", "networkx", "tqdm"]:
    try:
        print("PREINSTALLED", m, version(m))
    except Exception:
        print("PREINSTALLED", m, "missing")
root = SAS.symget("root")
target = SAS.symget("pylib")
os.makedirs(target, exist_ok=True)
def pip(args):
    r = subprocess.run([sys.executable, "-m", "pip", "install", "--target", target, "--upgrade"] + args,
                       capture_output=True, text=True)
    print("PIP", args[-1], "RETURN CODE:", r.returncode)
    if r.returncode != 0:
        print(r.stdout[-2000:]); print(r.stderr[-2000:])
pip(["--no-deps", "--ignore-requires-python", "--force-reinstall", root + "/programs/3_dpmm/dpmm_patched.zip"])
pip(["--no-deps", "networkx<3.0", "disjoint-set==0.7.4", "opendp==0.12.1", "tqdm", "deprecated", "wrapt"])
sys.path.insert(0, target)
try:
    import dpmm
    from dpmm.pipelines import MSTPipeline
    import dpmm.models.base.mbi.graphical_model as gm
    print("DPMM IMPORT OK from", dpmm.__file__)
    print("PATCH PRESENT (final version):", "sorted(groups)" in open(gm.__file__).read())
except Exception as e:
    print("DPMM IMPORT FAILED:", repr(e))
endsubmit;
run;

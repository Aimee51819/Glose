import json,sys
from locales import ASC_LOCALES
KEYS={"name","subtitle","description","keywords","promotionalText","whatsNew","supportUrl","marketingUrl"}
LIM={"name":30,"subtitle":30,"promotionalText":170,"description":4000,"keywords":100,"whatsNew":4000}
bad=0
for loc in (sys.argv[1:] or ASC_LOCALES):
    try: d=json.load(open(f"metadata/{loc}.json"))
    except Exception as e: print(loc,"MISSING/INVALID",e); bad+=1; continue
    errs=[]
    if set(d)!=KEYS: errs.append(f"keys {sorted(set(d)^KEYS)}")
    for k,n in LIM.items():
        v=d.get(k) or ""
        if not v.strip(): errs.append(f"{k} empty")
        if len(v)>n: errs.append(f"{k} {len(v)}>{n}")
    if not (d.get("name") or "").startswith("Glose"): errs.append("name must start with Glose")
    if ", " in (d.get("keywords") or ""): errs.append("keywords: space after comma")
    print(loc,"OK" if not errs else errs); bad+=bool(errs)
sys.exit(1 if bad else 0)

#!/usr/bin/env python3
"""Select references from local V7 INDEX.json. Read-only; no network."""
import argparse, json, os, re, unicodedata
from pathlib import Path
STYLES=['Fire','Lightning','Water','Ice','Earth','Lava','Wind','Light','Darkness','General']
PARENTS={'Lightning':'Fire','Ice':'Water','Lava':'Earth'}
def fold(s):
    return ''.join(c for c in unicodedata.normalize('NFKD',str(s).lower()) if not unicodedata.combining(c))
def locate(explicit):
    if explicit or os.environ.get('MYE_ART_LIBRARY'):
        p=Path(explicit or os.environ['MYE_ART_LIBRARY']).expanduser().resolve()
        if (p/'INDEX.json').is_file() and (p/'README.md').is_file(): return p
        raise SystemExit('Caminho explícito/MYE_ART_LIBRARY inválido; indique a raiz extraída da V7.')
    for p in (Path.cwd(), *Path.cwd().parents):
        q=p/'MakeYourEnemy-ArtLibrary'
        if (q/'INDEX.json').is_file() and (q/'README.md').is_file(): return q.resolve()
    raise SystemExit('ArtLibrary não encontrada; use --root ou MYE_ART_LIBRARY.')
def safe_file(root, value):
    if not isinstance(value,str) or not value: return None
    p=(root/value).resolve()
    try: p.relative_to(root)
    except ValueError: return None
    return value if p.is_file() else None

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root');parser.add_argument('--style',required=True,type=str.title,choices=STYLES)
    parser.add_argument('--query',default='');parser.add_argument('--limit',type=int,default=6,choices=range(1,13));parser.add_argument('--include-parent',action='store_true')
    args=parser.parse_args(); root=locate(args.root)
    records=json.loads((root/'INDEX.json').read_text(encoding='utf-8-sig'))
    words=set(re.findall(r'\w+',fold(args.query)))
    styles={args.style}
    if args.include_parent and args.style in PARENTS: styles.add(PARENTS[args.style])
    candidates=[]
    for r in records:
        if r.get('style') not in styles: continue
        paths={k:safe_file(root,r.get(k)) for k in ['path','clip','local_review','local_index']}
        txt=fold(' '.join(str(r.get(k,'')) for k in ['id','scene','focus','work','marker']))
        relevance=sum(w in txt for w in words)
        local=bool(paths['path']); review=bool(paths['local_review'])
        score=(int(local),relevance,int(r['style']==args.style),int(review))
        row={k:r.get(k,'') for k in ['id','style','scene','marker','focus','status','rights']}
        row.update({k:v for k,v in paths.items() if v}); row['local_image_available']=local
        candidates.append((score,row))
    candidates.sort(key=lambda a:a[0],reverse=True)
    # Prefer variety across clips for equally ranked material; preserve useful matches.
    selected=[]; seen=set()
    for _,row in candidates:
        key=row.get('clip') or row.get('path') or row['id']
        if key not in seen:
            selected.append(row);seen.add(key)
        if len(selected)>=args.limit: break
    if len(selected)<args.limit:
        ids={r['id'] for r in selected}
        selected.extend([r for _,r in candidates if r['id'] not in ids][:args.limit-len(selected)])
    print(json.dumps({'root':str(root),'style':args.style,'candidates':selected,'note':'Seleção heurística, não inspeção visual. Abra somente folhas relevantes; confirmar evidências e licença.'},ensure_ascii=False,indent=2))
if __name__=='__main__': main()

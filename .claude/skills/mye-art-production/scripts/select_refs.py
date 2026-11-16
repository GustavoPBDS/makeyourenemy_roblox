#!/usr/bin/env python3
"""Select study references from the local ArtLibrary (V7). Read-only; no network; stdlib only.

  python -I -X utf8 select_refs.py --style Fire --topic Fireball
  python -I -X utf8 select_refs.py --style Wind --topic "Gale Slash" --query "corte arco"
  python -I -X utf8 select_refs.py --style Lightning --include-parent --limit 4
  python -I -X utf8 select_refs.py --ids FS-11,FS-12            (notes of known ids, any style)

What it reads: INDEX.json (catalog) AND every elements/<style>/<collection>/INDEX.json (the
contact sheets with what was observed in them). Many sheets exist only in the local indexes.

Ranking, most important first (each candidate says why in `guide`):
  4  the style GUIDE.md or a collection REVIEW.md gives it priority for the topic/query
     ("FS-11/12/13 (Fireball, prioridade)", "Para Frozen Tide começar por KA-10")
  3  a guide labels it with a word of the query ("FS-03/08/10 (impacto)"), or gives it
     priority and no topic/query was asked
  2  a guide gives it priority for something else
  1  a guide mentions it
  0  only the heuristic: query words in its title, focus and notes
then: a contact sheet on disk, query relevance, exact style, a written review.
The explicit priorities of the guides always come before the heuristic.

This selects candidates; it does not look at images. Open the `sheet` of the 2-4 candidates
the task needs and record which ones were actually opened.
"""
import argparse, json, os, re, unicodedata
from pathlib import Path

STYLES = ['Fire', 'Lightning', 'Water', 'Ice', 'Earth', 'Lava', 'Wind', 'Light', 'Darkness', 'General']
PARENTS = {'Lightning': 'Fire', 'Ice': 'Water', 'Lava': 'Earth'}
PRIORITY = re.compile(r'priorid|prioriz|prioritari|comecar por')
STOP = {'de', 'da', 'do', 'das', 'dos', 'e', 'a', 'o', 'para', 'com', 'em', 'por', 'the', 'of', 'and', 'vfx', 'only'}


def fold(text):
    return ''.join(c for c in unicodedata.normalize('NFKD', str(text).lower()) if not unicodedata.combining(c))


def locate(explicit):
    if explicit or os.environ.get('MYE_ART_LIBRARY'):
        p = Path(explicit or os.environ['MYE_ART_LIBRARY']).expanduser().resolve()
        if (p / 'INDEX.json').is_file() and (p / 'README.md').is_file():
            return p
        raise SystemExit('Caminho explícito/MYE_ART_LIBRARY inválido; indique a raiz extraída da V7.')
    for p in (Path.cwd(), *Path.cwd().parents):
        q = p / 'MakeYourEnemy-ArtLibrary'
        if (q / 'INDEX.json').is_file() and (q / 'README.md').is_file():
            return q.resolve()
    raise SystemExit('ArtLibrary não encontrada; use --root ou MYE_ART_LIBRARY.')


def rel_file(root, value, base=None):
    """Root-relative path of an existing file inside the library, or None."""
    if not isinstance(value, str) or not value:
        return None
    for start in ([base] if base else []) + [root]:
        p = (start / value).resolve()
        try:
            relative = p.relative_to(root)
        except ValueError:
            continue
        if p.is_file():
            return relative.as_posix()
    return None


def load_records(root):
    """Catalog records merged with the local (per collection) sheet records, by id."""
    records = {}
    for r in json.loads((root / 'INDEX.json').read_text(encoding='utf-8-sig')):
        records[r['id']] = {
            'id': r['id'], 'style': r.get('style', ''), 'title': r.get('scene', ''), 'work': r.get('work', ''),
            'interval': r.get('marker', ''), 'focus': r.get('focus', ''), 'status': r.get('status', ''),
            'sheet': rel_file(root, r.get('path')), 'clip': rel_file(root, r.get('clip')),
            'review': rel_file(root, r.get('local_review')), 'url': r.get('url', ''),
        }
    for index in sorted(root.glob('elements/*/*/INDEX.json')):
        folder = index.parent
        data = json.loads(index.read_text(encoding='utf-8-sig'))
        items = data if isinstance(data, list) else next((v for v in data.values() if isinstance(v, list)), [])
        for item in items:
            if not isinstance(item, dict) or 'id' not in item:
                continue
            r = records.setdefault(item['id'], {'id': item['id'], 'style': '', 'title': '', 'work': '', 'focus': '', 'status': '', 'url': ''})
            r['style'] = r.get('style') or item.get('style') or folder.parent.name.title()
            r['title'] = r.get('title') or item.get('title', '')
            r['work'] = r.get('work') or item.get('work', '') or folder.name
            r['interval'] = r.get('interval') or item.get('interval', '')
            r['status'] = r.get('status') or item.get('status', '')
            r['sheet'] = r.get('sheet') or rel_file(root, item.get('sheet'), folder)
            r['clip'] = r.get('clip') or rel_file(root, item.get('clip'), folder)
            r['review'] = r.get('review') or rel_file(root, 'REVIEW.md', folder)
            r['observed'] = item.get('observed', '')
            r['adaptation'] = item.get('roblox_adaptation', '')
    return records


def guide_mentions(root, style_folders, ids):
    """{id: [(is_priority, context, source)]} from the guides of the styles and every collection review."""
    prefixes = sorted({re.match(r'^(.*?)(\d+)$', i).group(1) for i in ids if re.match(r'^(.*?)(\d+)$', i)}, key=len, reverse=True)
    if not prefixes:
        return {}
    token = re.compile('(' + '|'.join(re.escape(p) for p in prefixes) + r')(\d+)((?:/\d+)*)(\s*\(([^)]*)\))?')
    files = [root / 'elements' / s / 'GUIDE.md' for s in style_folders] + sorted(root.glob('elements/*/*/REVIEW.md'))
    mentions = {}
    for path in files:
        if not path.is_file():
            continue
        source = path.relative_to(root).as_posix()
        for sentence in re.split(r'(?<=[.!?])\s+|\n+', path.read_text(encoding='utf-8')):
            for match in token.finditer(sentence):
                prefix, first, rest, _, label = match.groups()
                numbers = [first] + [n for n in rest.split('/') if n]
                context = label if label is not None else sentence
                # A label speaks for its own group; without one the whole sentence does, but
                # only for ids that come after the priority word ("começar por A, B. Consultar C").
                if label is not None:
                    priority = bool(PRIORITY.search(fold(label)))
                else:
                    keyword = PRIORITY.search(fold(sentence))
                    priority = bool(keyword) and keyword.start() < match.start()
                for number in numbers:
                    candidate = prefix + number.zfill(len(first))
                    if candidate in ids:
                        mentions.setdefault(candidate, []).append((priority, context.strip(), source))
    return mentions


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--root')
    parser.add_argument('--style', type=str.title, choices=STYLES)
    parser.add_argument('--topic', default='', help='skill or purpose the guides may name: Fireball, "Frozen Tide", impacto, carga')
    parser.add_argument('--query', default='', help='extra words for the heuristic')
    parser.add_argument('--ids', default='', help='comma separated ids: return exactly these records')
    parser.add_argument('--limit', type=int, default=6, choices=range(1, 13))
    parser.add_argument('--include-parent', action='store_true', help='Lightning/Ice/Lava: also the parent element')
    parser.add_argument('--brief', action='store_true', help='leave out the observed/adaptation notes')
    args = parser.parse_args()
    if not args.style and not args.ids:
        parser.error('use --style or --ids')
    root = locate(args.root)
    records = load_records(root)

    def row(r, score=None, reason=''):
        out = {k: r[k] for k in ('id', 'style', 'title', 'interval') if r.get(k)}
        for key in ('sheet', 'clip', 'review'):
            if r.get(key):
                out[key] = r[key]
        out['sheet_available'] = bool(r.get('sheet'))
        if reason:
            out['guide'] = reason
        if score is not None:
            out['rank'] = score
        if not args.brief:
            for key in ('observed', 'adaptation', 'focus'):
                if r.get(key):
                    out[key] = r[key][:400]
        return out

    if args.ids:
        wanted = [i.strip() for i in args.ids.split(',') if i.strip()]
        found = [row(records[i]) for i in wanted if i in records]
        missing = [i for i in wanted if i not in records]
        print(json.dumps({'root': str(root), 'candidates': found, 'unknown_ids': missing}, ensure_ascii=False, indent=2))
        return

    styles = {args.style}
    if args.include_parent and args.style in PARENTS:
        styles.add(PARENTS[args.style])
    words = {w for w in re.findall(r'\w+', fold(args.topic + ' ' + args.query)) if w not in STOP and len(w) > 1}
    mentions = guide_mentions(root, [s.lower() for s in styles], set(records))
    own_guides = {f'elements/{s.lower()}/GUIDE.md' for s in styles}

    candidates = []
    for r in records.values():
        noted = mentions.get(r['id'], [])
        in_own_guide = any(source in own_guides for _, _, source in noted)
        if r.get('style') not in styles and not in_own_guide:
            continue
        best, reason = 0, ''
        for priority, context, source in noted:
            matches = any(w in fold(context) for w in words)
            score = 4 if priority and matches else 3 if (matches or (priority and not words)) else 2 if priority else 1
            if score > best:
                best, reason = score, f'{source}: "{context[:150]}"'
        if 'prioritari' in fold(r.get('focus', '') + r.get('adaptation', '')) and best < 2:
            best, reason = 2, 'nota do próprio registro: referência prioritária'
        text = fold(' '.join(str(r.get(k, '')) for k in ('id', 'title', 'focus', 'work', 'interval', 'observed', 'adaptation')))
        relevance = sum(w in text for w in words)
        key = (best, int(bool(r.get('sheet'))), relevance, int(r.get('style') == args.style), int(bool(r.get('review'))))
        candidates.append((key, r, reason))
    candidates.sort(key=lambda c: c[0], reverse=True)

    # Guide priorities are all kept. Below them, prefer different clips before repeating one.
    selected, seen, spare = [], set(), []
    for key, r, reason in candidates:
        clip = r.get('clip') or r.get('sheet') or r['id']
        if key[0] >= 3 or clip not in seen:
            selected.append(row(r, key[0], reason))
            seen.add(clip)
        else:
            spare.append(row(r, key[0], reason))
        if len(selected) >= args.limit:
            break
    selected.extend(spare[:max(0, args.limit - len(selected))])
    print(json.dumps({
        'root': str(root), 'style': args.style, 'topic': args.topic, 'candidates': selected,
        'note': 'rank 4-1 = prioridade/citação dos guias; 0 = só heurística. Seleção por texto, não inspeção visual: abra a folha (sheet) de 2-4 candidatos e registre quais abriu.',
    }, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Which VFX assets are published, and which effects are still running on fallbacks.
Reads src/shared/Config/VfxAssets.luau and assets/VfxLibrary/MANIFEST.json. Standard library only.

  python -I -X utf8 tools/vfx/check_assets.py                     report
  python -I -X utf8 tools/vfx/check_assets.py --strict            exit code 1 if anything is unpublished
  python -I -X utf8 tools/vfx/check_assets.py --set FireComet=123456789 Ember=rbxassetid://987
                                                                  writes ids into VfxAssets.luau (Textures and Animations)
  python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/FireballV2.txt
                                                                  the same from a file of Key=id lines (empty values are skipped)
  python -I -X utf8 tools/vfx/check_assets.py --look Fireball/v2 Burn/v2
                                                                  readiness of those look versions only; exit code 1 if a
                                                                  required texture is unpublished

Look versions (src/client/Vfx/Looks/<id>/v<n>.luau) declare literal lists: `textures` (required:
what the default settings draw) and `optionalTextures` (alternative settings only). Looks with
`strictTextures = true` (Fireball V2) never draw a stand-in: a missing required texture means
the stage is not drawn and the version is NOT READY for an art review.

What it can and cannot tell:
  it knows   which ids are empty, malformed or duplicated, and which library assets have no config key
  it cannot  know whether an id really loads in the game: run tools/vfx/ReportVfxAssets.lua in Studio
Rule (docs/ART_PIPELINE.md, section 12): an effect is never reviewed as art while one of its
textures is EMPTY here. An empty id means the game is drawing a stand-in or skipping the layer.
"""
import json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "src" / "shared" / "Config" / "VfxAssets.luau"
MANIFEST = ROOT / "assets" / "VfxLibrary" / "MANIFEST.json"
LIBRARY = ROOT / "src" / "client" / "Vfx" / "Library.luau"
LOOKS = ROOT / "src" / "client" / "Vfx" / "Looks"
VFX_LOOKS = ROOT / "src" / "shared" / "Config" / "VfxLooks.luau"
ID = re.compile(r"^rbxassetid://\d+$")
ENTRY = re.compile(r'^(\s*)(\w+)(\s*=\s*)"([^"]*)"(.*)$')


def sections(text):
    """{section: {key: (line index, value)}} for the flat string tables Textures and Animations,
    and {"Sounds": {"Group.Name": (line, id)}} for the cue tables."""
    out, stack = {"Textures": {}, "Animations": {}, "Sounds": {}}, []
    for index, line in enumerate(text.splitlines()):
        opening = re.match(r"^\s*(\w+)\s*=\s*\{", line)
        cue = re.match(r'^\s*(\w+)\s*=\s*\{\s*id\s*=\s*"([^"]*)"', line)
        if cue and stack and stack[0] == "Sounds":
            out["Sounds"][".".join(stack[1:] + [cue.group(1)])] = (index, cue.group(2))
        elif opening:
            stack.append(opening.group(1))
            if line.count("}") >= line.count("{"):
                stack.pop()
            continue
        entry = ENTRY.match(line)
        if entry and stack and stack[-1] in ("Textures", "Animations") and len(stack) == 1:
            out[stack[-1]][entry.group(2)] = (index, entry.group(4))
        if re.match(r"^\s*\},?\s*$", line) and stack:
            stack.pop()
    return out


def built_in():
    """Texture names that fall back to a built-in Roblox particle (client/Vfx/Library.luau)."""
    block = re.search(r"local BUILT_IN = \{(.*?)\n\}", LIBRARY.read_text(encoding="utf-8"), re.S)
    return set(re.findall(r"(\w+)\s*=", block.group(1))) if block else set()


def literal_list(source, field):
    """Strings of `<Name>.<field> = { "a", "b" }` in a look module, or [] when absent."""
    match = re.search(r"^\w+\." + field + r"\s*=\s*\{([^}]*)\}", source, re.M)
    return re.findall(r'"(\w+)"', match.group(1)) if match else []


def look_versions():
    """{"Fireball/v2": {"required": [...], "optional": [...], "strict": bool}} from the look files."""
    out = {}
    if not LOOKS.is_dir():
        return out
    for folder in sorted(LOOKS.iterdir()):
        if not folder.is_dir():
            continue
        files = [f for f in folder.iterdir() if re.match(r"^v[1-9]\d*\.luau$", f.name)]
        for file in sorted(files, key=lambda f: int(f.stem[1:])):
            source = file.read_text(encoding="utf-8")
            out[f"{folder.name}/{file.stem}"] = {
                "required": literal_list(source, "textures"),
                "optional": literal_list(source, "optionalTextures"),
                "strict": re.search(r"^\w+\.strictTextures\s*=\s*true", source, re.M) is not None,
            }
    return out


def look_states():
    """{"Fireball": ("v1", ["v1"])} from Config/VfxLooks (an id missing there = v1, approved)."""
    states = {}
    if VFX_LOOKS.is_file():
        text = VFX_LOOKS.read_text(encoding="utf-8")
        for name, active, approved in re.findall(r'^\s*(\w+)\s*=\s*\{\s*active\s*=\s*"(\w+)"\s*,\s*approved\s*=\s*\{([^}]*)\}', text, re.M):
            states[name] = (active, re.findall(r'"(\w+)"', approved))
    return states


def report_looks(textures, only=None):
    """Prints required / optional textures per look version. Returns the versions not ready."""
    versions, states, not_ready = look_versions(), look_states(), []
    keys = only or list(versions)
    print("\n-- Look versions (required = default settings; optional = alternative settings only)")
    for key in keys:
        if key not in versions:
            raise SystemExit(f"{key}: não existe em src/client/Vfx/Looks (use <id>/v<n>, ex.: Fireball/v2)")
        info = versions[key]
        look_id, version = key.split("/")
        active, approved = states.get(look_id, ("v1", ["v1"]))
        tags = (["active"] if active == version else []) + (["approved"] if version in approved else ["EXPERIMENTAL"])
        empty_required = [k for k in info["required"] if not textures.get(k)]
        empty_optional = [k for k in info["optional"] if not textures.get(k)]
        unknown = [k for k in info["required"] + info["optional"] if k not in textures]
        if empty_required:
            not_ready.append(key)
            verdict = "NOT READY: no stand-ins, those stages are not drawn" if info["strict"] else "draws stand-ins / skips layers: not an art review"
        else:
            verdict = "ready (every required id is set; confirm they load: tools/vfx/ReportVfxAssets.lua)"
        print(f"  {key} [{', '.join(tags)}]: required {len(info['required']) - len(empty_required)}/{len(info['required'])} published, "
              f"optional {len(info['optional']) - len(empty_optional)}/{len(info['optional'])} -> {verdict}")
        if empty_required:
            print(f"      required unpublished: {', '.join(empty_required)}")
        if empty_optional:
            print(f"      optional unpublished: {', '.join(empty_optional)}")
        for k in unknown:
            print(f"PROBLEM: {key} declara a textura {k}, que não existe em VfxAssets.Textures")
    return not_ready


def read_pairs(path):
    """Key=id lines of a file; blank lines, # comments and empty values are skipped."""
    pairs = []
    for raw in Path(path).read_text(encoding="utf-8-sig").splitlines():  # -sig: files saved by Notepad / PowerShell
        line = raw.split("#", 1)[0].strip()
        if not line or "=" not in line:
            continue
        key, _, value = line.partition("=")
        if value.strip():
            pairs.append(f"{key.strip()}={value.strip()}")
    return pairs


def set_ids(pairs):
    text = CONFIG.read_text(encoding="utf-8")
    newline = "\r\n" if "\r\n" in text else "\n"
    lines = text.replace("\r\n", "\n").split("\n")
    found = sections("\n".join(lines))
    for pair in pairs:
        key, _, value = pair.partition("=")
        value = value.strip()
        value = "rbxassetid://" + value if value.isdigit() else value
        if value and not ID.match(value):
            raise SystemExit(f"{key}: '{value}' não é um id (use o número ou rbxassetid://número; vazio para limpar)")
        where = next((s for s in ("Textures", "Animations") if key in found[s]), None)
        if not where:
            raise SystemExit(f"{key}: não existe em Textures nem em Animations de VfxAssets.luau")
        index = found[where][key][0]
        m = ENTRY.match(lines[index])
        lines[index] = f'{m.group(1)}{m.group(2)}{m.group(3)}"{value}"{m.group(5)}'
        print(f"set {where}.{key} = {value or '(vazio)'}")
    CONFIG.write_text(newline.join(lines), encoding="utf-8", newline="")


def main():
    args = sys.argv[1:]
    if "--set-file" in args:
        index = args.index("--set-file")
        if index + 1 >= len(args):
            raise SystemExit("--set-file precisa do caminho do arquivo (ex.: tools/vfx/ids/FireballV2.txt)")
        pairs = read_pairs(args[index + 1])
        if not pairs:
            print("nenhum id preenchido no arquivo: nada mudou")
        else:
            set_ids(pairs)
    if "--set" in args:
        set_ids(args[args.index("--set") + 1:])
    found = sections(CONFIG.read_text(encoding="utf-8"))
    if "--look" in args:
        wanted = []
        for item in args[args.index("--look") + 1:]:
            if item.startswith("--"):
                break
            wanted.append(item)
        textures = {key: value for key, (_, value) in found["Textures"].items()}
        not_ready = report_looks(textures, wanted or None)
        if not_ready:
            print(f"\nNOT READY for an art review: {', '.join(not_ready)}. Publish the unpublished textures (docs/VFX_LAB.md, Fireball V2).")
            raise SystemExit(1)
        return
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))["assets"] if MANIFEST.is_file() else []
    by_key = {entry["config_key"]: entry for entry in manifest if entry.get("config_key")}
    stand_ins = built_in()
    problems, unpublished, seen = [], [], {}

    print(f"{'':2}{'key':<18}{'state':<12}{'what the game draws now':<34}source")
    for section in ("Textures", "Animations", "Sounds"):
        print(f"-- {section}")
        for key, (_, value) in found[section].items():
            if not value:
                state = "EMPTY"
                unpublished.append(f"{section}.{key}")
                drawn = ("built-in Roblox particle (stand-in)" if key in stand_ins else "nothing: the layer is skipped") if section == "Textures" else ("no animation (Studio preview only)" if section == "Animations" else "silence")
            elif ID.match(value):
                state, drawn = "published", "the published asset, if it loads"
                if value in seen:
                    problems.append(f"{section}.{key} usa o mesmo id de {seen[value]}")
                seen[value] = f"{section}.{key}"
            else:
                state, drawn = "BAD ID", "nothing"
                problems.append(f"{section}.{key}: '{value}' não é rbxassetid://número")
            source = by_key[key]["file"] if key in by_key else ""
            print(f"  {key:<18}{state:<12}{drawn:<34}{source}")
    for entry in manifest:
        key = entry.get("config_key")
        if key and key not in found["Textures"]:
            problems.append(f"asset da biblioteca '{entry['name']}' espera a chave Textures.{key}, que não existe em VfxAssets.luau")
    report_looks({key: value for key, (_, value) in found["Textures"].items()})
    total = sum(len(found[s]) for s in found)
    print(f"\n{total - len(unpublished)} of {total} published. Unpublished: {len(unpublished)}.")
    for problem in problems:
        print("PROBLEM:", problem)
    if unpublished:
        print("Not valid for an art review until published and confirmed in Studio (tools/vfx/ReportVfxAssets.lua).")
    if problems or ("--strict" in args and unpublished):
        raise SystemExit(1)


main()

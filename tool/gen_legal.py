"""Gera lib/pages/legal_content.g.dart a partir de Terms, Privacy e DeleteAccount.razor do APP.

Uso (na pasta MOBILE):  python tool/gen_legal.py ../APP origin/dev

Os textos legais mudam pouco e precisam ser idênticos aos do site: gerar evita erro de
transcrição. Marcação inline do resultado: **negrito**, `mono`, {texto|destino}.
"""
import html
import re
import subprocess
import sys

app, ref = sys.argv[1], sys.argv[2]


def show(path):
    out = subprocess.run(["git", "-C", app, "show", f"{ref}:{path}"], capture_output=True, check=True)
    return out.stdout.decode("utf-8-sig")


info_src = show("SistemaPersonal.Shared/Models/LegalInfo.cs")
legal = dict(re.findall(r'const string (\w+) = "([^"]*)";', info_src))


def inline(s):
    s = re.sub(r"@LegalInfo\.(\w+)", lambda m: legal[m.group(1)], s)
    s = re.sub(r'<span class="mono">(.*?)</span>', r"`\1`", s, flags=re.S)
    s = re.sub(r"<strong>(.*?)</strong>", r"**\1**", s, flags=re.S)
    s = re.sub(r'<a href="([^"]*)">(.*?)</a>', lambda m: "{%s|%s}" % (m.group(2), m.group(1)), s, flags=re.S)
    s = re.sub(r"<[^>]+>", "", s)
    return re.sub(r"\s+", " ", html.unescape(s)).strip()


def blocks(src):
    body = src[src.index("<h1>"):]
    # Parser simples por tags de bloco; <ul> aninhado vira nível 2.
    result, depth = [], 0
    pattern = re.compile(r"<(h1|h2|p|ul|/ul|li|AsaasSeal)(\s[^>]*)?>", re.S)
    pos = 0
    while True:
        m = pattern.search(body, pos)
        if not m:
            break
        tag = m.group(1)
        pos = m.end()
        if tag == "ul":
            depth += 1
            continue
        if tag == "AsaasSeal":
            result.append(("seal", 0, re.search(r'Text="([^"]*)"', m.group(2)).group(1)))
            continue
        if tag == "/ul":
            depth -= 1
            continue
        if tag == "li":
            # O item vai até o próximo <li>, <ul> ou </ul> — o que vier primeiro.
            end = re.compile(r"<(li|ul|/ul)(\s[^>]*)?>").search(body, pos)
            text = inline(body[pos:end.start()].replace("</li>", ""))
            if text:
                result.append(("li", depth, text))
            pos = end.start()
            continue
        close = body.index(f"</{tag}>", pos)
        text = inline(body[pos:close])
        cls = m.group(2) or ""
        kind = "version" if "legal-version" in cls else tag
        result.append((kind, 0, text))
        pos = close
    return result


def dart(name, items):
    lines = [f"const {name} = <LegalBlock>["]
    for kind, depth, text in items:
        esc = text.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")
        lines.append(f"  LegalBlock.{kind if kind != 'li' else 'item'}('{esc}'{', depth: %d' % depth if kind == 'li' else ''}),")
    lines.append("];")
    return "\n".join(lines)


out = [
    "// GERADO por tool/gen_legal.py a partir do APP; não editar à mão.",
    f"// Fonte: Terms, Privacy e DeleteAccount.razor @ {ref}.",
    "",
    "import 'legal_block.dart';",
    "",
    dart("kTermsBlocks", blocks(show("SistemaPersonal.Shared/Pages/Legal/Terms.razor"))),
    "",
    dart("kPrivacyBlocks", blocks(show("SistemaPersonal.Shared/Pages/Legal/Privacy.razor"))),
    "",
    dart("kDeleteAccountBlocks", blocks(show("SistemaPersonal.Shared/Pages/Legal/DeleteAccount.razor"))),
    "",
]
with open("lib/pages/legal/legal_content.g.dart", "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(out))
print("ok")

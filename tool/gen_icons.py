# Gera lib/widgets/inline_icons.g.dart a partir do Icon.razor do APP.
# Uso: git -C ../APP show origin/dev:SistemaPersonal.Shared/Components/Icon.razor > /tmp/Icon.razor
#      python tool/gen_icons.py /tmp/Icon.razor lib/widgets/inline_icons.g.dart
import re, sys
src = open(sys.argv[1], encoding='utf-8').read()
body = src[src.index('new()'):]
entries = re.findall(r'\["([^"]+)"\]\s*=\s*((?:"[^"]*"\s*(?:\+\s*)?)+)', body)
out = ["// GERADO de SistemaPersonal.Shared/Components/Icon.razor (APP origin/dev). Não editar à mão:",
       "// rode o script de geração de novo se o APP ganhar ícone.",
       "const Map<String, String> kInlineIcons = {"]
for name, parts in entries:
    path = ''.join(re.findall(r'"([^"]*)"', parts))
    out.append(f"  '{name}': r\"{path}\",")
out.append("};")
open(sys.argv[2], 'w', encoding='utf-8', newline='\n').write('\n'.join(out) + '\n')
print(len(entries), 'icons')

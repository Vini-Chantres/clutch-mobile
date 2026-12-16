# Publicação nas lojas

ID nas duas lojas: `br.app.clutch` (o build de debug Android é `br.app.clutch.dev`).
Versão: `version` do `pubspec.yaml` (nome); o número do build vem do `github.run_number` no CI.

## Android

### 1. Chave de upload (uma vez)

A Play Store usa *Play App Signing*: a loja guarda a chave que assina o app e você só envia com a
**chave de upload**. Gere numa máquina sua e guarde o arquivo e as senhas num cofre — perder a chave
de upload tem conserto (pedido ao suporte do Google), mas atrasa as atualizações.

```powershell
keytool -genkeypair -v -keystore upload.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

### 2. Build local de release

Crie `android/key.properties` (fora do git, já no `.gitignore`) e copie o `upload.jks` para `android/`:

```
storeFile=upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

```powershell
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.clutch.app.br
```

Sem o `key.properties` o release assina com a chave de debug — serve para `flutter run --release`,
não sobe na loja. Sem `API_BASE_URL` em HTTPS o app de release não abre (trava do `Env`).

### 3. CI (`.github/workflows/mobile.yml`)

- PR para `dev`: analyze + testes.
- Push em `main` ou disparo manual: também gera o `.aab` assinado como artefato do run (14 dias).

Secrets do repositório (Settings → Secrets and variables → Actions):

| Secret | Valor |
|---|---|
| `ANDROID_UPLOAD_KEYSTORE_BASE64` | `[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload.jks"))` |
| `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | senha do keystore |
| `ANDROID_UPLOAD_KEY_ALIAS` | `upload` |
| `ANDROID_UPLOAD_KEY_PASSWORD` | senha da chave |

Variáveis opcionais: `API_BASE_URL` (padrão `https://api.clutch.app.br`) e `RUNNER_LABELS`.

**Runner próprio:** as Actions hospedadas não estão disponíveis na conta. Registre um runner para o
`clutch-mobile` como foi feito no APP (`.github/workflows/README.md` do APP, seção "Runner próprio"),
numa pasta separada, e crie a variável `RUNNER_LABELS` = `["self-hosted","Linux","X64","pc"]`.
O workflow instala Flutter, JDK 17 e Android SDK sozinho na primeira execução (fica em cache).

### 4. Primeira publicação

O primeiro `.aab` sobe à mão no Play Console (Produção ou Teste interno); a partir daí, também à mão
a cada versão, com o artefato do CI.

## iOS

Precisa de conta Apple Developer e de um Mac (ou runner macOS). No Mac:

```bash
flutter build ipa --release --dart-define=API_BASE_URL=https://api.clutch.app.br
```

No Xcode, em *Signing & Capabilities*, escolha o time; a capability *Associated Domains* já está no
`Runner.entitlements`. O envio é pelo Transporter ou pelo próprio Xcode.

## Deep links (App Links / Universal Links)

O app já abre estes links quando o domínio confirma que o app é dele:
`/reset-password`, `/verify-email`, `/c/{código}`, `/assinatura/retorno`, `/planos` e
`/endurance/conexoes` (volta do Garmin), em `clutch.app.br` e `hml.clutch.app.br`.

A confirmação são dois arquivos servidos pelo **site** (APP), em cada domínio — por isso ainda não
foram publicados (a migração não altera o APP):

`https://clutch.app.br/.well-known/assetlinks.json`

```json
[{
  "relation": ["delegate_permission/common.handle_all_urls"],
  "target": {
    "namespace": "android_app",
    "package_name": "br.app.clutch",
    "sha256_cert_fingerprints": ["<SHA-256 da chave de assinatura do app, no Play Console → Integridade do app>"]
  }
}]
```

`https://clutch.app.br/.well-known/apple-app-site-association` (sem extensão, `application/json`)

```json
{
  "applinks": {
    "details": [{
      "appIDs": ["<TEAM_ID>.br.app.clutch"],
      "components": [
        { "/": "/reset-password" }, { "/": "/verify-email" }, { "/": "/c/*" },
        { "/": "/assinatura/retorno" }, { "/": "/planos" }, { "/": "/endurance/conexoes" }
      ]
    }]
  }
}
```

Sem esses arquivos os links continuam abrindo o site, como hoje.

## Decisão pendente antes da loja

**Compra dentro do app.** Apple e, em vários casos, o Google exigem o sistema de compra da própria
loja para assinatura digital vendida dentro do app. O app replica o checkout da AbacatePay do APP.
Opções: manter (risco de reprovação), esconder a compra no app e vender só pelo site, ou integrar a
compra da loja.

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

## Compra dentro do app

O app vende a assinatura pela loja do aparelho (menu Assinatura); o site segue com a AbacatePay.
As regras estão em `docs/payments.md` da API. A compra só aparece quando a API tem as chaves da loja
**e** os produtos estão ativos nela.

### Produtos (iguais nas duas lojas)

| Plano | Id do produto (trocar o final por `semiannual` e `annual`) | Mensal | Semestral | Anual |
|---|---|---:|---:|---:|
| Treino com IA | `clutch.student_ai_training.monthly` | R$ 39,90 | R$ 225,04 | R$ 406,98 |
| Dieta com IA | `clutch.student_ai_diet.monthly` | R$ 39,90 | R$ 225,04 | R$ 406,98 |
| Treino e dieta com IA | `clutch.student_ai_complete.monthly` | R$ 65,90 | R$ 371,68 | R$ 672,18 |
| Profissional | `clutch.professional_10.monthly` | R$ 49,90 | R$ 281,44 | R$ 508,98 |
| Profissional ilimitado | `clutch.professional_unlimited.monthly` | R$ 79,90 | R$ 450,64 | R$ 814,98 |

São os preços do site em 21/12/2026: confira em Admin → Planos antes de cadastrar. A App Store só
aceita os preços da lista dela, então alguns centavos podem mudar. Venda só no Brasil: o app ignora
produto que não esteja em reais.

### Google Play

1. Play Console → perfil para pagamentos (conta de comerciante) da empresa.
2. Envie um `.aab` com este código ao teste interno: os produtos só podem ser criados depois disso.
3. Monetizar → Assinaturas: crie os 15 produtos, cada um com **um** plano básico de renovação
   automática no período certo (1 mês, 6 meses, 1 ano). Nos 6 profissionais, adicione uma oferta de
   teste grátis de 7 dias para novos clientes.
4. Google Cloud: ative a *Google Play Android Developer API*, crie uma conta de serviço e uma chave
   JSON. No Play Console → Usuários e permissões, convide o e-mail dela com acesso a dados financeiros
   e a gerenciar pedidos e assinaturas. `client_email` e `private_key` vão para a API.
5. Avisos: crie um tópico no Pub/Sub, dê o papel de publicador a
   `google-play-developer-notifications@system.gserviceaccount.com`, crie uma assinatura *push* para
   `https://api.clutch.app.br/api/billing/webhooks/google-play?webhookSecret=<segredo>` e informe o
   tópico em Monetizar → Configuração.
6. Cadastre testadores de licença: eles compram sem pagar, com renovação acelerada.

### App Store

1. App Store Connect → Contratos: assine o de apps pagos e preencha banco e impostos.
2. Crie dois grupos de assinaturas, **Aluno** e **Profissional**, com os produtos acima; dentro do
   grupo, o plano maior fica no nível mais alto. Nos profissionais, oferta introdutória grátis de 7 dias.
   Não ative o Compartilhamento Familiar.
3. Usuários e acesso → Integrações → Compra no app: gere a chave `.p8`. Issuer ID, Key ID e o
   conteúdo do arquivo vão para a API.
4. Informações do app → App Store Server Notifications, **versão 2**, em produção e sandbox:
   `https://api.clutch.app.br/api/billing/webhooks/app-store?webhookSecret=<segredo>`.
5. No Xcode, adicione a capability *In-App Purchase*. A primeira assinatura vai para revisão junto com
   uma versão do app.

### Conferir antes de publicar

Com um testador, em cada loja: comprar, subir de plano, cancelar, restaurar em outro aparelho e pedir
estorno. A cada passo, conferir em Assinatura no app e no site.

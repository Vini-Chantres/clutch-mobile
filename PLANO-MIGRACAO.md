# Plano de migração — APP (Blazor) → Flutter

Referência: `clutch-app` em `origin/dev` @ `efb806a` (01/12/2026).

## Critérios de aceite

1. **Só replicar.** Nada muda no APP nem na API. Se algo só funcionar mudando um dos dois, a tarefa para e vira
   uma decisão do usuário.
2. **Mesmas lógicas e páginas** do app nativo atual (MAUI), com o mesmo texto, as mesmas validações e as mesmas
   mensagens de erro.
3. **Roda em Android e iOS.**
4. **Consome a mesma API**, sem rota nova.

## Princípios de interação (pedido de 02/12/2026)

Os 12 princípios clássicos de animação e as leis de UX de Fitts, Hick, Miller, Doherty, Postel e Jakob guiam
**como** cada tela é implementada. Eles nunca mudam **o que** a tela tem: conteúdo, ordem e fluxo continuam iguais
ao APP (critério 1).

| Princípio | Como entra no código |
|---|---|
| **Fitts** | alvo de toque de no mínimo 48 dp (o APP usa 44 px); a ação principal fica na zona do polegar quando o APP já a põe no rodapé |
| **Hick** | nenhuma escolha a mais além do que o APP oferece; o que o APP agrupa (submenus) continua agrupado |
| **Miller** | listas longas seguem a paginação e o agrupamento do APP; números em blocos (`Pager`, cards) |
| **Doherty** | resposta visual em até 400 ms: `Skeleton` na carga, botão em estado "Salvando..." no mesmo quadro do toque |
| **Postel** | entrada tolerante (vírgula ou ponto no decimal, espaços aparados, e-mail sem diferença de caixa), saída exatamente no formato que a API espera |
| **Jakob** | gestos e padrões nativos de cada plataforma: voltar do Android, arrastar da borda no iOS, teclado numérico em campo de número |
| **Animação** (temporização, easing, antecipação, continuação, arco, ação secundária, exagero contido, encenação) | durações de 150 a 300 ms nos tokens `AppMotion`, sempre com `Curves.easeOutCubic`/`easeInOutCubic`, nunca linear; gaveta entra da direita como no APP; leve escala de 0,98 ao tocar no botão (já está no APP); tudo desligado quando o sistema pede "reduzir movimento" |

## Escopo

- **Entra:** as 67 páginas de `SistemaPersonal.Shared/Pages`, que são exatamente o que o app MAUI mostra hoje
  (`MainPage.xaml` → `Routes` do Shared, abrindo em `/inicio`). Todas estão em
  `lib/routing/route_table.dart`, com os mesmos papéis do `[Authorize]`. `/auth/external-callback` fica registrada,
  mas sem uso, pelo motivo do login social.
- **Fica de fora:** as 7 páginas de `SistemaPersonal.Web/Pages` (`/`, `/ia`, `/personal`, `/aluno`,
  `/nutricionista`, `/precos`, `/duvidas`). Elas são o site público com SEO e não estão no app nativo.
- **Login social (Google/Apple):** o MAUI responde "indisponível neste aplicativo"
  (`MauiExternalAuthLauncher.IsSupported = false`). O Flutter replica isso: os botões não aparecem. Fazer o login
  social funcionar no celular exige uma URL de retorno nova na API, então fica fora deste plano.

## Pilha técnica

Cada pacote substitui uma peça que já existe no APP. Nenhum é adicionado "para depois".

| No APP (Blazor/MAUI) | No Flutter | Observação |
|---|---|---|
| `Router` + `[Authorize(Roles)]` | `go_router` com `redirect` por papel | as mesmas rotas (`/alunos/:studentId/treinos`…) |
| `AuthState` (singleton + evento `Changed`) | `ChangeNotifier` + `provider` | correspondência 1:1 com os singletons de hoje |
| `HttpClient` + `AuthMessageHandler` | `dio` + `QueuedInterceptor` | Bearer, refresh **serializado** (a API rotaciona o refresh e derruba a família se ele for reusado), retry único, 402 → `BillingGate`, `Accept-Language` |
| `AssessmentActingHandler` | interceptor do `dio` | cabeçalho `X-Clutch-Retroativa` |
| `ApiCall` (envelope `{data}`/`{error}`) | `api_call.dart` | as mesmas mensagens: "Não foi possível conectar ao servidor.", "O servidor demorou para responder.", "Resposta inesperada do servidor.", "Operação não permitida."; 204 e corpo vazio contam como sucesso |
| `Models/*.cs` (records) | `json_serializable` | gerado, para não errar nome de campo à mão |
| `SecureStorageSessionStore` | `flutter_secure_storage` | sessão nativa: o refresh vai no corpo, nunca por cookie |
| `PreferencesWorkoutDraftStore`, `ExerciseLanguageStore` | `shared_preferences` | treino em andamento mora no aparelho |
| `MauiHapticAlert` / `MauiRestNotifier` | `HapticFeedback` + `flutter_local_notifications` | alerta do fim do descanso com a tela bloqueada |
| `app.css` (tokens, 2 temas) | `ThemeData` claro/escuro + `ThemeExtension` com os tokens | os hex só existem no arquivo de tema |
| Inter / JetBrains Mono em `wwwroot/fonts` | as mesmas fontes como asset | sem CDN, o app roda offline |
| `Icon.razor` (Iconoir) | os mesmos SVGs + `flutter_svg` | |
| Gráficos em SVG (`PerfChart`, `Sparkline`, `VolumeChart`, `FinanceCharts`) | `CustomPainter` | desenho igual, sem lib de gráfico |
| `mesa3d.js` + three.js r128 | `webview_flutter` com o mesmo `mesa3d.js` local | reescrever em Flutter só se a webview não servir |
| `image-resize.js` / `ImageUpload` | `image_picker` (`maxWidth`) | o servidor continua gerando as derivadas |
| `share-card.js` | `RepaintBoundary` → PNG + `share_plus` | |
| Checkout AbacatePay, Garmin OAuth, links externos | `url_launcher` | o mesmo comportamento do MAUI hoje |
| `ViaCepClient` | chamada direta com `dio` | timeout de 8 s, como hoje |

## Ambientes

O endereço da API entra no build com `--dart-define=API_BASE_URL=...`, como o `ClutchApiBaseUrl` do MAUI.

- `dev`: `http://10.0.2.2:5096` no emulador Android e `http://localhost:5096` no simulador iOS
- `hml` / `prd`: as URLs HTTPS que os workflows do APP já usam. Release sem HTTPS **não compila**, como no MAUI.

Branches: feature → PR para `dev` → `hml` → `main` (PRD). **Um PR por fase.**

## Fases

Cada fase termina com o app rodando no emulador Android, as páginas da fase conferidas lado a lado com o site em
390 px nos dois temas, e um PR para `dev`.

### F0 — Fundação
Projeto Flutter (`br.app.clutch`, Android + iOS), ambientes, tema com tokens e fontes, ícones, componentes base
(botão, campo, card, chip, `Skeleton`, `EmptyState`, `Pager`, `SideDrawer`, confirmação, `PeriodFilter`), shell
(`MainLayout`, `NavMenu`, `ThemeToggle`, `NotificationBell`) e roteamento com guarda por papel.

### F1 — Rede e autenticação
Cliente da API, interceptor de auth/refresh/402, sessão segura, `TermsAcceptanceGate`.
Páginas: `/login`, `/register`, `/esqueci-minha-senha`, `/reset-password`, `/verify-email`, `/c/{Code}`,
`/termos`, `/privacidade`.
**Testes:** o refresh concorrente faz uma única chamada; 401 sem refresh limpa a sessão; o envelope e as
mensagens de erro saem iguais ao `ApiCall`.
**Feito** (PR da F1). Na F10: abrir no app os links dos e-mails (`/reset-password?token=`,
`/verify-email#code=`, `/c/{Code}`), que exigem App Links/Universal Links no domínio. Até lá, esses links
abrem o site, e no app o código é digitado.

### F2 — Início, perfil e vínculos
`/inicio` (painéis de aluno, personal, nutricionista e gestor, cupons, playlist), `/perfil`, `/configuracoes`,
`/notificacoes`, `/vinculos`, `/meu-personal`, `/meu-nutricionista`, `/treino-e-dieta`, `/academias`, `/gestao`,
`/pacientes`, `/profissionais`, `/profissionais/{id}/avaliacoes`, `/noticias`, `/noticias/{id}`.
**Feito** (PR da F2), junto com o sino de notificações e os contadores do menu. `/academias` e `/gestao` seguem
com o papel desligado, como no APP. Ficam para a F3: o card rico do treino de hoje (foto, tempo, mapa muscular), o
card "Em andamento" e o desenho das anilhas na aba Conquistas do início; e o descarte do treino em andamento ao
excluir a conta. "Baixar meus dados" abre a folha de compartilhar do celular; a foto de perfil vem só da galeria.

### F3 — Treino (a maior)
`/treinos`, `/treinos/{id}`, `/treinar/{routineId}` (1.826 linhas: cronômetro, descanso, séries, circuitos,
rascunho no aparelho, `ActiveWorkoutBar`), `/historico`, `/estatisticas`, `/evolucao`, `/evolucao/treinos`,
`/conquistas`, `/biblioteca-treinos`, `/treinos-padrao`, `/alunos` (`PersonalPlans`), `/alunos/{id}/treinos`,
`/alunos/{id}/evolucao`, `/alunos/{id}/estatisticas`, `/alunos/{id}/historico`; `PlanBuilder`, `PlanManager`,
`ExercisePicker`, `WorkoutShareSheet`.
**Testes:** a lógica pura de `TrainingVolume`, `SetTypes`, `TrainingMethods`, `SessionCircuits` e
`WorkoutDraft`, portada junto com os testes do APP que já cobrem essas regras.
**Feito** (PR da F3). Fora do APP de propósito: sem arrastar e soltar (rotinas, cards, pastas) — "Mover" e as
setas cobrem; vídeo do exercício abre no player do sistema; notificação do fim do descanso só é agendada com o app
em segundo plano; forja e anilhas sem as faíscas/brilho do CSS. `flutter_local_notifications` fica na 22.x porque a
23 exige o Android SDK 37, que o SDK do MAUI (em Program Files) ainda não tem.

### F4 — Dieta
`/dieta` (e as variantes de aluno, paciente e admin), `/dietas-padrao`, `DietEditor`, `DietMesa` (3D),
`FoodSearchSheet`, `MealLogForm`, `HouseholdMeasure`.
**Feito** (PR da F4). A mesa 3D roda o mesmo `mesa3d.js` do APP num `WebView` (`webview_flutter`), com o
three.js r128 vendorizado em `assets/mesa3d/` — nada de CDN, o app abre offline. Busca de alimento e troca abrem
como folha de baixo (o padrão do celular no APP). `roundHalfEven` (o `Math.Round` do .NET) passou para
`app/format.dart`, único para perfil, alunos e editor da dieta.

### F5 — Avaliação
`/avaliacao` (e as variantes de aluno e paciente), `/avaliacao/presencial` (fluxo presencial com as 10 seções),
`/avaliacao/{id}/apresentacao`, `/autoavaliacao`, comparação, comentários, download do laudo em PDF.
**Feito** (PR da F5), com o enquadramento da foto do APP `7f6d02e` (`PhotoCropper`). Diferenças: a foto enquadrada
sai em PNG (o `dart:ui` só codifica PNG; a API regrava tudo em WebP); "baixar PDF" abre a folha de compartilhar do
sistema; a presencial só tem o layout de celular (sem menu lateral, duas colunas nem atalhos de teclado físico); a
autoavaliação abre direto a câmera, as fotos extras da presencial vêm da galeria. Os rascunhos (presencial em
camelCase, autoavaliação em PascalCase, como o APP grava) passam do site para o app e vice-versa.

### F6 — Agenda e solicitações
`/agenda`, `/solicitacoes`.
**Feito** (PR da F6). Os badges de Consultas e Solicitações viram um `PendingCounts` só (dois números separados,
como no APP). Diferenças: o `datetime-local` vira o seletor de data e depois o de hora do sistema; na agenda os
filtros e cartões empilham no celular; o `Appointment` do início passa a ser o da agenda (sem classe duplicada).

### F7 — Endurance e Plano IA
`/endurance`, `/endurance/{tab}`, `/endurance/atividades/{id}`, `/endurance/treino/...`,
`/endurance/biblioteca/...`, `/plano-ia`.
**Feito** (PR da F7), com o treino feito no app do APP `9f5055e` (`/endurance/executar/{id}`, nova rota na
tabela: 68 páginas). Pacotes novos: `geolocator` e `wakelock_plus` (corrida com GPS e tela acesa) e `file_picker`
(enviar o .fit). Diferenças: o GPS só funciona com o app na tela, como a `dev` do APP — o GPS com tela apagada
(APP #218) entrou na F9; a volta do Garmin (OAuth) cai no site, porque o
app ainda não tem deep link próprio; gráficos da atividade com toque/arraste no lugar do hover; datas pelo seletor do
sistema. `SaChip` e o `AiPlanRequestSummary` ficaram únicos (autoavaliação/plano IA e histórico do plano).

### F8 — Assinatura e financeiro
`/planos`, `/assinatura`, `/assinatura/retorno`, `/financeiro`, `/financeiro/meu`.
**Feito** (PR da F8), com o APP `20ef4c8` (escolher um plano na Nova cobrança; referência APP `0efd37c`). `BillingApi`
e `FinanceApi` completas, com os métodos de admin que a F9 usa. Diferenças: o checkout da AbacatePay abre no navegador
externo e o app vai sozinho para `/assinatura/retorno` (o retorno do gateway aponta para o site — deep link na F10);
PIX copia pela área de transferência; CSV pela folha de compartilhar; tabelas viram cartões no celular. Entrou a regra do
APP que manda o profissional sem plano para `/planos` ao entrar (faltava no shell). **Antes da loja (F10):** Apple, e
em vários casos o Google, exigem a compra da própria loja para assinatura digital vendida no app — decidir.

### F9 — Admin
`/admin/users`, `/admin/users/{id}`, `/admin/exercises`, `/admin/alimentos`, `/admin/gyms`, `/admin/lojas`,
`/admin/planos`, `/admin/cupons`, `/admin/noticias`, `/admin/playlist`, `/admin/avaliacoes-profissionais`,
`/admin/relogios`, `/admin/comissao`.

**Feito** (branch `feat/f9-admin`). As 12 telas, menos `/admin/gyms`, que segue desligada como no APP. Contas com
retroativa pela F5; exercícios e alimentos com importação (modelo baixado pela folha de compartilhar); planos, cupons,
lojas e playlist com imagens da galeria; notícias, eventos de relógio e comissão. Tabelas viram cartões no celular.
Corrigidos dois erros de leitura anteriores: `Food.synonyms` (a API manda lista) e `FoodImportFailure.item` (texto).

### F10 — Lojas e CI
Build Android assinado, build iOS (precisa de Mac e conta Apple), workflow no runner próprio.
Actions hospedadas pelo GitHub não estão disponíveis na conta.

**Feito no código** (branch `feat/f10-lojas`; passo a passo em `docs/LOJAS.md`):
- Release Android assina com a chave de upload de `android/key.properties` (sem ele, chave de debug).
- `.github/workflows/mobile.yml`: analyze + testes no PR para `dev`; `.aab` assinado no push em `main`/manual,
  pelo `RUNNER_LABELS` como no APP. Fica faltando: registrar o runner e criar os secrets `ANDROID_UPLOAD_*`.
- App Links/Universal Links para `/reset-password`, `/verify-email`, `/c/{código}`, `/assinatura/retorno`,
  `/planos` e `/endurance/conexoes` (volta do Garmin), em `clutch.app.br` e `hml.clutch.app.br`. Conferido no
  emulador com o link `/c/…` abrindo o cadastro. Só valem depois do `assetlinks.json` e do
  `apple-app-site-association` no site (APP), que dependem da chave do Play Console e do Team ID da Apple.
- Ícone, nome "CLUTCH" e tela de abertura iguais aos do MAUI (fundo `#3A332E`), gerados de
  `tool/gen_brand_png.py`; antes era o padrão do Flutter.
- iOS: `Runner.entitlements` com Associated Domains; o build continua dependendo de Mac e conta Apple.

## Decisões em aberto (do usuário)

1. **ID `br.app.clutch`:** se o app MAUI já está publicado com esse ID, o Flutter entra no lugar dele na loja como
   atualização. A alternativa é um ID novo, que vira outro app na loja. Proposta: usar o mesmo ID.
2. **Mac para iOS:** sem macOS, o iOS só compila na F10. Até lá, o código é multiplataforma mas só é testado no
   Android.
3. **Páginas novas no APP durante a migração:** a referência é congelada em `efb806a`. O que entrar na `dev` do APP
   depois disso vai para uma lista e entra no fim de cada fase.
   Lista (conferida em 05/12/2026, APP `6bc069f`):
   - `7f6d02e` enquadrar a foto antes de enviar (`PhotoCropper`, `photo-crop.js`): portado na F5.
   - `9f5055e` treino de endurance feito no app e "Enviar para o relógio" (`EnduranceRun`): portado na F7.
   - `20ef4c8` escolher um plano na Nova cobrança (`FinanceNewCharge`): portado na F8 (APP `0efd37c`, 07/12).
   - `b2fb4ec` Meus alunos compacto com atendimento, Início com 5 atividades, página `/atividades`, ⋯ nos planos
     (prompt 13): portado na F9 (APP `6f95c50`, 09/12).
   - `5f872e0` "Abrir" do Revisar seções na presencial já feita: portado na F9.
   - `391245e` busca de exercício que perdoa erro de digitação (`TextKey.FuzzyRank`) e `ff28ee5` trocar exercício
     com uma rolagem só (até 90% da altura): portados em 10/12 (APP `3a6057f`).
   - `30c273f` + `646dfb9` GPS com a tela apagada (serviço em primeiro plano no Android, modo de fundo no iOS) e
     distância com vírgula: portado na F9; o GPS em segundo plano só foi testado com mocks.

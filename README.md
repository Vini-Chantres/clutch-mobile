# clutch-mobile

App nativo do CLUTCH em Flutter (Android e iOS), replicando o APP (Blazor) e consumindo a mesma API.
O plano em fases e as regras da migração estão em [PLANO-MIGRACAO.md](PLANO-MIGRACAO.md).

Fluxo: branch -> PR para `dev` -> `hml` -> `main` (PRD).

## Rodar

```powershell
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5096
```

- Sem `API_BASE_URL`, vale `http://10.0.2.2:5096` (a API local vista pelo emulador Android).
  No simulador iOS, passe `http://localhost:5096`.
- Build release exige `https://`.

## Verificar

```powershell
flutter analyze
flutter test
```

## Estrutura

- `lib/theme` — tokens do `app.css` (claro e escuro), tema, tempos de animação
- `lib/widgets` — componentes base (botão, campo, chip, card, aviso, skeleton, pager, gaveta, confirmação)
- `lib/layout` — `MainShell` (faixa + menu por papel), `AuthLayout`, `LegalLayout`
- `lib/routing` — as 67 páginas do APP com papéis e layout, e a guarda de rotas
- `assets/` — fontes Inter e JetBrains Mono (ttf convertido do woff2 do APP) e ícones Iconoir
- `tool/gen_icons.py` — gera `lib/widgets/inline_icons.g.dart` a partir do `Icon.razor` do APP

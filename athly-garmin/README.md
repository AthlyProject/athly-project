# Athly para Garmin (Connect IQ)

App de relógio que coloca os treinos planejados da Athly na lista **Treino › Treinos** do Garmin,
como treinos nativos: o player de treino da própria Garmin roda aquecimento, tiros com alvo de
pace, repetições e volta à calma.

> Por que um app Connect IQ e não a Training API da Garmin (calendário do Garmin Connect)? A Garmin
> pausou novos acessos ao Connect Developer Program na primavera de 2026, sem data para reabrir.

```
Relógio (este app) ──GET /connect-iq/manifest──────────► backend ── treinos dos próximos 7 dias
                   ──GET /connect-iq/workouts/:id/fit──►         ── FIT gerado de workouts.segments
                   ◄── PersistedContent grava o treino na lista nativa do relógio
App iOS ──POST /connect-iq/pairings/claim {código}──► backend   (pareamento por código de 8 dígitos)
```

- **Pareamento**: na primeira abertura o relógio mostra um código; o atleta digita em
  Athly › Perfil › Integrações › Garmin. O relógio recebe um token próprio (não é o JWT do app).
- **Sincronização**: sempre que o app abre no relógio. Treinos novos ou alterados são baixados,
  os que saíram do plano são apagados. Não há sincronização em segundo plano: a Garmin não deixa
  baixar treino FIT em background.
- **Limites**: no máximo 7 treinos do app no relógio (a memória de treinos é pequena e dividida
  com os treinos do próprio atleta). No iPhone, o Garmin Connect precisa estar rodando.
- Corridas feitas com esses treinos voltam para a Athly pelo campo de dados (`field/`, com rota e
  resultado de cada passo) ou, sem ele, pelo Garmin Connect → Apple Health (sem rota). Nos dois
  casos o app abre o pop-up de corrida detectada.

## Estrutura

| Caminho | Conteúdo |
|---|---|
| `manifest.xml` | App `watch-app`, API mínima 3.1.0, permissões `Communications` + `PersistedContent`, relógios suportados |
| `source/` | `SyncManager` (sincronização), `SyncPlanner` (diff puro), `PairingController`, telas, glance |
| `test/` | Testes unitários Monkey C (`(:test)`) |
| `resources*/` | Textos em inglês (padrão), português (`resources-por`) e alemão (`resources-deu`) |
| `spike/` | Phase 0: fixtures FIT, servidor de teste e app de spike para medir os relógios reais |
| `field/` | Campo de dados (outro app Connect IQ): grava e envia a corrida feita — ver abaixo |

Backend: `athly-backend/src/modules/connect-iq/`. App iOS: `athly-ios/AthlyRunner/Views/Profile/GarminConnectView.swift`.

## Pré-requisitos

1. [Connect IQ SDK Manager](https://developer.garmin.com/connect-iq/sdk/) (macOS). Instale o
   **SDK 9.2.0** (FR570/FR970 são API 6.0) e os dispositivos que vai testar (`fr165`, `fr57042mm`,
   `fr57047mm`, `fr970`, ...). O download dos dispositivos pede login Garmin.
   Os IDs têm o tamanho da caixa: o Forerunner 570 é `fr57042mm` ou `fr57047mm` (não existe `fr570`).
2. VS Code com a extensão **Monkey C** (Garmin) e um JDK.
3. Coloque o `bin` do SDK no PATH (no `~/.zshrc`; acompanha o SDK escolhido no SDK Manager):

   ```zsh
   export PATH="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")bin:$PATH"
   ```

O código compila no nível de checagem de tipos mais rígido: use `-l 3 -w` ao compilar para não
deixar regredir.

### Chave do desenvolvedor (uma vez)

Todas as versões publicadas na loja precisam ser assinadas com a **mesma** chave; perder a chave
obriga a criar outro app na loja. Gere fora do repositório e guarde um backup (gerenciador de senhas):

```bash
mkdir -p ~/.garmin
openssl genrsa -out ~/.garmin/athly_ciq.pem 4096
openssl pkcs8 -topk8 -inform PEM -outform DER -in ~/.garmin/athly_ciq.pem -out ~/.garmin/athly_ciq.der -nocrypt
```

`*.der` e `*.pem` estão no `.gitignore`.

## Rodar no simulador

1. Suba o backend local (`cd athly-backend && npm run dev`, porta 4000). Builds de debug usam
   `http://localhost:4000` (`source/Config.mc`).
2. Compile e rode:

```bash
cd athly-garmin
monkeyc -f monkey.jungle -d fr165 -o bin/athly.prg -y ~/.garmin/athly_ciq.der
connectiq &                       # abre o simulador
monkeydo bin/athly.prg fr165
```

3. O relógio mostra o código; confirme com o app iOS (ou com
   `curl -X POST localhost:4000/connect-iq/pairings/claim -H "Authorization: Bearer <JWT>" -H 'Content-Type: application/json' -d '{"code":"12345678"}'`).

No simulador, **Settings › Use Device HTTPS Requirements** precisa ficar desligado para `http://localhost`.
Ligue quando testar contra uma URL HTTPS: é assim que o relógio de verdade se comporta.

## Testes unitários

```bash
monkeyc -f monkey.jungle -d fr165 -o bin/test.prg -y ~/.garmin/athly_ciq.der --unit-test
connectiq &
monkeydo bin/test.prg fr165 -t
```

Cobrem `DateFmt`, `SyncPlanner`, `ErrorMap` e a leitura do envelope de erro (`Api.status`).

## Rodar no relógio (sideload)

O relógio faz as requisições **pelo celular** e exige HTTPS com certificado válido, então
`localhost` não serve. Use produção ou um túnel para o backend local:

```bash
brew install cloudflared
cloudflared tunnel --url http://localhost:4000      # imprime https://<algo>.trycloudflare.com
```

Troque a URL de debug em `source/Config.mc`, compile para o modelo do relógio e copie o `.prg`
para `GARMIN/APPS` (relógios usam MTP: no Mac, use o [OpenMTP](https://openmtp.ganeshrvel.com/)):

```bash
monkeyc -f monkey.jungle -d fr970 -o bin/athly-fr970.prg -y ~/.garmin/athly_ciq.der
```

## App único (`app/`) — substitui o app de treinos e o campo de dados

Um só app Connect IQ (`watch-app`, **mesmo ID** do app de treinos 1.x: instalar por cima mantém o
pareamento). Versão 2.x: o backend usa isso para saber que o relógio envia corridas
(`ConnectIqDeviceModel.uploadsRuns`).

```
Menu: treinos da semana · Corrida livre · Corridas · Sincronizar · Lista de treinos Garmin · Desconectar
Sync: GET /connect-iq/manifest → GET /connect-iq/workouts/:id/plan (JSON, por rev)
      + FIT para Treino › Treinos só com a opção "Lista de treinos Garmin" ligada
Treino: Player (WorkoutPlan.expand + Player) · RunSession (ActivityRecording + GPS + FC, 1 Hz)
        → FIT normal no Garmin Connect, uma volta por passo · Recorder → RunQueue
Salvar: UploadView envia na hora (POST /connect-iq/activities + parts, com workoutId)
        sobrou fila → UploadService a cada 5 min
```

- **Antes de começar**: nome, número de passos e duração estimada do treino, e o GPS. START sem GPS
  só avisa; um segundo START começa assim mesmo.
- **Tela da corrida**: nome do passo ("400m forte 3/6"), quanto falta, pace de agora com a régua da
  faixa, FC e pace médio do passo. Anel da borda verde no alvo, vermelho lento, azul rápido. Nos
  últimos 10 s/100 m o próximo passo aparece em amarelo. Cima/baixo: médias, zonas, cadência, tempo
  e distância totais.
- **Três medidas de pace**: o número grande é a velocidade atual (média de ~3 s, arredondada para
  5 s/km, `LivePace`; sem ela, a média de 10 s); anel e régua usam a média de 10 s e ficam apagados
  ("Ajustando") nos primeiros 10 s do passo; a vibração usa a média de 30 s. O número e a cor podem
  discordar por alguns segundos depois de uma mudança de ritmo.
- **Passo novo**: por 4 s a tela mostra nome, duração, alvo e a orientação do treinador (`notes`).
- **Corrida livre**: volta automática a cada km, com a parcial na tela por 5 s.
- **Botões**: START inicia; durante a corrida, START pausa e abre Retomar / Salvar / Descartar
  (descartar pede dois toques). BACK/LAP avança o passo (obrigatório em passo aberto) ou marca
  volta numa corrida livre. Depois de começar, toque na tela e deslizar para o lado não fazem nada
  (suor, chuva, manga); deslizar na vertical troca de página.
- **Vibrações**: passo novo longo-curto · acelere três curtos · segure um longo · 5 s/50 m para o fim
  do passo um curto · treino concluído dois longos · km fechado ou pausa esquecida dois médios.
- **Avisos de pace**: fora da faixa por 10 s, repetindo a cada 30 s; não valem nos primeiros 15 s do
  passo. **De FC**: fora da faixa por 20 s, repetindo a cada 60 s; não valem no primeiro minuto,
  porque a FC demora a responder. Usa `minBpm`/`maxBpm` da Athly; sem eles, a zona do perfil Garmin.
- **Pausa**: vibra a cada minuto (até 10 vezes) enquanto a corrida estiver pausada.
- **Fim**: ao concluir o treino a tela oferece salvar (START) ou continuar (BACK, ou espere 20 s).
  Depois de salvar, mostra distância, tempo, pace e quantos passos com alvo ficaram na faixa (pela
  média do passo).
- **Corrida interrompida**: a cada minuto e a cada volta o `RunCheckpoint` guarda a corrida. Se o app
  fechar no meio, a próxima abertura oferece enviar à Athly ou descartar; começar outra corrida sem
  responder põe a interrompida na fila. Vale para a Athly, não para o FIT da Garmin.
- **Menu Corridas**: envia na hora o que ficou no relógio e pergunta à Athly
  (`GET /connect-iq/activities/status?ids=…`) a situação das 5 últimas corridas: "A enviar",
  "Aguardando o app" (chegou, falta confirmar no iPhone), "Salva: <treino>", "Salva como corrida
  livre", "Ignorada no app". Sem celular, mostra a última situação conhecida.
- **Player da Garmin**: com a lista ligada, o treino também abre no player nativo — mas essa corrida
  não é enviada à Athly (volta pelo Apple Health ou importando o FIT).

```bash
cd athly-garmin
make app-build DEVICE=fr970   # sobe a versão (2.0.N+1) e gera app/bin/athly.prg → GARMIN/APPS
make app-iq                   # app/bin/athly.iq para a Connect IQ Store
connectiq &
make app-test DEVICE=fr165    # testes unitários no simulador
```

A versão instalada aparece no título do menu do relógio ("Athly 2.0.4") e no log
(`GARMIN/APPS/LOGS/ATHLY.TXT`, criado vazio pelo cabo para ligar o log). `make app-iq` não sobe a
versão: rode `make app-build` antes de gerar o pacote da loja.

No simulador: **Simulation › FIT Data › Playback** de um FIT real alimenta GPS, distância e FC para
testar o player. Ainda a confirmar no relógio: mapeamento dos botões (touch × botões), alertas e
memória nos modelos com 512 KB (FR255/FR255S). Depois do teste, `source/`, `test/`, `resources*` e
`field/` podem ser apagados (Fase 6).

## Campo de dados (`field/`)

App Connect IQ separado (tipo `datafield`, API mínima 5.0.0, mesmos relógios). O atleta adiciona o
campo a uma tela da atividade Corrida; ele roda dentro do player de treino nativo.

```
Campo (compute 1 Hz) ── GPS a cada 2 s → blocos de 400 pontos (13 B cada) no Storage
                     ── onWorkoutStepComplete / onTimerLap → uma volta por passo
                     ── onTimerReset → cabeçalho + fila (máx. 3 corridas)
Background (onActivityCompleted ao salvar + a cada 5 min enquanto houver fila)
   POST /connect-iq/activities              cabeçalho → resposta diz quais blocos já chegaram
   POST /connect-iq/activities/:id/parts    um bloco por request, em base64
App iOS: GET /connect-iq/activities → pop-up de corrida detectada → vincular / corrida livre / ignorar
   POST /connect-iq/activities/:id/resolve
```

- **Tela**: pace médio de 30 s. Com alvo de velocidade no passo, o rótulo mostra a faixa e o fundo
  fica verde (dentro), vermelho (lento) ou azul (rápido). Sem pareamento, mostra o código.
- **Pareamento**: mesmo código de 8 dígitos do app de treinos, com `kind: "data_field"`; o campo
  tem token próprio (o Connect IQ isola cada app). Logo depois chama `GET /connect-iq/device` para
  ativar o dispositivo — senão o backend o apagaria em 24 h.
- **Quais corridas vão**: toda corrida com 60 s+ de cronômetro (`Config.REQUIRE_COMPLETED_EVENT =
  false`; uma descartada aparece no app para ignorar). Com `true`, só as confirmadas pelo
  `onActivityCompleted` — desligado porque corridas salvas não chegaram no relógio de teste.
- **Enviar agora**: abrir a atividade Corrida sem iniciar faz o campo enviar a fila na hora. O rótulo
  mostra "A enviar: N" e o valor, "Enviando", "Sem celular" ou "Erro <status>". Fora isso, o
  segundo plano tenta a cada 5 min enquanto houver fila.
- **Diagnóstico**: com a fila vazia, antes de iniciar, o rótulo mostra o que houve com a última
  corrida (24 h): "Enviado 19:42", "Corrida curta" (< 60 s), "Relógio sem espaço", "Recusada <status>"
  ou "Corrida perdida"; sem nada recente, a versão ("Athly 1.0.2") — subir `Config.APP_VERSION` a
  cada build instalado.
- **No app**: com o campo pareado, a cópia da corrida no Apple Health espera até 2 h pela versão do
  campo. Em Perfil › Integrações › Garmin, "último contato" mostra quando o campo falou com o backend.
- **Formato da rota**: `source/TrackCodec.mc` ↔ `athly-backend/src/modules/connect-iq/activity/track-codec.ts`.
  Mudar um exige mudar o outro.
- No backend a rota fica no máximo 30 dias; o app não conclui treino sozinho.

```bash
cd athly-garmin
make field-build DEVICE=fr970   # field/bin/field.prg (release) → copiar para GARMIN/APPS
make field-iq                   # field/bin/field.iq para a Connect IQ Store
connectiq &
make field-test DEVICE=fr165    # testes unitários no simulador
```

No simulador, carregue um treino FIT e use **Simulation › FIT Data › Playback** com um FIT real
para alimentar o `compute` (GPS, passos, pausas).

Ainda a confirmar no relógio (junto com a Phase 0): o envio sai mesmo pelo `onActivityCompleted`;
`onWorkoutStepComplete` chega em todos os passos, inclusive nas repetições; a unidade de
`targetValueLow/High` para alvo de velocidade (`PaceMath` assume mm/s acima de 100); e se o campo é
desenhado antes do início (é quando mostra o código).

## Phase 0 — spike nos relógios reais (antes de publicar)

Mede o que a Garmin não documenta, com o encoder FIT real do backend.

1. Gere as fixtures (precisa de `npm run build` no backend):
   `node athly-garmin/spike/make-fixtures.mjs`
2. Suba o servidor e o túnel:
   `node athly-garmin/spike/server.mjs` e `cloudflared tunnel --url http://localhost:8787`
3. Ponha a URL do túnel em `spike/watch/source/SpikeApp.mc` (`SPIKE_BASE`), compile e instale:
   `cd spike/watch && monkeyc -f monkey.jungle -d fr970 -o bin/spike.prg -y ~/.garmin/athly_ciq.der`
4. No relógio, com o Garmin Connect do iPhone aberto, depois em segundo plano e depois fechado:
   baixe cada fixture com cada Content-Type, use "Iniciar ultimo", confira em Treino › Treinos,
   rode um treino de tiros curto e use "Encher ate o limite".

Anote aqui e ajuste as constantes:

| Pergunta | FR165 | FR570 | FR970 | Ajusta |
|---|---|---|---|---|
| Content-Type aceito (`vnd` / `fit` / `octet`) | | | | `FIT_CONTENT_TYPE` (backend `fit.constants.ts`) |
| Treino aparece em Treino › Treinos e roda (app e menu nativo)? | | | | **go / no-go** |
| `intervals-recovery` funciona? (senão `intervals-rest`) | | | | `RECOVERY_INTENSITY` |
| Repetição conta o total de tiros? `nested-repeat` funciona? | | | | mapper (`workout-fit-plan.ts`) |
| Tamanho visível de nome, passo e notas; acentos | | | | `MAX_*_LENGTH`, sanitizer |
| Limite de treinos e como aparece (iterator nulo, 0, -1000) | | | | `MAX_MANIFEST_WORKOUTS`, mensagens |
| JSON 401 chega como 401, 0 ou -300? | | | | envelope de erro (`CiqEnvelopeFilter`) |
| `protocol-20` / `protocol-02` aceitos? | | | | `FIT_PROTOCOL_VERSION` |
| Comportamento com Garmin Connect em segundo plano / fechado | | | | textos de erro |

## Publicar na Connect IQ Store

1. Pacote: `monkeyc -f monkey.jungle -e -r -o bin/athly.iq -y ~/.garmin/athly_ciq.der`
   (`-r` = release: usa `https://api.athlyproject.app`).
2. Envie como **beta** em [apps-developer.garmin.com](https://apps-developer.garmin.com/) e instale
   pelo app Connect IQ Store no iPhone de teste (testa assinatura e instalação real).
3. Antes do envio público: política de privacidade cobrindo os dados do relógio (modelo, versão do
   app, relatórios de sincronização), descrição e capturas do simulador em pt/en/de. A revisão
   costuma levar 1–2 dias úteis.
4. Depois da aprovação, no iOS: `FeatureFlags.garminWatchSync = true` e `garminStoreURL`.

## Códigos de erro no relógio

| Código | Significado | O que o relógio faz |
|---|---|---|
| -104, -2, -3, -4, -5, -101, -103 | Sem conexão com o celular | "Abra o Garmin Connect no celular"; a lista salva continua acessível |
| -300 | Tempo esgotado (ou o watchdog de 30 s) | Pula para o próximo treino |
| -1000, -2000 | Sem espaço para treinos (-2000 = 200 sem treino no iterator) | Para a fila e pede para apagar treinos antigos |
| -1001 | HTTPS inválido | Erro de configuração do servidor |
| -1002 | Content-Type do FIT recusado | Rever `FIT_CONTENT_TYPE` |
| -2001 | Relógio sem download FIT (`SymbolNotAllowedException`) | "Este relógio não baixa treinos" |
| 401 (envelope) | Relógio desconectado no app | Apaga token e treinos, volta ao pareamento |

Os relatórios de cada sincronização chegam ao backend em `POST /connect-iq/sync-reports` e saem no
log como `event: "ciq_sync_report"` (com `partNumber`), para acompanhar falhas por modelo no Grafana.

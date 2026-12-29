# Ranqueada — Backend, Matchmaking e RP Autoritativo (Neo Royale · Temporada 05)

**Frente:** Servidor Online · **Mapa:** Ilha Verde · **Partida:** 40 jogadores · **Região:** SA
**Implementação:** `/workspace/neo-royale/server/ranked.js` (rotas em `server.js`, persistência no `store.json` do `store.js`)
**Fonte única de verdade das patentes e das fórmulas de RP:** `scripts/autoload/rank_system.gd` (cliente Godot 4). Todas as tabelas da seção 3 reproduzem esse arquivo 1:1.

> Convenção: **PTS** e **RP** são a mesma grandeza. O cliente Godot exibe "PTS" (`rank_points`); a API devolve os dois campos (`pts` e `rp`) com o mesmo valor.

---

## 1. Patentes, Divisões e Temporada 05

### 1.1 Patentes oficiais (idênticas ao `rank_system.gd`)

O `get_tier()` do cliente escolhe a patente pelo maior `min_pts` menor ou igual aos pontos. Portanto o limite inferior é **inclusivo** e o superior é o início da próxima patente (**exclusivo**). O servidor replica exatamente essa regra.

| # | id | Patente | Faixa de PTS | Cor (cliente) | Taxa de entrada | Faixa de matchmaking |
|---|---|---|---|---|---|---|
| 1 | `bronze` | Bronze | 0 – 99 | `#CD7F4A` | 0 | Bronze/Prata |
| 2 | `prata` | Prata | 100 – 199 | `#C0C8D4` | −8 | Bronze/Prata |
| 3 | `ouro` | Ouro | 200 – 399 | `#F5C542` | −16 | Ouro/Diamante |
| 4 | `diamante` | Diamante | 400 – 699 | `#5CE1E6` | −24 | Ouro/Diamante |
| 5 | `mitico` | Mítico | 700 – 1099 | `#B86BFF` | −32 | Mítico/Radiante/Apex |
| 6 | `radiante` | Radiante | 1100 – 1799 | `#FFE082` | −40 | Mítico/Radiante/Apex |
| 7 | `apex` | Apex | 1800+ (∞) | `#FF5A36` | −48 | Mítico/Radiante/Apex |

A taxa de entrada é o campo `entry_cost` de cada patente no `rank_system.gd` (já negativo). Cada patente também define recompensas resgatáveis no cliente (`reward_coins`, `reward_gems`, `reward_title`), que não alteram o RP.

Os rótulos do cliente ("0 - 100 PTS", "100 - 200 PTS"…) são apenas texto de exibição; 100 PTS já é Prata, 200 já é Ouro etc. O perfil de demonstração do lobby (`rank_points = 285`) é **Ouro**, coerente com o correio "Você alcançou a Patente OURO!".

Progresso para a próxima patente (igual a `get_progress_to_next`): `(pts − min) / (max − min)`, limitado a [0, 1]; em Apex vale 1,0.

### 1.2 Divisões

O `rank_system.gd` **não define divisões**. O backend subdivide cada patente em três divisões (**III** mais baixa → **I** mais alta) apenas como rótulo de leitura de progresso, sem alterar nenhum limite de patente. As divisões **não** influenciam o RP nem o escudo: o escudo protege o piso da **patente**, como no cliente. O cliente pode ignorar a divisão.

| Patente | III | II | I |
|---|---|---|---|
| Bronze | 0 – 33 | 34 – 66 | 67 – 99 |
| Prata | 100 – 133 | 134 – 166 | 167 – 199 |
| Ouro | 200 – 266 | 267 – 333 | 334 – 399 |
| Diamante | 400 – 499 | 500 – 599 | 600 – 699 |
| Mítico | 700 – 833 | 834 – 966 | 967 – 1099 |
| Radiante | 1100 – 1333 | 1334 – 1566 | 1567 – 1799 |
| Apex | 1800 – 1999 | 2000 – 2199 | 2200+ |

### 1.3 Temporada 05

- Identificador `05`, nome **"Temporada 05"**, mapa Ilha Verde.
- Jogador novo no servidor começa com **0 PTS (Bronze III)**, sem partidas e com **1 escudo** (valor inicial `demotion_shields = 1` do cliente; em Bronze o escudo não atua, porque Bronze é a patente mais baixa).
- PTS nunca fica negativo (piso absoluto 0).
- Reset de temporada (futuro): compressão parcial em direção a 200 PTS (Ouro III), preservando a ordem do leaderboard; fora do escopo desta entrega.

### 1.4 Observação sobre o servidor Node atual

O `store.js` do servidor web atual usa outra escada casual (`RANK_TIERS`: Bronze 0, Prata 400, Ouro 900, Platina 1500, Diamante 2200, Mestre 3000, Neo Lendário 4000) para o leaderboard casual e os torneios. **Essa escada não foi alterada.** A Ranqueada usa uma escada própria, alinhada ao Godot, guardada separadamente em `store.ranked`.

---

## 2. Matchmaking para 40 jogadores na Ilha Verde

Referências de mercado: Apex Legends (taxa de entrada crescente por patente e RP por colocação), Fortnite Ranked (faixas amplas com expansão por tempo de fila), Valorant (restrição de diferença de patente dentro do grupo e pareamento pelo jogador mais alto), Free Fire e Farlight 84 (proteção de patente e punição de abandono em mobile).

### 2.1 Composição

| Modo | Equipes | Tamanho |
|---|---|---|
| Solo (1 TPP) | 40 | 1 |
| Duo (2 TPP) | 20 | 2 |
| Squad (4 TPP) | 10 | 4 |

### 2.2 Faixas por patente

| Faixa | Patentes | Objetivo |
|---|---|---|
| **Bronze/Prata** | Bronze, Prata | Aprendizado; partidas rápidas de formar |
| **Ouro/Diamante** | Ouro, Diamante | Núcleo competitivo |
| **Mítico/Radiante/Apex** | Mítico, Radiante, Apex | Alto nível; fila mais exigente |

### 2.3 Regra de esquadrão (Duo/Squad)

1. **Pareamento pela maior patente do grupo:** a faixa da fila do grupo é a faixa do membro com **mais PTS**. Um Ouro jogando com um Bronze entra na faixa Ouro/Diamante.
2. **Limite de diferença máxima de patente** entre o membro mais alto e o mais baixo do grupo:

| Maior patente do grupo | Diferença máxima permitida |
|---|---|
| Bronze ou Prata | até **2** patentes |
| Ouro ou Diamante | até **2** patentes |
| Mítico | até **1** patente |
| Radiante ou Apex | até **1** patente |

Exemplos: Mítico + Ouro = permitido (1 patente); Mítico + Prata = bloqueado. Radiante + Mítico = permitido; Radiante + Diamante = bloqueado. Apex + Radiante = permitido; Apex + Mítico = bloqueado.
3. Grupo fora do limite não entra na fila ranqueada (pode jogar casual).

### 2.4 Fila, região e expansão controlada

- Região **SA** (servidor São Paulo). O matchmaking usa o ping medido para SA; acima de 120 ms o jogador recebe aviso, acima de 180 ms a entrada na ranqueada é recusada.
- Unidade de fila = grupo (1, 2 ou 4). O lobby é montado com grupos inteiros; em Squad, grupos incompletos são completados apenas com outros grupos da mesma faixa.
- Critério de montagem: ordenar grupos pelo PTS do membro mais alto e agrupar vizinhos até completar 40 jogadores.

| Tempo de espera | Janela permitida |
|---|---|
| 0 – 60 s | Somente a mesma faixa; diferença máxima de **1 patente** entre o grupo mais alto e o mais baixo do lobby |
| 60 – 120 s | Mesma faixa; diferença máxima de **2 patentes** (a faixa já limita isso) |
| 120 – 180 s | Aceita grupos da **faixa adjacente** apenas se o grupo estiver na borda (ex.: Prata I pode encontrar Ouro III), nunca pulando uma faixa inteira |
| > 180 s | Mantém a regra de 120–180 s; nunca mistura Bronze/Prata com Mítico/Radiante/Apex. Se não houver 40 jogadores, a partida inicia com no mínimo **32** (múltiplo do tamanho da equipe); a colocação usada no RP é a colocação real (o `rank_system.gd` só limita a colocação entre 1 e 40) |

- Horário de baixa população nunca relaxa a regra de diferença de patente do grupo (2.3).
- Jogador com cooldown de abandono ativo (seção 4.3) não entra na fila ranqueada até o fim do cooldown.

---

## 3. Cálculo autoritativo de RP/PTS no servidor

Todo o cálculo é feito no servidor a partir dos dados brutos da partida (`placement`, `kills`, `damage`, `survivalSeconds` ou `survival_sec`, `mvp` ou `is_mvp`, `abandoned`), com as mesmas constantes e a mesma ordem de operações de `calculate_match_rp()` / `apply_ranked_match()` do `rank_system.gd`. Qualquer `rpDelta`, `pts`, `rp` ou `newPts` enviado pelo cliente é **ignorado** e listado em `ignoredClientFields` na resposta.

### 3.1 Fórmula

```
RP_bruto = RP_colocação
         + RP_abates
         + RP_dano
         + RP_sobrevivência
         + RP_MVP
         + Taxa_de_entrada(patente antes da partida)   (entry_cost, já negativo: 0, −8, −16, −24, −32, −40, −48)
         − Penalidade_abandono            (regra do servidor, somente se abandoned = true)
         + Perdão_de_perda                (regra do servidor, somente aliado prejudicado, se RP_bruto < 0)

PTS_depois = max(0, PTS_antes + RP_bruto)
se escudo absorver: PTS_depois = piso da patente atual
RP_delta = PTS_depois − PTS_antes
```

### 3.2 Colocação (`PLACEMENT_TABLE` do `rank_system.gd`)

| Colocação | RP |
|---|---|
| #1 Vitória | +65 |
| #2 | +48 |
| #3 | +38 |
| #4 – #5 | +28 |
| #6 – #10 | +18 |
| #11 – #15 | +10 |
| #16 – #25 | +4 |
| #26 – #40 | 0 |

A colocação é limitada entre 1 e 40 (`clampi(placement, 1, 40)`), sem normalização por número de jogadores.
Em Duo/Squad a colocação é a da **equipe**.

### 3.3 Abates

`RP_abates = min(abates, KILL_RP_CAP) × KILL_RP_EACH = min(abates, 10) × 10`

| Abates | 0 | 1 | 3 | 5 | 7 | 10 | 11+ |
|---|---|---|---|---|---|---|---|
| RP | 0 | +10 | +30 | +50 | +70 | +100 | +100 |

Máximo de RP por abates: **+100** (teto de 10 abates, anti-farm). Abates de aliados derrubados e finalizados por outro jogador não contam; só o abate confirmado pelo servidor.

### 3.4 Dano, sobrevivência e MVP

| Componente | Regra | Teto |
|---|---|---|
| Dano a inimigos | `floor(dano / 150)` (`DAMAGE_PER_RP = 150`) | **+12** (`DAMAGE_RP_CAP`) |
| Sobrevivência | `floor(segundos / 45)` (`SURVIVAL_SEC_PER_RP = 45`) | **+15** (`SURVIVAL_RP_CAP`, atingido a partir de 675 s) |
| MVP | +12 (`MVP_BONUS_RP`) se o jogador for o MVP da partida | +12; **anulado se abandoned = true** (regra do servidor) |

Se nem `mvp` nem `is_mvp` forem enviados, vale o padrão do cliente: MVP = (`placement == 1`).

### 3.5 Taxa de entrada por patente

Aplicada pela patente **antes** da partida (`get_tier_entry_cost`): Bronze 0 · Prata −8 · Ouro −16 · Diamante −24 · Mítico −32 · Radiante −40 · Apex −48.

### 3.6 Exemplos (calculados pelo servidor implementado)

| Caso | Conta | RP |
|---|---|---|
| **Ouro, #1, 7 abates, 1180 dano, 745 s, MVP** | 65 + 70 + 7 + 15 + 12 − 16 | **+153** |
| Bronze, #4, 3 abates, 500 dano, 300 s | 28 + 30 + 3 + 6 + 0 + 0 | **+67** |
| Prata, #30, 0 abates, 0 dano, 60 s | 0 + 0 + 0 + 1 − 8 | **−7** |
| Diamante, #12, 12 abates, 2000 dano, 800 s | 10 + 100 + 12 + 15 + 0 − 24 | **+113** |

Os quatro valores foram conferidos com `RankSystem.calculate_match_rp()` executado no Godot 4.8 headless e com o servidor Node.

### 3.7 Escudo de proteção de rebaixamento (demotion shield)

| Regra | Valor |
|---|---|
| Cargas máximas | **3** (`clampi(demotion_shields, 0, 3)` ao carregar) |
| Valor inicial | **1** (`var demotion_shields: int = 1`) |
| Ao subir de patente | O escudo passa a ser **1** (`if promoted: demotion_shields = 1`), ou seja, recebe 1 carga. Subir só de divisão não altera o escudo |
| Ativação | `PTS_depois < piso da patente atual` **e** a patente atual não é Bronze (índice > 0) **e** há pelo menos 1 carga |
| Efeito | PTS ficam exatamente no piso da patente (`min_pts`); consome **1 carga**; a resposta traz `demotionShield.absorbed = true` e `absorbedPts` |
| Não ativa | Se a perda não cruzar o piso da patente; se não houver cargas; em Bronze; em **abandono** (regra do servidor: o escudo é ignorado) |
| Recarga por partidas | Não existe no `rank_system.gd`; o servidor não recarrega o escudo por número de partidas |

Promoção e rebaixamento seguem o cliente: `promoted = índice_da_patente_depois > índice_da_patente_antes`; `demoted` é o inverso.

### 3.8 Anti-duplicação por `matchId` e plausibilidade

- Chave de idempotência: `matchId + "::" + playerId`. Cada jogador de uma partida pode enviar seu resultado uma vez; o mesmo `matchId` para outro jogador é aceito.
- Reenvio da mesma chave: **HTTP 409** com `duplicate: true`, o resultado original e o perfil atual. PTS, estatísticas, escudo e histórico **não mudam**.
- A chave é persistida em `store.ranked.processedMatches`, então a proteção sobrevive a reinício do servidor.
- Validações (HTTP 400, nada é gravado):
  - `playerId` obrigatório; `matchId` obrigatório, 1–80 caracteres `[A-Za-z0-9_.:-]`.
  - `totalPlayers` inteiro de 2 a 40 (padrão 40); `placement` inteiro de 1 a `totalPlayers`.
  - `kills` inteiro de 0 a `totalPlayers − 1`.
  - `damage` de 0 a 20000 e no máximo `kills × 3000 + 3000` (dano sem abate acima de 3000 é implausível).
  - `survivalSeconds` (ou `survival_sec`) de 0 a 1800.
  - `payloadHash` / `payload_hash`, quando enviado, precisa ser SHA-256 hexadecimal de exatamente 64 caracteres.
  - `teamSize` 1, 2 ou 4; `mvp`, `abandoned`, `teammateAbandoned` booleanos.
- Em produção, o resultado deve ser enviado pelo **servidor de partida** (Godot headless dedicado), não pelo cliente. Enquanto isso não existir, as validações acima limitam valores forjados.

---

## 4. Janela de reconexão (90 s) e penalidade progressiva anti-abandono

### 4.1 Fluxo de desconexão e reconexão

1. O servidor de partida envia heartbeat a cada **2 s**; o cliente responde. Sem resposta por **8 s**, ou com fechamento do socket, o jogador é marcado **desconectado**.
2. O personagem **permanece no mundo** por até **90 s**: fica parado, agachado, sem atirar, e pode sofrer dano (inclusive da zona). Aliados podem protegê-lo. Em Duo/Squad ele continua contando para a equipe enquanto não for eliminado.
3. No início da partida o servidor entrega um **token de retomada** (aleatório, vinculado a `playerId` + `matchId`, válido só durante a partida).
4. Ao reconectar dentro de 90 s com token válido, o cliente recebe o estado completo: posição e vida do personagem, inventário, estado da zona (fase, centros, raios, timestamps — ver `metricas_servidor_spawn_zona.md`, seção 3.4), placar e eliminações. Não há punição.
5. Se o personagem for **eliminado** durante a desconexão, a partida termina normalmente para ele (colocação da eliminação) e **não** conta como abandono.
6. Se os **90 s expirarem** sem reconexão e o jogador ainda não tiver sido eliminado, o caso vira **abandono por desconexão**: o personagem é removido e o resultado é gravado com `abandoned: true`.
7. Sair voluntariamente (quit) antes da eliminação, ou ficar **AFK** por mais de 120 s sem input (aviso aos 90 s), também gera `abandoned: true`.

### 4.2 Penalidade de RP por abandono

Além do RP normal da partida (MVP anulado, escudo ignorado), aplica-se uma penalidade extra conforme o número de abandonos **ativos** (janela móvel de 7 dias):

| Abandono ativo nº | Penalidade extra de RP | Cooldown de fila ranqueada |
|---|---|---|
| 1º | −15 | 5 min |
| 2º | −25 | 15 min |
| 3º | −40 | 30 min |
| 4º | −60 | 60 min |
| 5º ou mais | −60 | 120 min |

### 4.3 Decaimento e reincidência

- Cada abandono deixa de contar após **7 dias**.
- O cooldown é contado a partir do último abandono e aparece no perfil em `penalties.queueCooldownUntil` / `queueCooldownRemainingSec`.
- Reincidência dentro da janela aumenta penalidade e cooldown conforme a tabela; após 7 dias limpos o contador volta ao 1º nível.

### 4.4 Perdão de perda para aliados (loss forgiveness)

- Em Duo/Squad, se um aliado abandonou antes da eliminação da equipe e o aliado restante **não** abandonou, enviar `teammateAbandoned: true`.
- Se o RP bruto do aliado restante for negativo, **50% da perda é perdoada** (arredondado para cima). Se for positivo, nada muda.
- Não vale em Solo nem para quem também abandonou.

---

## 5. Contrato da API HTTP

Base: servidor Node em `/workspace/neo-royale/server` (porta padrão 3080). JSON UTF-8, CORS aberto como nas demais rotas, limite de 240 requisições/min por IP.

### 5.1 `GET /api/ranked/profile/:playerId`

- 200 sempre que o `playerId` for válido. Jogador desconhecido recebe um **perfil inicial** da Temporada 05 (`isNewProfile: true`, 0 PTS, Bronze III) sem gravar nada.
- 400 se o `playerId` for vazio/ inválido.

```json
{
  "ok": true,
  "season": { "id": "05", "name": "Temporada 05", "map": "Ilha Verde", "playersPerMatch": 40, "region": "SA" },
  "profile": {
    "playerId": "…", "name": "…", "season": "Temporada 05", "isNewProfile": false,
    "pts": 123, "rp": 123, "peakPts": 123,
    "rank": { "tierId": "prata", "tier": "Prata", "division": "III", "label": "Prata III",
              "tierMinPts": 100, "tierMaxPts": 200, "divisionFloorPts": 100,
              "nextDivision": { "label": "Prata II", "minPts": 134, "ptsNeeded": 11 },
              "nextTier": "Ouro", "ptsToNextTier": 77, "progressToNextTier": 0.23,
              "badge": "PRATA • 123 PTS", "matchmakingBand": "Bronze/Prata" },
    "demotionShield": { "charges": 1, "maxCharges": 3, "active": true,
                        "protectsFloorOf": "Prata", "floorPts": 100, "grantedOnPromotion": 1 },
    "seasonStats": { "matches": 1, "wins": 1, "top5": 1, "top10": 1, "kills": 8, "deaths": 0,
                     "damage": 2400, "survivalSeconds": 700, "avgSurvivalSeconds": 700, "mvps": 1,
                     "winRate": 100, "kd": 8, "avgPlacement": 1, "abandonments": 0, "forgivenLosses": 0 },
    "penalties": { "activeAbandonments": 0, "queueCooldownUntil": null, "queueCooldownRemainingSec": 0 },
    "history": [ { "matchId": "…", "placement": 1, "rpDelta": 123, "ptsBefore": 0, "ptsAfter": 123,
                   "rankBefore": "Bronze III", "rankAfter": "Prata III", "breakdown": { }, "shieldAbsorbed": false,
                   "payloadHash": null } ],
    "updatedAt": "…"
  },
  "maintenance": { "active": false, "…": "…" }
}
```

Estatísticas: `winRate` em % (vitórias / partidas); `kd` = abates / max(1, derrotas), em que derrota = partida sem vitória; `avgPlacement` na escala de 40; histórico com até 20 partidas, mais recente primeiro.

### 5.2 `POST /api/ranked/match-result`

Corpo:

```json
{
  "playerId": "p-123", "matchId": "ranked-2026-12-28-0001", "name": "Opcional",
  "placement": 1, "totalPlayers": 40, "teamSize": 4,
  "kills": 7, "damage": 1180, "survivalSeconds": 745,
  "mvp": true, "abandoned": false, "teammateAbandoned": false,
  "payloadHash": "3b1f…(64 caracteres hexadecimais, opcional)"
}
```

| Status | Quando | Corpo |
|---|---|---|
| 200 | Resultado aplicado | `ptsBefore`, `ptsAfter`, `rpDelta`, `payloadHash` (minúsculas, ou `null` se omitido), `rankBefore`, `rankAfter`, `promoted`, `demoted`, `breakdown` (colocação, abates, dano, sobrevivência, MVP, taxa de entrada, penalidade, perdão), `demotionShield`, `abandonment`, `lossForgiveness`, `ignoredClientFields`, `profile` |
| 400 | Dados inválidos ou implausíveis, incluindo `payloadHash`/`payload_hash` fora do formato SHA-256 | `{ ok: false, error, details: [...] }` |
| 409 | `matchId` + `playerId` já processado | `{ ok: false, duplicate: true, originalResult, profile }` |
| 503 | Modo Manutenção ativo | `{ error: <título da manutenção>, maintenance }` |

**Campo opcional `payloadHash` / `payload_hash`**

- Aceita os dois nomes (camelCase e snake_case). Se os dois vierem com valores diferentes, HTTP 400.
- Formato: SHA-256 hexadecimal de exatamente 64 caracteres (`/^[a-fA-F0-9]{64}$/`). Espaços nas pontas são removidos e o valor é normalizado para minúsculas. Qualquer outro formato, ou tipo diferente de string, responde **HTTP 400** e nada é gravado.
- Quando omitido (ou `null`), o registro guarda `payloadHash: null`.
- O valor normalizado é salvo no registro da partida no histórico do perfil e em `processedMatches`, e volta na resposta do POST (`payloadHash`) e no `GET /api/ranked/profile/:playerId` (dentro de cada item de `history`).
- Origem esperada: o `payload_hash` gerado por `RankedIntegrity.compute_payload_hash()` (SHA-256 da serialização canônica do relatório). O servidor apenas valida o formato e armazena para auditoria e deduplicação; como aponta `ranqueada_anticheat_integridade.md`, um hash calculado no cliente não prova autenticidade e não substitui a validação autoritativa.
- Um reenvio duplicado (`matchId` + `playerId`) continua respondendo 409, mesmo com outro `payloadHash`.

### 5.3 `GET /api/ranked/leaderboard?limit=N`

- Top jogadores da Temporada 05 com pelo menos 1 partida ranqueada.
- Ordem: **PTS decrescente**, desempate por **vitórias**, depois **abates**, depois `playerId`.
- `limit` padrão 50, máximo 100.
- Cada entrada: `position`, `playerId`, `name`, `pts`, `tier`, `division`, `label`, `badge`, `matches`, `wins`, `kills`, `mvps`.

### 5.4 Modo Manutenção

- O Modo Manutenção continua como antes: `GET /api/status` e `GET /api/health` informam o estado; `POST /api/admin/maintenance` (cabeçalho `x-admin-key`) liga/desliga; criação/entrada em salas e torneios respondem **503** enquanto ativo.
- Ranqueada: `POST /api/ranked/match-result` responde **503** com o mesmo formato das salas durante a manutenção e não grava nada. As leituras (`profile` e `leaderboard`) continuam disponíveis e incluem o objeto `maintenance`.

### 5.5 Persistência

`server/data/store.json`, chave `ranked`:

```json
{ "ranked": { "season": "05", "profiles": { "<playerId>": { "pts": 0, "shield": {}, "abandon": {}, "stats": {}, "history": [] } },
             "processedMatches": { "<matchId>::<playerId>": { "processedAt": "…", "ptsBefore": 0, "ptsAfter": 0, "rpDelta": 0, "payloadHash": null } } } }
```

O arquivo só é criado quando o servidor grava algo (comportamento original do `store.js`).

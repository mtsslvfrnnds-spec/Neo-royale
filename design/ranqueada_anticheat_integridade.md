# Ranqueada — Anti-Cheat e Integridade Competitiva (Neo Royale, Godot 4.8)

**Responsável:** Segurança e Anti-Cheat
**Destinatários:** Revisor Geral (consolidação do Sistema Completo da Ranqueada), equipe do Sistema de Patentes, Servidor Online
**Data:** 28/12/2026
**Status:** Especificação + helper de referência (`scripts/autoload/ranked_integrity.gd`). Valores marcados **[PROPOSTO]** devem ser calibrados com telemetria real após o lançamento.

Etiquetas de origem (mesmas de `design/metricas_anticheat_colisao.md`): **[GODOT]** valor existente no projeto; **[V0.1]** referência da versão anterior; **[PROPOSTO]** recomendação deste documento.

---

## 0. Contexto e premissas

| Item | Valor | Fonte |
|---|---|---|
| Jogadores por partida | **40** | `game_state.gd` (salas `max_players: 40`) |
| Patentes oficiais (7) | **Bronze** 0–100 · **Prata** 100–200 · **Ouro** 200–400 · **Diamante** 400–700 · **Mítico** 700–1100 · **Radiante** 1100–1800 · **Apex** 1800+ PTS | `scripts/autoload/rank_system.gd` |
| Vida | `max_hp = 100`; cura da Jade +20 a cada 25 s | `jade_controller.gd` |
| Tempestade | Dano/s = 3 na fase 1, depois mín(14; 2 + 2 × fase); tick de 1,0 s; estado 100% do servidor | `metricas_anticheat_colisao.md` §3.2 |
| Rede | Ainda não há servidor no projeto Godot 4; tudo abaixo que depende de backend é **[PROPOSTO]** | — |

> O Neo Royale **não usa** as patentes Platina/Mestre/Predador citadas como exemplo genérico. As regras abaixo foram mapeadas para as 7 patentes oficiais: Bronze–Ouro (entrada), Diamante–Mítico (intermediário), Radiante–Apex (topo).

**Princípio central:** o cliente nunca é fonte de verdade para RP, MMR, colocação, abates ou dano. O relatório do cliente serve para UI e telemetria; o resultado ranqueado é calculado e assinado pelo **servidor**.

Referências de boas práticas (adaptadas, sem copiar regras proprietárias):
- **Valorant:** nível mínimo de conta para entrar na ranqueada, restrição de diferença de patente no grupo, detecção de smurf com convergência acelerada, reversão de RR quando há cheater na partida.
- **Apex Legends:** custo de entrada em RP crescente por patente, bônus por desempenho, punição de abandono, ações contra boosting no topo.
- **Fortnite Ranked:** partidas de posicionamento, restrições de grupo por divisão, monitoramento de win-trading.
- **Farlight 84:** ranqueada com esquadrões, progressão por temporada e foco mobile (contas múltiplas por dispositivo são comuns → verificação de dispositivo).

---

## 1. Anti-Smurf

### 1.1 Pré-requisitos de entrada na Ranqueada [PROPOSTO]

| Requisito | Regra |
|---|---|
| Nível mínimo de conta | **Nível 15** (hoje `player_level` existe em `game_state.gd`, mas é local). |
| Qualificação casual | **10 partidas casuais concluídas** (não abandonadas) antes de liberar a fila ranqueada. |
| Partidas de posicionamento | **5 partidas de posicionamento** por temporada; RP/patente só é exibido após a 5ª. |
| Conta verificada | Quando houver backend: e-mail ou telefone verificado para jogar ranqueada. |
| Dispositivo | Identificador de instalação/dispositivo (hash, sem dado pessoal bruto) associado à conta; várias contas novas no mesmo dispositivo → fila ranqueada liberada só após qualificação estendida (20 casuais). |
| Vínculo de plataforma | Contas vinculadas (Google/Apple/Steam) têm prioridade de confiança; contas descartáveis sem vínculo passam por qualificação estendida. |
| Penalidade ativa | Conta com bloqueio de fila ranqueada ativo (ver §2.3) não entra. |

Esses requisitos reduzem o custo de criar smurfs, mas não eliminam. A detecção por telemetria (§1.2) e a convergência rápida (§1.3) cuidam do restante.

### 1.2 Detecção de smurf por telemetria [PROPOSTO]

Avaliar nas **primeiras 20 partidas ranqueadas** da conta (incluindo posicionamento) e comparar com a distribuição da patente atual:

| Métrica | Sinal de smurf |
|---|---|
| K/D | > 2,5× a mediana da patente em ≥ 5 partidas |
| Dano por minuto | > percentil 95 da patente de forma sustentada |
| Taxa de vitória / Top 5 | Vitórias em > 30% das partidas em Bronze–Ouro |
| Precisão / headshot | Taxa de acerto e de abates com headshot muito acima do percentil 99 da patente |
| Velocidade de progressão | Ganho médio de RP por partida próximo do máximo teórico |
| Histórico de dispositivo | Mesmo dispositivo/rede de uma conta de patente alta (Radiante/Apex) |
| Comportamento de movimentação | Uso eficiente de Jetpack/rolamento e rotação de zona típico de jogador experiente (sinal auxiliar) |

Pontuação de smurf = soma ponderada dos sinais. **Nunca banir por suspeita de smurf**: smurf não é trapaça de software; a resposta é **acelerar a subida** para a patente real e, em caso de evasão de ban (conta nova de jogador banido), aplicar a sanção da conta original.

### 1.3 Convergência rápida de MMR [PROPOSTO]

- Manter **MMR oculto** separado do **RP visível** (como Valorant/Apex). O matchmaking usa o MMR; o RP define a patente exibida.
- **Bônus de desempenho controlado:** enquanto MMR − RP equivalente > 1 patente, aplicar multiplicador de ganho de RP de até **×2,0** e reduzir perda em derrota em até **50%**.
- **Teto do bônus:** no máximo **+40 RP extras por partida** e **+200 RP por dia** vindos do bônus, para não inflar RP de jogadores legítimos em sequência de sorte.
- **Decaimento do bônus:** o multiplicador cai linearmente conforme o RP se aproxima do MMR; zera quando a diferença < 1 divisão.
- **Posicionamento:** as 5 partidas de posicionamento pesam mais no MMR (fator K alto) e definem a patente inicial com teto em **Diamante** (700 PTS) — ninguém é colocado direto em Mítico+ pelo posicionamento; smurfs de topo sobem depois pelo bônus.
- **Efeito desejado:** smurf sai de Bronze–Ouro em poucas partidas, reduzindo o dano a iniciantes, sem criar inflação geral de RP.

---

## 2. Anti-Boost e Anti-Win-Trading

### 2.1 Limite de diferença de patente no esquadrão [PROPOSTO]

A diferença é medida em **patentes (tiers)** entre o membro de maior e o de menor patente do grupo. O limite segue a patente **mais alta** do grupo.

| Patente mais alta do grupo | Diferença máxima permitida | Observação |
|---|---|---|
| Bronze | até 3 patentes (até Diamante) | Flexível: amigos de níveis diferentes jogam juntos. |
| Prata | até 3 patentes (até Mítico) | Flexível. |
| Ouro | até 2 patentes (até Mítico) | Moderado. |
| Diamante | até 2 patentes (Prata a Radiante) | Moderado. |
| Mítico | até 1 patente (Diamante a Radiante) | Restrito. |
| Radiante | até 1 patente (Mítico a Apex) | Restrito. |
| Apex | **somente Radiante ou Apex** | Rígido: impede carregar contas baixas no topo. |

Regras complementares:
- **Pareamento pelo maior elo do grupo:** o MMR do esquadrão para matchmaking é `MMR_grupo = max(MMR) × 0,7 + média(MMR) × 0,3`. Um Diamante jogando com Bronzes cai em lobbies de Diamante, eliminando o "lobby fácil".
- **Duo/trio com diferença grande:** se a diferença for exatamente o limite, o grupo entra, mas o ganho de RP do membro mais alto é reduzido em 25% em vitórias contra lobbies abaixo do seu MMR.
- **Grupo pré-formado vs. aleatório:** limites valem para grupos pré-formados; preenchimento aleatório de esquadrão só ocorre entre patentes próximas.
- **Posicionamento:** jogador em posicionamento conta como a patente estimada pelo MMR provisório.

### 2.2 Detecção de win-trading / kill-farming / teaming [PROPOSTO]

| Sinal | Regra de detecção | Janela |
|---|---|---|
| Mortes repetidas para o mesmo jogador | Jogador A morre para B **≥ 3 vezes em 24 h** ou em **≥ 3 partidas consecutivas** de ambos, e B termina Top 3 nessas partidas | 24 h / temporada |
| Abates "entregues" | Vítima sem disparar, sem se mover ou se aproximando do agressor antes de morrer, repetidamente | por partida |
| Kill-farming | Par (matador, vítima) com ≥ 5 eliminações acumuladas na temporada em que a vítima tinha < 10 s de vida e dano causado ≈ 0 | temporada |
| Teaming entre inimigos | Inimigos (esquadrões diferentes, solo/duo) a **< 8 m por > 20 s** sem dano entre si, com linha de visão, fora de situação de terceiro esquadrão | por partida |
| Proximidade + troca de itens | Inimigos próximos sem dano e com eventos de drop/coleta de itens entre eles | por partida |
| Queue-sniping | Mesmo conjunto de jogadores de contas distintas cai na **mesma partida ≥ 3 vezes** em horário de baixa população (< 2 lobbies simultâneos na região) | 7 dias |
| Sincronia de fila | Entradas na fila com diferença < 3 s repetidas entre contas diferentes, combinadas com queue-sniping | 7 dias |
| Abandono coordenado | Jogador abandona logo após encontrar outro jogador específico, repetidamente | 7 dias |

Tratamento:
- Cada sinal gera pontos de suspeita; **nenhum sinal isolado gera punição**.
- Em horários de baixa população, preferir **ampliar a faixa de MMR / agrupar regiões** a permitir lobbies previsíveis; se não houver jogadores suficientes, a partida ranqueada pode ser adiada ou convertida em casual sem RP.
- Casos com pontuação alta vão para **revisão** com replay/telemetria do servidor.

### 2.3 Política de sanções e rollback [PROPOSTO]

**RP rollback (reversão):**
- Partida em que um participante é confirmado como cheater ou win-trader: o RP/MMR **ganho indevidamente** pelos beneficiados (o próprio infrator e quem foi boostado) é removido.
- Vítimas de cheater (derrotados por ele) recebem de volta o RP perdido naquela partida, limitado ao custo de entrada + perda por colocação.
- Rollback é registrado em livro-razão (ledger) com `match_id`, motivo e valor, permitindo auditoria e reversão de rollback indevido.

**Bloqueio progressivo da fila ranqueada:**

| Ocorrência | Sanção |
|---|---|
| 1ª (abandono/abuso leve) | Aviso + bloqueio de 10 min |
| 2ª | Bloqueio de 1 h + perda de RP da partida |
| 3ª | Bloqueio de 24 h + rollback de RP |
| Win-trading/boosting confirmado | Rollback + bloqueio de 7 dias da ranqueada |
| Reincidência de win-trading/boosting | Bloqueio da ranqueada pela temporada + revisão para ban |
| Cheat confirmado (aimbot, speedhack, noclip etc.) | Banimento da conta após revisão; dispositivos/contas vinculadas monitorados |
| Evasão de ban com smurf | Mesma sanção da conta original |

**Revisão humana antes de ban permanente.** Detecções automáticas podem **quarentenar** RP (reter até revisão) e bloquear temporariamente, mas ban permanente exige revisão.

---

## 3. Validação de Integridade de Partida (Match Report Integrity)

Implementada no cliente como pré-checagem/telemetria por `RankedIntegrity.validate_match_report()` e **obrigatoriamente repetida no servidor** com dados autoritativos.

### 3.1 Duração e coerência de sobrevivência × colocação

| Regra | Limite | Flag |
|---|---|---|
| Colocação válida | `placement` ∈ 1..`players_total` (padrão 40) | `PLACEMENT_OUT_OF_RANGE` |
| Tempo negativo | `survival_time_sec` < 0 | `NEGATIVE_SURVIVAL_TIME` |
| Vencedor (#1) | `survival_time_sec` ≥ **120 s** (duração mínima de partida) | `SURVIVAL_TIME_TOO_SHORT` |
| Demais colocações | mínimo = (40 − placement) / 39 × **240 s** − 1 s de tolerância. Ex.: #2 ≥ ~233 s; #10 ≥ ~184 s; #20 ≥ ~122 s; #30 ≥ ~61 s; #38 ≥ ~11 s; #40 ≥ 0 s | `PLACEMENT_SURVIVAL_MISMATCH` |
| Duração máxima | `survival_time_sec` ≤ **2400 s** (40 min) | `SURVIVAL_TIME_EXCEEDS_MAX` (alerta) |

Eliminação precoce (#38 nos primeiros segundos) é legítima e não é penalizada. A curva é **[PROPOSTO]** e conservadora: parte do pressuposto de que `placement` e `survival_time_sec` são do **mesmo jogador**. Em modo esquadrão, se `placement` for a colocação do esquadrão, um jogador eliminado cedo pode ter colocação alta do time; nesse caso o servidor deve enviar a colocação individual de eliminação ou desativar essa checagem para esquadrões.

### 3.2 Abates, dano e taxas

| Regra | Limite | Flag | Tipo |
|---|---|---|---|
| Abates válidos | `kills` ∈ 0..`players_total − 1` (0..39) | `KILLS_OUT_OF_RANGE` | crítica |
| Abates × eliminados | `kills` ≤ (players_total − placement) + **2** (margem para finalização de derrubado / morte simultânea); e **39 abates exige #1** | `KILLS_EXCEED_ELIMINATED_PLAYERS` | crítica |
| Dano negativo | `damage_dealt` < 0 | `NEGATIVE_DAMAGE` | crítica |
| Muitos abates com dano zero | `kills` ≥ 2 e `damage_dealt` = 0 | `DAMAGE_ZERO_WITH_MULTIPLE_KILLS` | crítica |
| Dano baixo para os abates | `kills` ≥ 4 e média < **25 de dano por abate** | `DAMAGE_TOO_LOW_FOR_KILLS` | alerta |
| Abates por minuto | janela = máx(survival, 30 s); > **4/min** alerta; > **8/min** crítica | `KILLS_PER_MIN_HIGH` / `KILLS_PER_MIN_EXCEEDED` | alerta / crítica |
| Dano por minuto | janela = máx(survival, 30 s); > **1500/min** alerta; > **3000/min** crítica | `DAMAGE_PER_MIN_HIGH` / `DAMAGE_PER_MIN_EXCEEDED` | alerta / crítica |
| Vencedor sem abates | #1 com 0 abates (possível, mas raro) | `WINNER_WITH_ZERO_KILLS` | alerta leve |
| Headshots | `headshots` > `kills` (headshots = abates com tiro na cabeça) | `HEADSHOTS_EXCEED_KILLS` | alerta leve |

**Margem para finalizações / kill-steals:** um jogador pode finalizar inimigos já muito feridos por outro, então dano baixo por abate **não invalida** a partida sozinho; vira alerta (`DAMAGE_TOO_LOW_FOR_KILLS`, +35) que só leva à quarentena se combinado com outros sinais. Já **dano zero com 2+ abates** é impossível em condições normais e invalida.

Referência de teto físico: o maior DPS teórico por arma é ~248 (rifle) [metricas_anticheat_colisao.md §3.3], mas ninguém sustenta isso por minutos; 3000 de dano/min sustentado já é muito acima de qualquer jogador real.

### 3.3 Tempestade / Safe Zone

| Regra | Limite | Flag | Tipo |
|---|---|---|---|
| Tempo na tempestade | `time_in_storm_sec` ≤ `survival_time_sec` + 1 s | `STORM_TIME_EXCEEDS_SURVIVAL` | crítica |
| Dano máximo da tempestade | `storm_damage_taken` ≤ `time_in_storm_sec` × 18 × 1,25 + 18 (18 = dano/s máximo da Fase 8 em `ilha_verde.gd`) | `STORM_DAMAGE_EXCEEDS_MAX` | crítica |
| Dano de tempestade sem tempo fora | `storm_damage_taken` > 0 com `time_in_storm_sec` ≤ 1 s (ou tempo ausente) | `STORM_DAMAGE_WITHOUT_STORM_TIME` | crítica |
| Imunidade / cura infinita na tempestade | `time_in_storm_sec` ≥ 3 s e `storm_damage_taken` = 0 | `STORM_DAMAGE_INCOHERENT` | alerta |
| Valores negativos | tempestade, assistências, headshots, timestamp < 0 | `NEGATIVE_VALUE` | crítica |

A checagem de "cura infinita" é alerta porque o dano é aplicado em ticks de 1 s e um jogador pode sair da zona antes do primeiro tick; o servidor, que conhece cada tick aplicado e cada cura/item consumido, faz a verificação exata (cura nunca passa de `max_hp = 100`, respeita cooldown de 25 s e inventário — §3.2 de `metricas_anticheat_colisao.md`).

### 3.4 Assinatura / hash do relatório

**Hash do cliente (`payload_hash`)**
- `RankedIntegrity` gera **SHA-256** (hex, 64 caracteres) via `HashingContext.HASH_SHA256` sobre `schema + "|" + serialização canônica`.
- Serialização canônica: chaves de dicionários **ordenadas** (independe da ordem de inserção), números normalizados (`1` e `1.0` geram o mesmo texto; `-0.0` → `0`), strings com escape JSON, arrays na ordem original, recursivo para estruturas aninhadas.
- Versão do esquema incluída: `neo-royale-ranked-report/1`.
- Utilidade: detectar **adulteração básica** em trânsito/armazenamento (alterar +1 abate ou +10 de dano muda o hash) e deduplicar relatórios.

**Limite importante:** um hash calculado só no cliente **não prova autenticidade**. Qualquer cliente modificado pode alterar os dados e recalcular o SHA-256. O hash do cliente serve para integridade e telemetria, **não substitui validação nem segredo no servidor**.

**Modelo autoritativo no servidor [PROPOSTO]**
1. O servidor é dono do estado da partida (colocação, abates, dano, zona, tempo) e gera o relatório oficial; o relatório do cliente é comparado com ele e divergências viram flag.
2. No início da partida, o servidor emite um **nonce único** (aleatório, uso único) e um **segredo de sessão** derivado por partida (nunca embutido no cliente publicado).
3. Assinatura: `HMAC-SHA256(segredo_sessao, schema | match_id | player_id | nonce | timestamp | payload_canonico)`.
4. O servidor rejeita: HMAC inválido; `match_id` desconhecido ou já encerrado; `nonce` já usado (**anti-replay**) ou expirado; `timestamp` fora da janela (ex.: ±120 s do relógio do servidor); `player_id` que não participou da partida.
5. Nonces consumidos ficam registrados até o fim da temporada/janela de retenção.
6. RP/MMR só é creditado após validação do servidor + `RankedIntegrity` sobre os dados autoritativos + checagens de smurf/boost/win-trading.

---

## 4. Contrato de Integração com `RankedIntegrity`

Arquivo: `scripts/autoload/ranked_integrity.gd` (`class_name RankedIntegrity`, `extends Node`). Pode ser usado como Autoload (não registrado em `project.godot` para não alterar arquivo em edição paralela), instanciado com `RankedIntegrity.new()` ou pelo método estático `RankedIntegrity.validate(report)`.

### 4.1 Entrada: dicionário `match_result`

| Campo canônico | Obrigatório | Aliases aceitos | Tipo | Default / regra |
|---|---|---|---|---|
| `match_id` | sim | `matchId` | String (ou int) não vazia | — |
| `player_id` | sim | `playerId`, `user_id` | String (ou int) não vazia | — |
| `placement` | sim | `place`, `rank_position` | int 1..players_total | — |
| `kills` | sim | `eliminations` | int 0..players_total−1 | — |
| `damage_dealt` | sim | `damage`, `dmg_dealt` | número ≥ 0 | — |
| `survival_time_sec` | sim | `survival_time`, `time_survived_sec`, `survival_sec` | número ≥ 0 (segundos) | — |
| `players_total` | não | `total_players`, `player_count` | int 2..100 | **40** |
| `storm_damage_taken` | não | `storm_damage`, `zone_damage_taken` | número ≥ 0 | ausente = não checado |
| `time_in_storm_sec` | não | `time_in_storm`, `storm_time_sec` | número ≥ 0 | ausente = não checado |
| `assists` | não | — | int ≥ 0 | — |
| `headshots` | não | `headshot_kills` | int ≥ 0 | — |
| `timestamp_unix` | não | `timestamp` | número ≥ 0 | — |

Números em texto (ex.: `"12"`) são aceitos. Campos extras são ignorados na validação, mas **entram no hash**.

**Compatibilidade com `rank_system.gd`:** a versão atualizada em paralelo usa `placement`, `kills`, `damage`, `survival_sec` e `total_players` em `calculate_match_rp()`. Todos esses nomes são aceitos como aliases. Esse dicionário não traz `match_id` nem `player_id`; quem integrar deve acrescentá-los antes de chamar `validate_match_report()`, senão o relatório recebe `MISSING_REQUIRED_FIELDS`.

### 4.2 Saída: `validate_match_report(report: Dictionary) -> Dictionary`

```gdscript
{
    "valid": bool,            # false se houver qualquer flag crítica
    "flags": Array[String],   # códigos estáveis, sem repetição
    "risk_score": int,        # 0..100, soma dos pesos, clampado; >= 60 se valid == false
    "payload_hash": String,   # SHA-256 hex (64 chars) determinístico
}
```

### 4.3 Flags e pesos

| Flag | Peso | Crítica |
|---|---|---|
| `MISSING_REQUIRED_FIELDS` | 100 | sim |
| `INVALID_FIELD_TYPE` | 100 | sim |
| `INVALID_PLAYERS_TOTAL` | 80 | sim |
| `PLACEMENT_OUT_OF_RANGE` | 100 | sim |
| `KILLS_OUT_OF_RANGE` | 100 | sim |
| `NEGATIVE_DAMAGE` | 100 | sim |
| `NEGATIVE_SURVIVAL_TIME` | 100 | sim |
| `NEGATIVE_VALUE` | 80 | sim |
| `NON_FINITE_VALUE` | 100 | sim |
| `KILLS_EXCEED_ELIMINATED_PLAYERS` | 80 | sim |
| `DAMAGE_ZERO_WITH_MULTIPLE_KILLS` | 80 | sim |
| `DAMAGE_PER_MIN_EXCEEDED` | 80 | sim |
| `KILLS_PER_MIN_EXCEEDED` | 80 | sim |
| `SURVIVAL_TIME_TOO_SHORT` | 70 | sim |
| `STORM_TIME_EXCEEDS_SURVIVAL` | 70 | sim |
| `STORM_DAMAGE_EXCEEDS_MAX` | 70 | sim |
| `STORM_DAMAGE_WITHOUT_STORM_TIME` | 60 | sim |
| `PLACEMENT_SURVIVAL_MISMATCH` | 50 | sim |
| `STORM_DAMAGE_INCOHERENT` | 40 | não (alerta) |
| `DAMAGE_TOO_LOW_FOR_KILLS` | 35 | não (alerta) |
| `SURVIVAL_TIME_EXCEEDS_MAX` | 30 | não (alerta) |
| `KILLS_PER_MIN_HIGH` | 25 | não (alerta) |
| `DAMAGE_PER_MIN_HIGH` | 25 | não (alerta) |
| `WINNER_WITH_ZERO_KILLS` | 10 | não (alerta) |
| `HEADSHOTS_EXCEED_KILLS` | 10 | não (alerta) |

### 4.4 Faixas de `risk_score`

| Faixa | Decisão | Ação |
|---|---|---|
| **0–24** e `valid = true` | `approve` | Creditar RP/MMR normalmente. |
| **25–59** e `valid = true` | `telemetry` | Creditar RP, registrar telemetria e somar ao histórico de suspeita da conta. |
| **60–100** ou `valid = false` | `quarantine` | Não creditar RP até revisão/validação do servidor; reter em quarentena. |

`RankedIntegrity.decision_for(result)` devolve `"approve"`, `"telemetry"` ou `"quarantine"`.

Exemplo de uso:

```gdscript
var ri := RankedIntegrity.new()
var result := ri.validate_match_report(match_result)
match RankedIntegrity.decision_for(result):
    "approve":
        pass # segue fluxo normal (servidor credita RP)
    "telemetry":
        pass # credita e registra flags
    "quarantine":
        pass # retém RP e envia para revisão
```

### 4.5 Testes

`tools/test_ranked_integrity.gd` (SceneTree, headless) cobre partidas legítimas, fraudadas, contrato de retorno e determinismo/integridade do hash.

```bash
/home/box/tools/godot/Godot_v4.8-stable_linux.x86_64 --headless --path /workspace/neo-royale-godot --check-only --script res://scripts/autoload/ranked_integrity.gd
/home/box/tools/godot/Godot_v4.8-stable_linux.x86_64 --headless --path /workspace/neo-royale-godot --script res://tools/test_ranked_integrity.gd
```

---

## 5. Pendências para consolidação

1. Confirmar se a Ranqueada será solo, duo ou esquadrão, e se `placement` é individual ou do esquadrão (afeta §3.1).
2. Calibrar curva mínima de sobrevivência, taxas por minuto e limiares de dano/abate com telemetria de playtest.
3. Definir backend autoritativo, emissão de nonce/segredo de sessão e ledger de RP.
4. Registrar `RankedIntegrity` como Autoload em `project.godot` quando o arquivo estiver liberado (opcional; o helper funciona sem isso).

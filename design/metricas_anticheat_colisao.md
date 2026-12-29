# Métricas de Segurança, Anti-Cheat e Colisão — Neo Royale (Godot 4)

**Responsável:** Segurança e Anti-Cheat
**Destinatários:** Revisor Geral (consolidação do portão de blockout), Modelagem 3D (blockout cinza), Design Gráfico, Servidor Online
**Data:** 28/12/2026
**Status:** Especificação para revisão — valores marcados como **[PROPOSTO]** ainda precisam de validação em playtest.

---

## 0. Convenções e fontes

Cada valor deste documento traz uma etiqueta de origem:

| Etiqueta | Significado |
|---|---|
| **[GODOT]** | Valor real já existente no projeto Godot 4 (`/workspace/neo-royale-godot`). |
| **[PORTÃO]** | Valor já publicado pelo Revisor Geral em `design/portao_aprovacao_blockout.md`. |
| **[V0.1]** | Valor de apoio da versão anterior Three.js/Node (`/workspace/neo-royale`). **Não** existe no Godot 4; serve só de referência. |
| **[PROPOSTO]** | Recomendação/padrão de segurança definido neste documento. |
| **[SIM]** | Valor derivado por simulação da física real do `jade_controller.gd` no Godot 4.8 headless (passo fixo de 1/60 s, mesma ordem de integração do script). |

Unidades: **1 unidade Godot = 1 metro** [PORTÃO]; velocidades em m/s; tempos em segundos.

### 0.1 Inventário do que existe hoje no projeto Godot 4

| Item | Valor | Fonte |
|---|---|---|
| Cápsula do jogador (Jade) | `CapsuleShape3D` raio **0,34 m**, altura **1,56 m**; `CollisionShape3D` deslocado em Y = 0,78 (origem do corpo nos pés) | `scenes/player/jade_player.tscn` |
| Câmera 3ª pessoa | `CameraPivot` em Y = 1,38; `SpringArm3D` `spring_length = 4.2`, `margin = 0.25`, deslocado (0,35; 0,15; 0); `Camera3D` FOV 68° | `jade_player.tscn` |
| Corrida | `move_speed = 7.2` m/s | `scripts/player/jade_controller.gd` |
| Pulo | `jump_velocity = 6.8` m/s | idem |
| Gravidade | `gravity_force = 19.0` m/s² (sem velocidade terminal definida) | idem |
| Sprint / agachado | **Não existem** no controlador Godot 4 (sem ação de input, sem constante) | `project.godot`, `jade_controller.gd` |
| Jetpack Duplo EMS | `max_jetpack_charges = 2`; `jetpack_recharge_time = 3.0`; `jetpack_horizontal_boost = 17.5`; `jetpack_vertical_boost = 9.2`; `jetpack_dash_duration = 0.34` | `jade_controller.gd` |
| Esquiva / Rolar | `roll_speed = 13.5`; `roll_duration = 0.40`; `roll_cooldown_time = 3.2` | idem |
| Cura da Jade | `max_hp = 100`; `heal_amount = 20`; `heal_cooldown_time = 25.0` | idem |
| Disparo | Raycast a partir de `camera.global_position` na direção da câmera, alcance **120 m**; sem cadência, munição ou dano definidos (bots-alvo são eliminados em 1 tiro) | `jade_controller.gd`, `scenes/arena/arena.gd` |
| Arena de teste | Chão `BoxShape3D` 90 × 1 × 90 m (topo em Y = 0); 3 plataformas 6 × 3,2 × 6 m com topos em Y = 3,2 / 4,4 / 3,2; jogador nasce em (0; 0,2; 6) | `scenes/arena/arena.tscn` |
| Zona Segura (protótipo) | `safe_zone_radius = 36.0` → `min_safe_zone_radius = 8.0`, encolhendo **0,45 m/s** continuamente, centrada na origem; **sem dano** e **sem fases** | `arena.gd` |
| Layers de colisão | `project.godot` **não define** `[layer_names]`; todos os corpos usam o padrão (layer 1 / mask 1) | `project.godot` |
| Parâmetros do `CharacterBody3D` | Não sobrescritos → padrões do Godot: `floor_max_angle = 45°`, `floor_snap_length = 0.1`, `safe_margin = 0.001`, `max_slides = 6` | `jade_player.tscn` |
| Tick de física | Padrão do Godot: `physics_ticks_per_second = 60` | `project.godot` |
| Mapa | Nome "Ilha Verde"; **escala, altura máxima e blockout ainda não existem** no Godot 4 | `game_state.gd` |
| Rede / servidor | Não há código de rede no projeto Godot 4 (movimentação hoje é 100% local) | — |

### 0.2 Pontos do código atual relevantes para segurança (a corrigir quando houver servidor)

1. **Origem do tiro na câmera** (`_fire_weapon`): a câmera fica até ~4,2 m atrás/ao lado do jogador. Se isso for aceito pelo servidor, o jogador consegue atirar "por cima"/ao lado de coberturas sem expor o corpo (third-person peeking) — ver §2.2 e §3.3.
2. **`take_damage` nunca mata**: `hp = maxi(5, hp - amount)` mantém o HP mínimo em 5. É aceitável no protótipo local, mas HP/dano precisam ser autoritativos no servidor.
3. **Jetpack, rolamento, cura e recarga são decididos no cliente** (estado local). No modelo online, o cliente envia apenas a **intenção**; o servidor valida cargas, cooldowns e aplica o impulso.
4. **Jetpack não tem intervalo mínimo entre cargas** e pode ser usado no ar; a 2ª carga pode ser usada logo após a 1ª. O anti-cheat **não deve** exigir intervalo mínimo entre cargas (geraria falso positivo); deve limitar pelo número de cargas.
5. **Rolamento pode ser acionado durante o dash do Jetpack** (e vice-versa): os temporizadores correm em paralelo, mas o dash tem prioridade no cálculo de velocidade. Ver envelope combinado em §1.3.
6. **Sem velocidade terminal de queda**: a velocidade de queda cresce com a altura (`v = sqrt(2·g·h)`). Isso importa para tunneling em lajes finas (§2.2).

### 0.3 Referências de apoio da versão anterior [V0.1]

- Ilha com raio 112 m; servidor limitava posição a X/Z ∈ [-130, 130] e Y ∈ [-10, 40].
- Checagem de velocidade horizontal: máx. ~24 unidades/s, com correção proporcional (rubber-band) e `dt` mínimo de 0,05 s.
- Cadência: no máximo 1 tiro a cada 65 ms (global, sem distinção por arma).
- Tetos de dano por arma no servidor: pistola 25, SMG 18, rifle 28, escopeta 85, sniper 85.
- Armas (`client/js/config.js`): ver tabela em §3.3.
- Zona: raio inicial 108, fase 1 com 35 s de espera, fechamento de 22 s, espera de 24 s entre fases, próximo raio = máx(12; raio × 0,58), dano 3/s inicial e depois mín(14; 2 + 2 × fase).
- **Fragilidade a não repetir:** o servidor retransmitia `zone_sync` enviado por um cliente e aplicava `player_hit`/`damage` informados pelo cliente. No Godot 4, zona, dano e HP devem ser calculados só pelo servidor.

---

## 1. Limites server-side de velocidade (Anti-Speedhack / Anti-Flyhack / Anti-Teleport)

### 1.1 Modelo de autoridade [PROPOSTO]

- O cliente envia **inputs** (direção, botões de pulo/jetpack/rolamento, yaw/pitch) com número de sequência e tick; o servidor simula ou, no mínimo, **valida** o resultado.
- Enquanto o servidor Godot não simular a física completa (headless), a validação mínima obrigatória por pacote de estado é: limites de velocidade por estado, orçamento de distância em janela móvel, sweep de colisão (§2.4) e limites do mapa.
- Todo estado de habilidade (cargas de Jetpack, cooldown de rolamento, cooldown de cura) é mantido pelo servidor.

### 1.2 Parâmetros de movimento base

| Estado | Horizontal máx. | Vertical | Origem |
|---|---|---|---|
| Parado / andando / correndo | **7,2 m/s** | 0 (no chão) | [GODOT] |
| Sprint | Não existe. Se o design adicionar, usar o valor real + tolerância. Referência antiga: 10,2 m/s | — | [V0.1] |
| Agachado | Não existe. Referência antiga: 5,2 m/s | — | [V0.1] |
| Mirando | Não existe no Godot. Referência antiga: 6,4 m/s | — | [V0.1] |
| Pulo | 7,2 m/s | +6,8 m/s inicial; ápice ≈ **1,16–1,22 m**; tempo no ar ≈ **0,70 s** | [GODOT] / [SIM] |
| Queda livre | 7,2 m/s (controle aéreo atual usa `move_speed`) | `vy` decresce 19,0 m/s² sem teto; queda de altura *h* chega a `sqrt(38·h)` (ex.: 20 m → 27,6 m/s; 50 m → 43,6 m/s) | [GODOT] |

**Limite vertical de subida sem habilidade [PROPOSTO]:** `vy` ≤ 6,8 m/s (pulo) + componente de rampa. Qualquer `vy` > 6,8 m/s só é legítimo se houver um uso de Jetpack validado pelo servidor nos últimos 0,05 s (o Jetpack define `vy = 9.2`).

### 1.3 Jetpack estilo Farlight 84 — envelope

**Regras de funcionamento [GODOT]:**
- 2 cargas; cada carga consumida inicia/continua uma recarga sequencial de **3,0 s por carga** (recarga completa de 0 → 2 cargas = 6,0 s). A recarga corre também no ar.
- Ao ativar: `velocity.y = 9.2` e, durante **0,34 s**, a velocidade horizontal é fixada em **17,5 m/s** na direção do input (ou para frente, se não houver input) e `velocity.y` tende a 1,5 via `lerpf(vy, 1.5, delta * 3.5)`.
- Não há cooldown entre cargas; pode ser ativado no chão ou no ar.

**Envelope medido [SIM]:**

| Manobra | Ápice acima do ponto de partida | Tempo no ar até voltar ao mesmo nível |
|---|---|---|
| Pulo simples | 1,16 m | 0,70 s |
| 1 Jetpack do chão | 2,34 m | 1,03 s |
| Pulo + 1 Jetpack (melhor tempo) | 3,50 m | — |
| 2 Jetpacks em sequência imediata | 2,62 m | 1,10 s |
| 2 Jetpacks (2ª carga ~0,53 s após a 1ª) | **4,67 m** (máximo) | 1,80 s |
| 2 Jetpacks (2ª carga tardia, ~0,95 s) | menor | **2,07 s** (máximo em terreno plano) |

Deslocamento horizontal: dash puro = 17,5 × 0,34 ≈ **5,95 m** por carga; com arco no ar e corrida após o dash, ~8–11 m (1 carga) e ~16–20 m (2 cargas) [PORTÃO].

> **Divergência para o Revisor Geral:** o portão cita alturas de "1 carga ≈ 2,5–3,2 m" e "2 cargas ≈ 5,0–6,5 m". A simulação da física atual dá **2,34 m** (1 carga do chão), **3,50 m** (pulo + 1 carga) e **4,67 m** (2 cargas, melhor caso). As plataformas de teste da arena (topos a 3,2 m e 4,4 m) são coerentes com a simulação. Se o blockout seguir 5,0–6,2 m para o 2º nível, ou o Jetpack precisará ser ajustado pelo design, ou essas plataformas ficarão inalcançáveis. **O anti-cheat deve ser calibrado pelo valor real do controlador vigente**; se o Jetpack mudar, recalcular §1.3 e a tabela de constantes.

**Limites server-side do Jetpack [PROPOSTO]:**

| Regra | Limite |
|---|---|
| Cargas | Servidor mantém `charges ∈ [0, 2]`. Pedido de Jetpack com 0 cargas → ignorado + correção; repetição → flag. |
| Recarga | 3,0 s por carga, relógio do servidor. Tolerância de 0,10 s para jitter de chegada do input. |
| Intervalo mínimo entre cargas | **Nenhum** (o design permite encadear). Limitar apenas por cargas disponíveis. |
| Janela de dash | 0,34 s + 0,05 s de tolerância por ativação. |
| Horizontal durante dash | ≤ **17,5 m/s** (+ tolerância §1.5). Fora da janela de dash: ≤ 7,2 m/s (ou 13,5 m/s se rolamento válido). |
| Vertical no instante da ativação | `vy` passa a **9,2 m/s**; depois decai conforme a curva do dash. Teto: `vy` ≤ 9,2 m/s em qualquer momento. |
| Ganho de altura por sequência aérea (saindo e voltando ao mesmo nível) | ≤ **4,67 m + 0,5 m** de tolerância. Ganho maior só é válido se houver geometria (plataforma, rampa) abaixo — checar com raycast para baixo. |
| Tempo no ar sem tocar o solo, em terreno plano | ≤ **2,07 s + 0,35 s**. Em quedas de altura, o limite é dinâmico: `t_queda(h) = sqrt(2·h/19)` + 2,07 s + 0,35 s, onde *h* é a altura do ponto mais alto atingido acima do solo/apoio abaixo do jogador. |
| Flyhack (pairar) | `is_on_floor == false` e `abs(vy)` < 0,5 m/s por mais de **0,45 s** sem contato com teto/parede → violação. (Durante o dash, `vy` fica entre ~3,8 e 9,2 m/s, então não dispara.) |
| Sustentação vertical | `vy` > 0 por mais de **0,60 s** após a última ativação válida de Jetpack (o dash dura 0,34 s e a subida residual dura ≤ ~0,20 s) → violação. |

### 1.4 Esquiva / Rolar — envelope

**Funcionamento [GODOT]:** `roll_speed = 13.5` m/s por `roll_duration = 0.40` s → distância ≈ **5,4 m**; `roll_cooldown_time = 3.2` s contado a partir do início; direção = frente do `visual_root`; não pode reiniciar durante rolamento ou cooldown; no ar, a gravidade continua agindo.

| Regra | Limite [PROPOSTO] |
|---|---|
| Horizontal durante rolamento | ≤ **13,5 m/s** (+ tolerância), por no máximo 0,40 s + 0,05 s |
| Distância por rolamento | ≤ **5,4 m + 0,6 m** |
| Cooldown server-side | **3,2 s** entre inícios, tolerância de 0,10 s |
| Vertical | Rolamento não dá impulso vertical; `vy` segue gravidade/pulo |
| No ar | O código atual permite rolar no ar; o servidor deve aceitar, mas manter o mesmo limite horizontal |

**Combinação Jetpack + Rolamento (envelope combinado) [PROPOSTO]:**
- O design atual **permite** acionar um durante o outro, mas as velocidades **não se somam**: enquanto `jetpack_dash_timer > 0`, vale o dash (17,5 m/s); se o rolamento ainda estiver ativo quando o dash termina, vale 13,5 m/s pelo tempo restante do rolamento.
- Limite horizontal combinado em qualquer instante: **≤ 17,5 m/s** (+ tolerância). Nunca aceitar valores próximos de 17,5 + 13,5 = 31 m/s.
- Vertical combinado: o rolamento não altera o vertical; vale o envelope do Jetpack.
- Distância máxima de uma sequência "rolamento → 2 Jetpacks" deve ser validada pelo orçamento de janela móvel (§1.5), não por soma de picos.

### 1.5 Prevenção de falsos positivos [PROPOSTO]

| Mecanismo | Regra |
|---|---|
| `dt` clampado | `dt` usado no cálculo = tempo entre pacotes medido pelo **relógio do servidor**, limitado a [0,016 s; 0,25 s]. Lacunas > 0,50 s (perda de pacote/reconexão) → ressincronizar sem punir. |
| Janela móvel de distância | Além do limite instantâneo, acumular distância horizontal em janela de **1,0 s**. Orçamento = ∫ velocidade máxima permitida pelo estado autoritativo (corrida/dash/rolamento) + **15%** + **0,75 m**. Um pico isolado dentro do orçamento não gera punição. |
| Tolerância de velocidade | +12% sobre o limite do estado, com piso de +0,8 m/s. Ex.: corrida até 8,1 m/s; rolamento até 15,1 m/s; dash até 19,6 m/s. |
| Jitter / rajadas | Pacotes agrupados (vários inputs chegando juntos) são processados com o tempo real acumulado, não com o tempo de chegada individual. |
| Step-up / degraus | Subidas verticais instantâneas ≤ **0,35 m** [PROPOSTO] em 1 tick, com deslocamento horizontal compatível, são tratadas como degrau e não como fly/teleport. |
| Rampas | Em rampa ≤ 45°, a corrida converte parte da velocidade em subida: `vy` ≤ `v_horizontal_estado` × tan(ângulo) (corrida em 45° ≈ 7,2 m/s). Considerar o ângulo do piso sob o jogador antes de classificar subida como flyhack. |
| Knockback / explosões / plataformas móveis | Ainda não existem no Godot 4. Quando existirem, o servidor registra um **crédito de impulso externo** (velocidade e duração) somado ao limite durante a janela do efeito. |
| Colisão com teto/parede | Zerar expectativa de subida quando há contato acima; não contar como anomalia a parada brusca. |
| Reconciliação | Antes de punir, o servidor envia **correção de posição (rubber-banding)** para a última posição válida e observa. Só escalar se a violação se repetir. |
| Teleporte legítimo | Spawn, respawn, recuperação de under-map e troca de fase são marcados pelo servidor como "teleporte autorizado" e ignorados pelo detector por 1 tick. |

**Anti-teleport [PROPOSTO]:** deslocamento em 1 tick maior que `v_max_estado × dt × 1,12 + 0,75 m` **ou** maior que **3,0 m** em um único tick sem teleporte autorizado → violação. Todo deslocamento passa também pelo sweep de colisão (§2.4).

### 1.6 Critérios de severidade [PROPOSTO]

Pontuação de suspeita por jogador, com decaimento de 1 ponto a cada 30 s sem nova violação.

| Nível | Condição | Ação |
|---|---|---|
| **S0 — Ruído** | Excesso ≤ tolerância, ou 1 ocorrência isolada dentro do orçamento da janela | Aceitar; registrar em métricas agregadas |
| **S1 — Correção silenciosa** | Excesso acima da tolerância, 1–2 vezes em 10 s | Clampar velocidade/posição para o limite; sem aviso ao jogador (+1 ponto) |
| **S2 — Rubber-band** | 3 ou mais correções em 10 s, ou 1 teleporte/noclip confirmado | Reposicionar na última posição válida confirmada pelo sweep (+3 pontos) |
| **S3 — Flag de telemetria** | Pontuação ≥ 8 na partida, ou padrão repetido entre partidas | Marcar conta para revisão; guardar replay/inputs (+5 pontos) |
| **S4 — Kick** | Pontuação ≥ 15 na partida, ou violação grosseira (ex.: > 3× o limite, sair do mapa repetidamente) | Remover da partida; revisão posterior |
| **S5 — Ban** | Reincidência de S3/S4 em múltiplas partidas, confirmada por revisão | Banimento aplicado por processo de revisão — **nunca automático por pico isolado** |

Latência alta (RTT > 250 ms) ou perda de pacotes > 5% aumenta as tolerâncias em 50% antes de contar pontos.

---

## 2. Validação de colisão contra Noclip e Wallhack (mapa 3D)

### 2.1 Cavernas de cristal

| Requisito | Especificação |
|---|---|
| Malha fechada | Paredes, teto e piso da caverna formam volume **watertight** (sem bordas abertas). Verificar no Blender (Select Non-Manifold) antes de exportar. [PROPOSTO] |
| Colisor | `StaticBody3D` + **`ConcavePolygonShape3D`** (trimesh) gerado de uma malha de colisão **simplificada** dedicada para terreno/caverna; ou conjunto de `ConvexPolygonShape3D`/`BoxShape3D` para paredes retas. [PORTÃO] proíbe trimesh de alta contagem em props repetidos — cristais decorativos devem usar convexos simples ou nenhum colisor se forem só visuais dentro de um volume de exclusão. |
| `backface_collision` | Ativar em trimesh de caverna/terreno para que a face interna também colida. [PROPOSTO] |
| Frestas | Nenhuma fresta entre cristais e rocha maior que **0,05 m**; a cápsula tem diâmetro 0,68 m, mas frestas permitem câmera atravessar e geram pontos de penetração. [PROPOSTO] |
| Espessura mínima | Parede/teto de caverna ≥ **0,60 m**; recomendado ≥ 1,0 m em tetos sob montanha. [PROPOSTO] |
| Clusters de cristal | Todo cluster não atravessável recebe **volume de exclusão** (`Area3D` ou convexo) na layer de ambiente. O servidor faz `intersect_shape` com a cápsula do jogador (raio 0,34 / altura 1,56) contra esses volumes a cada tick; penetração > **0,10 m** → reposicionar na última posição válida. [PROPOSTO] |
| Teto / altura livre | Altura livre mínima em túneis jogáveis: **2,60 m** (portas/passagens [PORTÃO]); recomendado ≥ 3,0 m onde o Jetpack é esperado. O servidor valida que o topo da cápsula (Y + 1,56) não ultrapassa o teto registrado do volume da caverna. |
| Entradas | Entradas de caverna registradas como volumes de transição; dentro de volume de caverna registrado, a regra de under-map (§2.3) é suspensa. |

### 2.2 Prédios

| Requisito | Especificação |
|---|---|
| Espessura de paredes | ≥ **0,40 m**; recomendado 0,50 m. Justificativa: no dash o jogador percorre 17,5/60 ≈ **0,29 m por tick**. [PROPOSTO] |
| Espessura de lajes/pisos/telhados | ≥ **0,50 m** em áreas baixas; ≥ **1,00 m** onde houver queda livre acima de ~30 m (queda de 50 m ≈ 43,6 m/s → 0,73 m por tick). Alternativa: CCD/`cast_motion` no servidor. [PROPOSTO] |
| Portas e passagens | Largura mínima **1,80 m** (ideal 2,2–2,5 m), altura mínima **2,60 m** (ideal 3,0 m+) [PORTÃO]. Isso comporta a cápsula (0,68 × 1,56 m), o rolamento (5,4 m de deslocamento) e a câmera 3ª pessoa. |
| Corredores | Largura mínima **2,20 m** para dois jogadores + câmera; altura ≥ 3,0 m. [PROPOSTO] |
| Janelas | Peitoril coerente com cobertura (0,95–1,15 m baixo; 1,80–2,20 m total) [PORTÃO]; vão atravessável precisa ter largura ≥ 1,0 m e altura ≥ 1,8 m, senão deve ter colisor. [PROPOSTO] |
| Degraus / batentes | Altura ≤ **0,35 m** ou com rampa de transição, para não travar corrida (7,2 m/s) nem rolamento (13,5 m/s). [PORTÃO] pede transição suave. |
| Câmera 3ª pessoa | `SpringArm3D` (4,2 m, margem 0,25) deve colidir com a layer **`world`** (e nunca atravessar paredes). Hoje o SpringArm usa máscara padrão 1; manter o ambiente na layer 1 ou ajustar a máscara quando as layers forem criadas. |
| Peeking por parede | Como a câmera fica deslocada, o cliente pode enxergar além da quina. O servidor **não** aceita a origem do tiro vinda da câmera: valida a origem a partir do corpo/olho do jogador e exige linha livre do olho até o ponto de saída (ver §3.3). |

### 2.3 Montanhas e terreno

| Requisito | Especificação |
|---|---|
| Terreno autoritativo | O servidor carrega a mesma malha/heightmap de colisão do cliente (mesmo `.glb`/`HeightMapShape3D`), com hash verificado no início da partida. [PROPOSTO] |
| Inclinação | `floor_max_angle` = **45°** (padrão Godot, não sobrescrito) [GODOT]; rampas caminháveis de design ≤ **40°** [PORTÃO]. |
| Slope climbing hack | Se o jogador sobe (`vy` > 0 sustentado) sobre superfície com ângulo > 45° + 3° de tolerância sem Jetpack/pulo válido → tratar como flyhack. Superfícies > 45° devem ser paredes para o `CharacterBody3D`. [PROPOSTO] |
| Under-map / subsolo | A cada tick: se `player.y < terrain_height(x, z) − 0,75 m` **e** a posição não está dentro de um **volume de caverna registrado** → violação. 1ª ocorrência: recuperar para o último ponto válido no solo (+ rubber-band). Repetição: S2/S3. [PROPOSTO] |
| Limites verticais | **Y_min** = menor altura de piso de caverna − 10 m; **Y_max** = pico mais alto do mapa + 60 m (margem para Jetpack e eventual queda de aeronave/spawn aéreo). Valores absolutos dependem do blockout final da Ilha Verde. No blockout atual, o terreno vai até Z = -1,5 (base da malha) e o ponto mais alto é o mastro (~30 m); a caverna de cristal é um corredor rebaixado com piso em ~0,0–0,6 m, não um subsolo profundo. Com esse blockout: **Y_min ≈ -12 m** e **Y_max ≈ 90 m**. Referência antiga: Y ∈ [-10, 40] [V0.1]. [PROPOSTO] |
| Limites horizontais | Caixa/raio do mapa + 10 m de margem. Referência antiga: ilha de raio 112 m, clamp ±130 m [V0.1]. Arena de teste: 90 × 90 m [GODOT]. Blockout cinza em andamento (`design/blockout_ilha.glb`, gerado por `build_blockout_ilha.py`): terreno de **150 × 150 m** (X/Z ∈ [-75, 75]), montanha com parâmetro de pico 15 m, torre até 24 m e mastro até 30 m → limites horizontais sugeridos **±85 m** enquanto esse blockout for a base. |
| Kill / recovery volumes | `Area3D` abaixo de Y_min (queda no void) → reposicionar no ponto seguro mais próximo ou eliminar conforme regra de jogo; volumes OOB nas bordas → empurrar de volta / avisar. Barreiras de limite do mapa exigidas pelo [PORTÃO]. |

### 2.4 Sweep / Segment Cast server-side (anti-noclip / anti-blink)

Para cada atualização de posição aceita [PROPOSTO]:

1. Guardar `prev_pos` (última posição validada) e `new_pos` (posição candidata).
2. Montar a cápsula do jogador (raio 0,34; altura 1,56; centro em Y + 0,78) em `prev_pos`, levemente reduzida (raio 0,32) para tolerar contato de deslizamento.
3. Executar `direct_space_state.cast_motion()` da cápsula de `prev_pos` até `new_pos`, máscara = layers **`world`** + **`movement_only`** + **`limite_mapa`** + **`exclusao_cristal`**.
4. Se o movimento for bloqueado antes de chegar (fração segura < 1,0) e a posição candidata estiver além da superfície → **noclip/blink**: descartar `new_pos`, manter o jogador no ponto de contato seguro e aplicar S2.
5. Complemento para paredes finas: `intersect_ray` de `prev_pos + (0; 0,78; 0)` até `new_pos + (0; 0,78; 0)` com `hit_from_inside = true`.
6. Deslocamentos grandes (dash 0,29 m/tick; rolamento 0,225 m/tick) são cobertos porque o sweep testa o segmento inteiro, inclusive quando vários ticks chegam juntos.

### 2.5 Line of Sight (LoS) server-side para tiros

- O servidor refaz o raycast do tiro com `intersect_ray` da **origem validada** (§3.3) até o alvo, máscara = `world` + `shot`. [PROPOSTO]
- Se o ambiente for atingido antes do alvo → tiro bloqueado, dano zero; se repetido com alvo atrás de parede → flag de wallhack/shoot-through-walls.
- Compensação de latência (lag compensation) limitada a **200 ms** de rewind das posições dos alvos; acima disso, usar o estado atual. [PROPOSTO]
- Geometria visual de cobertura deve coincidir 1:1 com a colisão [PORTÃO]: nada de tiro atravessando cobertura sólida nem colisor invisível onde o visual está aberto. Vidros e grades, se existirem, precisam de regra explícita (bloqueiam ou não) igual no cliente e no servidor.

### 2.6 Collision Layers & Masks sugeridas (Godot 4) [PROPOSTO]

Hoje não há layers nomeadas; todos os corpos estão na layer 1 [GODOT]. A proposta abaixo **segue a numeração** já publicada pelo Caçador de Bugs em `design/checklist_colisao_mobile.md` (§1.5: 1 `world`, 2 `player`, 3 `shot`, 4 `camera`, 5 `trigger`, 6 `movement_only`, 7 `projectile`) e acrescenta as camadas 8–10 necessárias ao anti-cheat:

| Layer | Nome | Conteúdo | Quem colide / consulta |
|---|---|---|---|
| 1 | `world` | Terreno, montanhas, prédios, cavernas, coberturas, barreiras de limite do mapa | Jogadores, câmera (SpringArm), tiros, sweep |
| 2 | `player` | `CharacterBody3D` dos jogadores/bots | Ambiente, outros jogadores |
| 3 | `shot` | Hitboxes de tiro (cabeça/tronco/membros; covers quando diferentes do movimento) | Raycast de tiro do servidor |
| 4 | `camera` | Opcional: volumes que só bloqueiam a câmera | SpringArm |
| 5 | `trigger` | Volumes de caverna registrada, spawn, loot, zona, kill/recovery | Consultas do servidor (sem bloquear movimento) |
| 6 | `movement_only` | Colisor liso de rampa sobre escada, tampas de grades decorativas | Bloqueia movimento, não bloqueia tiro |
| 7 | `projectile` | Projéteis físicos futuros (granadas) | Ambiente, hitboxes |
| 8 | `limite_mapa` | Barreiras invisíveis OOB e teto vertical, se separados do `world` | Jogadores, sweep |
| 9 | `exclusao_cristal` | Volumes de exclusão dentro de clusters de cristal | Jogadores, sweep, `intersect_shape` |
| 10 | `caverna_registrada` | `Area3D` marcando o interior jogável das cavernas (suspende a regra de under-map) | Servidor |

Máscaras recomendadas: Jogador = 1 + 2 + 6 + 8 + 9; SpringArm = 1 + 4 (+ 6 se esses volumes devem afastar a câmera); Tiro = 1 + 3 (+ 2 se o corpo também serve de hitbox), excluindo 4, 5 e 6; Sweep servidor = 1 + 6 + 8 + 9.

### 2.7 Divergências com o blockout cinza e o checklist de colisão (para o Revisor Geral)

| Item | Este documento [PROPOSTO] | Outro documento / blockout | Recomendação |
|---|---|---|---|
| Espessura de paredes de prédios | ≥ 0,40 m | Blockout: `WALL_T = 0.3`; checklist do Caçador de Bugs: ≥ 0,20 m | 0,30 m é praticamente igual ao deslocamento do dash por tick (0,29 m). Aceitável **somente** com sweep server-side (§2.4) ativo; preferir ≥ 0,40 m. |
| Espessura de lajes/pisos | ≥ 0,50 m (≥ 1,00 m sob quedas altas) | Blockout: piso térreo 0,12 m, laje do 1º andar 0,25 m, telhado jogável 0,30 m; checklist: ≥ 0,50 m | Engrossar lajes para ≥ 0,50 m ou garantir CCD/sweep; o piso térreo de 0,12 m é o mais crítico. |
| Paredes/teto de caverna | ≥ 0,60 m | Blockout: paredes laterais do túnel 2,6 m e teto 1,8 m (ok); checklist: ≥ 0,30 m | Blockout atual atende; manter ≥ 0,60 m na malha final. |
| Altura do Jetpack (2 cargas) | 4,67 m [SIM] | Portão: 5,0–6,5 m | Calibrar pelo controlador vigente ou ajustar o Jetpack no design. |
| Layers | 1–7 iguais ao checklist + 8–10 | Checklist: 1–7 | Adotar a tabela unificada da §2.6. |

---

## 3. Limites de Spawn, Zona Segura e Cadência de Tiro / Dano

### 3.1 Spawn [PROPOSTO]

Estado atual: a arena posiciona a Jade em (0; 0,2; 6) [GODOT]. Não há drop aéreo nem regra de spawn no Godot 4. Na versão anterior, o spawn era sorteado e evitava colisores num raio de 7,5 m [V0.1].

| Regra | Limite |
|---|---|
| Autoridade | Pontos de spawn escolhidos e validados **pelo servidor**. |
| Sobreposição com geometria | `intersect_shape` com cápsula inflada (raio 0,44; altura 1,76) nas layers `world` + `exclusao_cristal` deve retornar vazio. |
| Apoio | Raycast para baixo encontra chão válido com ângulo ≤ 45°, a no máximo 0,5 m (spawn no solo) — sem nascer sobre void. |
| Altura de spawn no solo | `terrain_height(x, z) + 0,2 m` (mesmo offset da arena). |
| Distância mínima de outros jogadores | **15 m** de inimigos no início; **8 m** de qualquer jogador em respawn (se houver). |
| Linha de tiro | Evitar spawn com LoS direta para inimigo a menos de 40 m [PORTÃO pede evitar spawn-kill]. |
| Dentro da zona | Spawn sempre dentro da Zona Segura atual (margem de 5 m da borda). |
| Drop aéreo (se adotado) | Altura inicial [PROPOSTO] 150–250 m acima do terreno; queda com velocidade terminal definida pelo design; durante a queda, limite horizontal próprio (planeio) definido pelo design e sweep ativo. |
| Proteção de spawn | Invulnerabilidade de **3,0 s** ou até o primeiro disparo/habilidade ofensiva do jogador, o que ocorrer primeiro. Dano causado durante proteção é rejeitado. |
| Janela pós-spawn | Por 1,0 s após spawn/respawn, detectores de teleporte ignoram o reposicionamento. |

### 3.2 Zona Segura (Safe Zone / Tempestade)

Estado atual no Godot 4 [GODOT]: raio 36 → 8 m, encolhimento contínuo de 0,45 m/s, centro na origem, sem dano, sem fases, calculado localmente em `arena.gd`.

| Regra | Especificação |
|---|---|
| Autoridade | Centro, raio, fase, temporizador e dano são **100% do servidor**. O cliente só recebe o estado e desenha o anel. Mensagens de zona vindas de cliente são rejeitadas (a v0.1 retransmitia `zone_sync` de cliente [V0.1]). |
| Fases | Até o design definir para a Ilha Verde, usar como base a v0.1 [V0.1]: raio inicial 108 m; espera 35 s; fechamento 22 s; espera 24 s; próximo raio = máx(12; raio × 0,58); dano/s = 3 na fase 1, depois mín(14; 2 + 2 × fase). Para a arena de teste, manter 36 → 8 m a 0,45 m/s [GODOT]. |
| Tick de dano | Servidor aplica dano a cada **1,0 s** a quem estiver fora (`distância XZ ao centro > raio`). |
| Posição usada | A posição **validada pelo servidor** (após limites de velocidade e sweep), nunca a posição bruta do cliente. |
| Fora dos limites do mapa | Posição fora dos limites horizontais/verticais (§2.3) → rejeitada e corrigida; não conta como "dentro da zona". |
| Centros finais | Centros e raios finais não podem cair em geometria inalcançável, água mortal ou área sem saída [PORTÃO]; validar a lista de centros possíveis contra volumes de caverna/montanha. |
| Cura / escudo | Cura da Jade: +20 HP, cooldown **25,0 s** [GODOT], controlado pelo servidor. Itens de cura/escudo (se portados da v0.1: bandagem, poção de escudo) têm quantidade em inventário do servidor. |
| Anti "infinite storm heal" | Cura nunca ultrapassa `max_hp = 100`; cura não pode ocorrer com cooldown ativo nem sem item; o dano da tempestade **não é reduzido** por cura além do HP real; ganho total de HP por cura em qualquer janela de 25 s ≤ 20 (Jade) + itens efetivamente consumidos. Taxa de cura maior que o dano da tempestade é permitida pelo design, mas só enquanto houver recursos legítimos. |
| Dano de zona e HP | HP só muda no servidor; `take_damage` local não é fonte de verdade. |

### 3.3 Cadência de tiro e dano

Estado atual no Godot 4 [GODOT]: um único disparo por clique, raycast de 120 m a partir da câmera, sem cadência, munição, dano ou headshot. A única arma nomeada é a "Carabina Neo MK-I" (`game_state.gd`). A tabela abaixo usa as 5 armas da versão anterior [V0.1] como base **proposta** até o design definir as armas do Godot 4.

| Arma [V0.1] | Dano base | Intervalo nominal (`fire_rate`) | `min_shot_interval` servidor [PROPOSTO] | Pente | Recarga | Alcance | Projéteis |
|---|---|---|---|---|---|---|---|
| Pistola | 20 | 0,280 s | **0,255 s** | 15 | 1,10 s | 75 m | 1 |
| SMG | 14 | 0,095 s | **0,085 s** | 32 | 1,40 s | 68 m | 1 |
| Rifle de Assalto (Carabina Neo MK-I) | 24 | 0,145 s | **0,130 s** | 28 | 1,65 s | 110 m | 1 |
| Escopeta | 16 × 5 | 0,720 s | **0,650 s** | 6 | 1,90 s | 36 m | 5 |
| Sniper | 78 | 1,150 s | **1,050 s** | 5 | 2,10 s | 175 m | 1 |

`min_shot_interval` = ~90% do intervalo nominal (margem para jitter). Além disso, usar **token bucket** por arma: capacidade de 3 tiros, recarga de 1 tiro a cada intervalo nominal — permite pequenas rajadas de pacotes sem aceitar cadência média acima do nominal.

**Validações server-side por disparo [PROPOSTO]:**

| Validação | Regra |
|---|---|
| Cadência | Rejeitar tiro com intervalo < `min_shot_interval` desde o último tiro aceito da mesma arma, e estouro do token bucket. |
| Munição | Pente e reserva controlados pelo servidor; tiro com pente vazio é rejeitado. |
| Recarga | Nenhum tiro antes de `reload_time − 0,05 s` após iniciar recarga; troca de arma com tempo mínimo de 0,30 s. |
| Alcance | Distância origem→impacto ≤ alcance da arma + 2 m. O raycast atual de 120 m [GODOT] fica abaixo do alcance da sniper (175 m) [V0.1]; alinhar quando as armas forem definidas. |
| Origem do tiro | Origem deve estar a ≤ **1,0 m** do ponto do olho/peito do jogador (olho ≈ Y + 1,38, altura do `CameraPivot`), e haver linha livre do olho até a origem. **Não** aceitar origem na câmera (até ~4,2 m atrás). |
| Direção | Direção normalizada (‖d‖ = 1 ± 0,01); ângulo entre a direção do tiro e a direção de mira informada ≤ dispersão máxima da arma + 3°. Tiro para trás ou incoerente com a mira → rejeitado + flag (anti-magic-bullet). |
| LoS | §2.5: ambiente antes do alvo = dano zero. |
| Hitbox | Impacto precisa estar dentro da hitbox do alvo (com margem de 0,15 m para lag compensation). Hitbox de cabeça = região acima de ~85% da altura da cápsula (≈ Y + 1,33 a 1,56) [PROPOSTO]. |
| Headshot | Multiplicador máximo **2,0×** (sniper) e **1,5×** (demais) [PROPOSTO — design ainda não definiu]. |
| Teto de dano por tiro | Pistola 30; SMG 21; Rifle 36; Escopeta 120 (5 × 16 × 1,5, todos os projéteis na cabeça); Sniper 156 (78 × 2,0). Sem headshot, usar os tetos da v0.1 como referência: 25 / 18 / 28 / 85 / 85. |
| Teto de dano por segundo (DPS) | DPS máximo ≈ dano máximo por tiro ÷ intervalo nominal: Pistola ~107; SMG ~221; Rifle ~248; Escopeta ~167; Sniper ~136. Janela de 1 s com tolerância de +1 tiro. |
| Escopeta | Máximo de 5 impactos por disparo, todos dentro do cone de dispersão (0,085 rad [V0.1]) + 2°. |
| Alvo válido | Alvo vivo, não protegido por spawn, em partida ativa; sem dano em aliado se fogo amigo estiver desligado. |

**Telemetria para suspeita de aimbot / silent aim [PROPOSTO]** (somente sinalização, sem ban automático):

| Métrica | Sinal de alerta (avaliar em janela de partida, mínimo de 30 disparos) |
|---|---|
| Taxa de acerto | Muito acima do percentil 99 do grupo de patente semelhante |
| Taxa de headshot | > 60% dos acertos em média/longa distância de forma sustentada |
| Snap angular | Rotação de mira > 60° em 1 tick imediatamente antes de um acerto, repetida |
| Tempo de reação | Aquisição de alvo → primeiro disparo < 100 ms de forma repetida |
| Erro angular no disparo | Ângulo tiro↔alvo consistentemente ~0° em alvos em movimento (possível silent aim) |
| Tiros bloqueados por LoS | Repetição de tiros contra alvos sem linha de visão |
| Acerto através de cobertura | Qualquer dano confirmado sem LoS (deve ser zero após §2.5) |

Picos isolados nunca geram punição; a pontuação segue a escala de severidade da §1.6 e passa por revisão.

---

## 4. Checklist do Blockout Cinza e Tabela de Constantes

### 4.1 Constantes recomendadas (base para `AntiCheatConfig.gd` / config do servidor)

```gdscript
class_name AntiCheatConfig
## Valores [GODOT] refletem o projeto atual; os demais são [PROPOSTO] e devem ser calibrados em playtest.

# --- Jogador [GODOT] ---
const CAPSULE_RADIUS := 0.34
const CAPSULE_HEIGHT := 1.56
const EYE_HEIGHT := 1.38
const CAMERA_SPRING_LENGTH := 4.2
const PHYSICS_TICK := 1.0 / 60.0

# --- Movimento base [GODOT] ---
const RUN_SPEED := 7.2
const JUMP_VELOCITY := 6.8
const GRAVITY := 19.0

# --- Jetpack [GODOT] ---
const JETPACK_MAX_CHARGES := 2
const JETPACK_RECHARGE_TIME := 3.0
const JETPACK_HORIZONTAL_BOOST := 17.5
const JETPACK_VERTICAL_BOOST := 9.2
const JETPACK_DASH_DURATION := 0.34
const JETPACK_DASH_TIME_TOLERANCE := 0.05      # [PROPOSTO]
const JETPACK_RECHARGE_TOLERANCE := 0.10       # [PROPOSTO]
const JETPACK_MAX_HEIGHT_GAIN := 4.67          # [SIM] 2 cargas, melhor caso
const JETPACK_HEIGHT_TOLERANCE := 0.50         # [PROPOSTO]
const JETPACK_MAX_AIRTIME_FLAT := 2.07         # [SIM]
const AIRTIME_TOLERANCE := 0.35               # [PROPOSTO]

# --- Esquiva / Rolar [GODOT] ---
const ROLL_SPEED := 13.5
const ROLL_DURATION := 0.40
const ROLL_COOLDOWN := 3.2
const ROLL_MAX_DISTANCE := 5.4
const ROLL_DISTANCE_TOLERANCE := 0.6          # [PROPOSTO]
const ROLL_COOLDOWN_TOLERANCE := 0.10         # [PROPOSTO]
const COMBO_MAX_HORIZONTAL_SPEED := 17.5      # Jetpack + rolamento não somam

# --- Tolerâncias de rede [PROPOSTO] ---
const SPEED_TOLERANCE_PCT := 0.12
const SPEED_TOLERANCE_MIN := 0.8
const DT_MIN := 0.016
const DT_MAX := 0.25
const RESYNC_GAP := 0.50
const WINDOW_SECONDS := 1.0
const WINDOW_TOLERANCE_PCT := 0.15
const WINDOW_SLACK_M := 0.75
const TELEPORT_MAX_STEP_M := 3.0
const STEP_UP_MAX := 0.35
const FLOOR_MAX_ANGLE_DEG := 45.0
const SLOPE_TOLERANCE_DEG := 3.0
const HOVER_MAX_TIME := 0.45

# --- Colisão / mapa [PROPOSTO] ---
const CAVE_WALL_MIN_THICKNESS := 0.60
const BUILDING_WALL_MIN_THICKNESS := 0.40
const SLAB_MIN_THICKNESS := 0.50
const SLAB_MIN_THICKNESS_HIGH_FALL := 1.00
const CRYSTAL_GAP_MAX := 0.05
const PENETRATION_TOLERANCE := 0.10
const UNDERMAP_MARGIN := 0.75
const DOOR_MIN_WIDTH := 1.80                   # [PORTÃO]
const DOOR_MIN_HEIGHT := 2.60                 # [PORTÃO]
const MAP_BOUNDS_MARGIN := 10.0
const Y_MIN_BELOW_LOWEST_CAVE := 10.0
const Y_MAX_ABOVE_HIGHEST_PEAK := 60.0

# --- Spawn [PROPOSTO] ---
const SPAWN_MIN_DIST_ENEMY := 15.0
const SPAWN_MIN_DIST_ANY := 8.0
const SPAWN_PROTECTION_TIME := 3.0
const SPAWN_GROUND_OFFSET := 0.2              # [GODOT] arena

# --- Zona Segura ---
const ARENA_ZONE_START_RADIUS := 36.0         # [GODOT]
const ARENA_ZONE_MIN_RADIUS := 8.0            # [GODOT]
const ARENA_ZONE_SHRINK_SPEED := 0.45         # [GODOT]
const ZONE_DAMAGE_TICK := 1.0                 # [PROPOSTO]
const HEAL_AMOUNT := 20                       # [GODOT]
const HEAL_COOLDOWN := 25.0                   # [GODOT]
const MAX_HP := 100                           # [GODOT]

# --- Combate [PROPOSTO], armas base [V0.1] ---
const SHOT_ORIGIN_MAX_DIST := 1.0
const HITBOX_MARGIN := 0.15
const LAG_COMP_MAX := 0.20
const HEADSHOT_MULT_DEFAULT := 1.5
const HEADSHOT_MULT_SNIPER := 2.0
const WEAPON_SWITCH_MIN_TIME := 0.30
```

### 4.2 Checklist rápido para Modelagem 3D e Revisor Geral (blockout cinza)

1. [ ] **Escala 1 unidade = 1 metro**, transforms aplicados; cápsula de teste 0,34 × 1,56 m passa por todas as rotas jogáveis.
2. [ ] **Cavernas de cristal fechadas (watertight)**: sem frestas > 0,05 m entre cristais e rocha; paredes/tetos ≥ 0,60 m; clusters não atravessáveis com volume de exclusão.
3. [ ] **Prédios**: paredes ≥ 0,40 m; lajes/pisos ≥ 0,50 m (≥ 1,00 m sob quedas altas); portas ≥ 1,80 × 2,60 m; corredores ≥ 2,20 m de largura.
4. [ ] **Colisão limpa**: primitivas ou malha simplificada dedicada; trimesh de caverna/terreno com colisão de face interna; sem degraus > 0,35 m travando corrida/rolamento.
5. [ ] **Rampas ≤ 40°** (limite físico 45°); encostas de montanha > 45° tratadas como parede, sem "escadas" involuntárias.
6. [ ] **Sem under-map**: terreno sem buracos; cavernas jogáveis delimitadas e listadas como volumes registrados para o servidor.
7. [ ] **Limites do mapa e teto vertical** definidos (barreiras OOB), com volumes de kill/recovery abaixo do mapa.
8. [ ] **Verticalidade do Jetpack** coerente com a física real: 1 carga ≈ 2,3 m (3,5 m com pulo), 2 cargas ≈ 4,7 m [SIM] — conferir divergência com os 5,0–6,2 m citados no portão.
9. [ ] **Visual = colisão 1:1** em coberturas e paredes (sem tiro atravessando cobertura sólida, sem parede invisível).
10. [ ] **Spawns e centros finais da Zona Segura** em área livre, sobre chão válido, sem LoS de spawn-kill e sem convergência para local inalcançável.

---

## 5. Pendências para consolidação

- Confirmar escala, altura máxima e profundidade das cavernas da **Ilha Verde** no blockout final para fixar Y_min, Y_max e limites horizontais (valores provisórios do blockout atual na §2.3).
- Decidir a espessura mínima de paredes e lajes (divergências na §2.7).
- Definir armas, dano, headshot e cadência oficiais do Godot 4 (hoje só há raycast de 120 m).
- Decidir se haverá sprint, agachado, drop aéreo, respawn, knockback/explosões — cada um altera envelopes de velocidade.
- Resolver a divergência de altura do Jetpack entre a simulação (4,67 m com 2 cargas) e o portão (5,0–6,5 m).
- Criar as layers de colisão nomeadas no `project.godot` conforme §2.6.

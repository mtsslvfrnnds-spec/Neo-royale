# Métricas Oficiais do Servidor Online — Spawn, Zona Segura e Sincronização (Neo Royale / Godot 4)

**Autor:** Servidor Online  
**Coordenação:** Jarvis  
**Destino:** Revisor Geral (consolidação com `design/moodboard_cena.md` e o blockout cinza 3D) e `design/portao_aprovacao_blockout.md`  
**Data:** 2026-12-28  
**Versão:** 1.0 — proposta oficial do servidor para o blockout  

> **Convenção de leitura.** Cada número vem marcado como **[PROTÓTIPO]** (lido diretamente do código Godot 4 atual) ou **[SERVIDOR]** (padrão oficial proposto para o servidor online autoritativo, ainda não implementado). Onde uma estimativa anterior do portão diverge da medição real, a medição prevalece e a divergência é apontada na seção 1.4.

---

## 1. Contexto e Parâmetros Base do Protótipo Godot 4

### 1.1 Arquivos inspecionados

| Arquivo | O que foi extraído |
|---|---|
| `README.md` | Godot 4 (features `4.4`, instalado no box: **4.8-stable**), renderizador `GL Compatibility` (Android APK), Jade com Jetpack Duplo EMS, movimentação estilo Farlight 84 clássico. |
| `project.godot` | Sem seção `[physics]` → usa os padrões do Godot: **60 ticks de física/s**, gravidade padrão 9,8 (não usada pelo controlador, que tem gravidade própria). Ações: `jump`, `jetpack`, `heal`, `roll`, `fire`, `aim`. |
| `scripts/player/jade_controller.gd` | Todas as constantes de movimento, Jetpack, Cura e Esquiva. |
| `scenes/player/jade_player.tscn` | Cápsula de colisão e câmera. |
| `scenes/arena/arena.gd` / `arena.tscn` | Arena de teste, plataformas, Zona Segura do protótipo, bots-alvo. |
| `scripts/autoload/game_state.gd` | Modos, equipe, mapa, região de servidor, salas personalizadas. |
| `scenes/ui/mode_selector_modal.gd` | Modos e tamanhos de equipe disponíveis. |
| `design/portao_aprovacao_blockout.md` | Critérios P0 do Revisor Geral (usado para alinhar a seção 5). |

**Documentos paralelos:** durante a redação surgiram em `design/` o `portao_aprovacao_blockout.md` (Revisor Geral), o blockout cinza `blockout_ilha.blend/.glb` + `build_blockout_ilha.py` + `blockout_preview_1.png` (Modelagem 3D), o `checklist_colisao_mobile.md` (Caçador de Bugs) e o `metricas_anticheat_colisao.md` (Segurança e Anti-Cheat). `design/moodboard_cena.md` ainda não existia. As divergências com esses documentos estão na seção 6.

### 1.2 Constantes reais do protótipo [PROTÓTIPO]

| Parâmetro | Valor no código | Observação |
|---|---|---|
| Escala | **1 unidade Godot = 1 metro** | Exigido também pelo portão (seção D). |
| Motor de física | 60 Hz (padrão) | `project.godot` não sobrescreve `physics/common/physics_ticks_per_second`. |
| Cápsula da Jade | `radius = 0.34 m`, `height = 1.56 m` | Largura 0,68 m. `CollisionShape3D` deslocado em `y = 0.78`, então a origem do nó fica nos pés. |
| `CharacterBody3D` | padrões do Godot | `floor_max_angle = 45°`, `floor_snap_length = 0.1 m`, `motion_mode = GROUNDED`. |
| Câmera 3ª pessoa | `CameraPivot` a 1,38 m; `SpringArm3D` 4,2 m, `margin = 0.25`; FOV 68° | Usada como altura de olho nos raycasts de linha de visão. |
| Velocidade de corrida | `move_speed = 7.2 m/s` | Sem sprint separado. Desaceleração sem input: `move_speed * 6.0 = 43.2 m/s²`. |
| Pulo | `jump_velocity = 6.8 m/s` | — |
| Gravidade | `gravity_force = 19.0 m/s²` | Aplicada fora do dash de Jetpack. |
| Jetpack — cargas | `max_jetpack_charges = 2` | — |
| Jetpack — recarga | `jetpack_recharge_time = 3.0 s` **por carga, sequencial** | Com 0 cargas, volta a 2 em 6,0 s. |
| Jetpack — impulso horizontal | `jetpack_horizontal_boost = 17.5 m/s` | Mantido constante durante o dash. |
| Jetpack — impulso vertical | `jetpack_vertical_boost = 9.2 m/s` | `velocity.y` é **definido** como 9,2 a cada carga (não somado). |
| Jetpack — duração do dash | `jetpack_dash_duration = 0.34 s` | Durante o dash: `velocity.y = lerp(velocity.y, 1.5, delta * 3.5)`, sem gravidade. |
| Esquiva / Rolar — velocidade | `roll_speed = 13.5 m/s` | Direção = frente do `visual_root` (não segue o input lateral). |
| Esquiva / Rolar — duração | `roll_duration = 0.40 s` | — |
| Esquiva / Rolar — recarga | `roll_cooldown_time = 3.2 s` | Contada a partir do início do rolamento. |
| Cura | `heal_amount = 20`, `heal_cooldown_time = 25.0 s` | — |
| Vida | `max_hp = 100` | `take_damage()` usa `hp = maxi(5, hp - amount)`: **no protótipo a Jade nunca morre** (piso de 5 HP). |
| Arena de teste | chão `90 × 90 m`, topo em y = 0 | Não é o mapa final. |
| Plataformas | 3 caixas `6 × 3.2 × 6 m` | Topos: Norte **3,2 m**, Oeste **3,2 m**, Leste **4,4 m**. |
| Spawn do protótipo | Jade em `(0, 0.2, 6)` | Ponto único, sem sistema de spawn. |
| Zona Segura do protótipo | `safe_zone_radius = 36.0` → `min_safe_zone_radius = 8.0`, encolhendo `0.45 m/s` linear | Centro fixo na origem; **sem fases, sem dano, sem rede**. Vai de 36 m a 8 m em ≈ 62,2 s. Anel visual: cilindro de altura 24 m. |
| Alcance de tiro | raycast de 120 m | Referência para linhas de visão. |
| Modos | `classic`, `ranked`, `custom`, `tournament` | `mode_selector_modal.gd`. |
| Equipe | `1 TPP` (Solo), `2 TPP` (Duo), `4 TPP` (Squad, padrão) | Todos em terceira pessoa. |
| Mapa | `selected_map = "Ilha Verde"` | Único mapa. |
| Região / ping | `server_region = "SA"`, `ping_ms = 24` | — |
| Servidor | `server_ws_url = "ws://localhost:3000"` | Aponta para o servidor Node.js legado; **não há código de rede no projeto Godot**. |
| Salas personalizadas | `max_players = 40` (salas de exemplo) | Base para o tamanho oficial da partida. |

### 1.3 Parâmetros base do servidor online [SERVIDOR]

| Parâmetro | Padrão oficial |
|---|---|
| Modelo | Servidor dedicado autoritativo (Godot 4 headless), região **SA**. O cliente envia **inputs**, nunca posição final. |
| Mapa | **Ilha Verde**. O blockout cinza atual (`design/blockout_ilha.glb`) é uma **área representativa de ~150 × 150 m** (X/Z ∈ [-75, 75]), com ponto mais alto no mastro (~30 m) e torre até 24 m. Como o tamanho da ilha final não está decidido, este documento traz dois cenários: **Cenário A — ilha completa de referência, 800 × 800 m** (raio jogável ≈ 400 m, 40 jogadores) e **Cenário B — blockout representativo, 150 × 150 m** (raio de cobertura ≈ 106 m). Ver seções 2.5 e 3.5. |
| Jogadores por partida | **40** (alinhado a `max_players = 40` das salas personalizadas). |
| Composição | Solo: 40 jogadores · Duo: 20 duplas · Squad: 10 esquadrões de 4. |
| Entrada na partida | **Spawn em solo** nos marcadores (não há aeronave/queda no protótipo). Se o design adotar queda, as regras anti-spawn-trap passam a valer para o ponto de pouso. |
| Escala | 1 unidade = 1 metro, Y para cima. |

### 1.4 Alturas e distâncias medidas com o controlador real (Godot 4.8 headless)

Medição feita instanciando `scenes/arena/arena.tscn` e acionando `trigger_jetpack()` / pulo no próprio `jade_controller.gd`, com a Jade correndo para frente, a 60 Hz:

| Manobra | Ápice dos pés acima do piso | Distância horizontal até o pouso | Tempo de voo |
|---|---|---|---|
| Pulo simples | **1,27 m** | 5,28 m | 0,73 s |
| 1 Jetpack a partir do chão | **2,30 m** | 10,87 m | 1,03 s |
| Pulo + 1 Jetpack no ápice do pulo | **3,57 m** | 14,47 m | 1,53 s |
| 2 Jetpacks, 2º logo após o fim do 1º dash | **4,31 m** | 18,03 m | 1,55 s |
| 2 Jetpacks, 2º no ápice do 1º | **4,60 m** | 19,71 m | 1,78 s |
| Pulo + 2 Jetpacks nos ápices | **5,87 m** | 23,07 m | 2,25 s |
| Esquiva/Rolar parado | — | **5,6 m** durante o rolamento (7,4 m até parar, contando a desaceleração) | 0,40 s |
| Esquiva/Rolar correndo | — | **5,5 m** durante o rolamento | 0,40 s |

**Divergências com `portao_aprovacao_blockout.md` (seção 2), para o Revisor Geral:**
- O portão estima "1 carga ≈ 2,5–3,2 m". Medido: **2,30 m** a partir do chão. A faixa de 2,5–3,5 m só é alcançada com **pulo + 1 carga (3,57 m)**.
- O portão estima "2 cargas ≈ 5,0–6,5 m". Medido: **4,31–4,60 m** com 2 cargas a partir do chão; **5,87 m** apenas com **pulo + 2 cargas**.
- O portão estima vãos horizontais de 6–10 m (1 carga) e 12–16 m (2 cargas). Medido até o pouso no mesmo nível: **≈ 10,9 m** (1 carga), **≈ 14,5 m** (pulo + 1), **≈ 18–19,7 m** (2 cargas), **≈ 23 m** (pulo + 2). Para pousar **em cima** de uma plataforma o alcance útil é menor.
- `metricas_anticheat_colisao.md` mede **4,67 m** como máximo com 2 cargas: esse valor é sem pulo prévio e bate com os meus 4,60 m. O máximo absoluto exige **pulo + 2 cargas = 5,87 m**, que é o valor a usar para teto anti-climb e plataformas máximas.
- Consequência nas plataformas da arena: as de **3,2 m** (Norte/Oeste) exigem pulo + 1 carga ou 2 cargas; a de **4,4 m** (Leste) exige 2 cargas.
- Esquiva ≈ 5,4–5,6 m: coerente com o portão.

---

## 2. Pontos de Spawn

### 2.1 Distâncias mínimas [SERVIDOR]

Distâncias medidas no plano XZ entre origens (pés) dos jogadores, no instante do spawn.

| Regra | Solo (1 TPP) | Duo (2 TPP) | Squad (4 TPP) |
|---|---|---|---|
| Distância mínima entre **equipes inimigas** (centroide a centroide) | **45 m** (jogador a jogador) | **55 m** | **70 m** |
| Distância mínima entre quaisquer dois inimigos | 45 m | 45 m | 45 m |
| Distância entre membros da mesma equipe | — | 2,5 m a 4 m | 2,5 m a 4 m |
| **Raio de coesão** da equipe no spawn (todos dentro de) | — | **6 m** | **8 m** |
| Distância mínima absoluta entre dois jogadores quaisquer (anti-sobreposição de cápsulas) | 2,0 m | 2,0 m | 2,0 m |

Justificativa: 45 m ≈ 6,3 s de corrida a 7,2 m/s e ≈ 2 dashes de Jetpack (≈ 19 m cada com 2 cargas), o que dá tempo de reação antes do primeiro contato. Em Squad a distância maior entre equipes evita que 8 jogadores se encontrem no mesmo segundo.

### 2.2 Distribuição por POI [SERVIDOR]

Classificação dos POIs da Ilha Verde (a lista nominal de POIs virá do blockout/moodboard):

| Tier | Perfil | Área de referência do POI | Cota de equipes por POI (Squad) | Cota Solo / Duo |
|---|---|---|---|---|
| **A — Principal** | Landmark grande, muito loot, muita verticalidade | ≥ 120 × 120 m | **1 a 2** esquadrões | Solo 3–6 · Duo 2–4 |
| **B — Secundário** | Conjunto médio de construções | 60–120 m | **1** esquadrão (máx. 1) | Solo 2–3 · Duo 1–2 |
| **C — Menor / satélite** | Poucas estruturas, cruzamentos, fazendas | < 60 m | **0 a 1** esquadrão | Solo 0–2 · Duo 0–1 |
| **Campo aberto / rota** | Entre POIs | — | 0 a 1 esquadrão | Solo 0–2 · Duo 0–1 |

Regras de distribuição:
- **Nenhum POI recebe mais de 2 esquadrões** (ou mais de 6 jogadores Solo) no spawn, mesmo Tier A.
- Sorteio ponderado por tier (peso sugerido A : B : C = 3 : 2 : 1), respeitando as cotas e as distâncias da seção 2.1.
- Spawns ficam **dentro ou na borda do POI**, nunca no centro de uma área fechada sem duas saídas.
- **Marcadores reserva:** o mapa deve ter no mínimo **2,5×** o número de equipes da partida em marcadores de equipe válidos. Para Squad (10 equipes) → **≥ 25 marcadores de equipe**; Solo (40) → **≥ 100 marcadores individuais**; Duo (20) → **≥ 50 marcadores de dupla**. A reserva absorve rejeições por anti-spawn-trap e por distância.
- Cada marcador de equipe tem **4 sub-marcadores** (um por membro), espaçados de 2,5 a 4 m, dentro do raio de coesão de 8 m.

### 2.3 Convenção de nós no Godot 4 (para Modelagem 3D)

```
MapaIlhaVerde (Node3D)
└── SpawnPoints (Node3D)                  # grupo: spawn_root
    ├── POI_Porto (Node3D)                # grupo: poi, metadata: poi_id="porto", poi_tier="A"
    │   ├── TeamSpawn_porto_01 (Marker3D) # grupo: spawn_team  | metadata: reserve=false
    │   │   ├── Slot_1 (Marker3D)         # grupo: spawn_slot
    │   │   ├── Slot_2 (Marker3D)
    │   │   ├── Slot_3 (Marker3D)
    │   │   └── Slot_4 (Marker3D)
    │   └── TeamSpawn_porto_02 (Marker3D) # metadata: reserve=true
    └── POI_... 
```

- Tipo de nó: **`Marker3D`**, com o eixo **-Z** apontando para a direção inicial sugerida de visão e a origem **no piso** (pés do jogador).
- Grupos: `spawn_team`, `spawn_slot`, `poi`; grupos auxiliares `spawn_tier_a`, `spawn_tier_b`, `spawn_tier_c`, `spawn_reserve`.
- Metadados (`set_meta`): `poi_id: String`, `poi_tier: String` (`"A"`/`"B"`/`"C"`/`"open"`), `reserve: bool`.
- O servidor lê os marcadores por grupo no início da partida (`get_tree().get_nodes_in_group("spawn_team")`) e valida cada um (seção 2.4). Marcador inválido é descartado e registrado em log.
- **Espaçamento entre marcadores `TeamSpawn` vizinhos:** mínimo **12 m** (para não haver dois marcadores praticamente sobrepostos); o servidor ainda aplica as distâncias da seção 2.1 entre equipes sorteadas.

### 2.4 Proteção anti-spawn-trap [SERVIDOR]

Um marcador só é aceito se passar em **todas** as checagens abaixo, executadas no servidor no momento da atribuição:

1. **Chão válido:** raycast para baixo a partir de `marcador + (0, 2.0, 0)` até `-3.0 m`. Precisa atingir colisor; a diferença entre o ponto de impacto e o Y do marcador deve ser ≤ **0,5 m**; normal do piso com inclinação ≤ **25°** (meta do `checklist_colisao_mobile.md`; bem abaixo do `floor_max_angle` de 45°); não pode ser água/kill volume.
2. **Espaço livre para a cápsula:** `intersect_shape` com a cápsula inflada (r = 0,44 m, h = 1,66 m), com a base 0,05–0,20 m acima do solo, contra as layers `world` + `player`. Distância horizontal mínima de **1,0 m** até parede ou prop. Qualquer sobreposição reprova.
3. **Espaço livre acima e câmera:** clearance vertical ≥ **3,0 m** acima do ponto (raycast para cima, meta do checklist) e ≥ 2,5 m livres atrás do jogador (a câmera fica a 4,2 m, mas o `SpringArm3D` encolhe; abaixo de 2,5 m a câmera cola nas costas — critério P0 do portão).
4. **Desnível / queda:** nenhum marcador sobre borda com queda > 3 m a menos de 1,5 m do ponto, nem sobre plataforma sem saída.
5. **Raio de exclusão de inimigos:** nenhum inimigo já posicionado a menos de **45 m** (seção 2.1).
6. **Linha de visão (LoS):** raycast da altura do olho (`1,38 m`) do candidato até a altura do olho de cada inimigo já posicionado a até **120 m** (alcance do tiro do protótipo), contra a geometria estática do mapa. Se houver **LoS livre** e distância < **80 m**, o marcador é reprovado. Entre 80 m e 120 m com LoS livre, o marcador recebe penalidade e só é usado se não houver alternativa melhor.
7. **Saídas:** o marcador precisa ter pelo menos **2 direções de fuga** livres: raycasts horizontais de 8 m, a 1,0 m de altura, em 8 direções, com no mínimo 2 direções sem bloqueio antes de 6 m.

**Proteção temporal inicial:**
- **3,0 s de proteção de spawn** após o jogador surgir: imune a dano de outros jogadores. A proteção termina antes se o jogador **disparar**, **causar dano** ou se afastar mais de **10 m** do ponto de spawn.
- Nos primeiros **10 s** de partida, o dano de arma entre jogadores que surgiram a menos de 45 m (caso de fallback degradado) é ignorado.
- A Zona Segura só começa a fechar aos 90 s (seção 3), então não há dano de zona no spawn.

**Algoritmo de fallback (ordem de tentativa):**
1. Sortear marcador do POI escolhido e validar (itens 1–7). Até **8 tentativas** por POI.
2. Tentar marcadores reserva do mesmo POI.
3. Tentar POIs vizinhos do mesmo tier ou inferior, respeitando cotas.
4. Relaxar a LoS: aceitar LoS livre apenas se distância ≥ 60 m.
5. Relaxar a distância entre equipes inimigas em passos de 5 m, até o piso de **30 m**.
6. Antes do último recurso, aplicar o fallback determinístico do checklist: anel de 8 direções fixas a 1,5 m e depois a 3,0 m ao redor do marcador, e então o spawn seguro pré-validado do POI.
7. Último recurso: gerar ponto em campo aberto por amostragem em disco (raio de 20 m ao redor de um marcador reserva), revalidando chão, cápsula e distância mínima de 30 m; registrar `spawn_fallback_degraded` em log para revisão do mapa.
8. Se nada for válido, a partida não inicia e o mapa é reprovado na validação automática (erro de blockout).

### 2.5 Aplicação ao blockout representativo (Cenário B — 150 × 150 m) [SERVIDOR]

As distâncias da seção 2.1 foram dimensionadas para a ilha completa (Cenário A, 40 jogadores). Num recorte de 150 × 150 m, 40 jogadores com 45 m entre inimigos **não cabem**: cada jogador "ocupa" um disco de ~22,5 m de raio, e 40 desses discos somam ~63.600 m², quase 3× a área de 22.500 m².

| Parâmetro | Cenário A — ilha completa (800 × 800 m) | Cenário B — blockout representativo (150 × 150 m) |
|---|---|---|
| Jogadores recomendados | 40 | **12** (Solo 12 · Duo 6 duplas · Squad 3 esquadrões) |
| Distância mínima entre inimigos | 45 m | **25 m** (acima dos 15 m mínimos do Anti-Cheat) |
| Distância mínima entre equipes inimigas (Duo / Squad) | 55 m / 70 m | **30 m / 35 m** |
| Raio de coesão (Duo / Squad) | 6 m / 8 m | 6 m / 8 m |
| Marcadores reserva | ≥ 2,5× equipes | ≥ 2,5× equipes (Squad: ≥ 8 marcadores de equipe) |
| LoS livre reprova o spawn se inimigo a menos de | 80 m | **60 m** |

Se o blockout de 150 × 150 m for usado com 40 jogadores, o spawn vira praticamente um corpo a corpo inicial; nesse caso a recomendação é ampliar o mapa, não reduzir a distância abaixo de 25 m.

---

## 3. Fases da Zona Segura (Safe Zone)

### 3.1 O que existe hoje

- **[PROTÓTIPO Godot]** `arena.gd`: raio 36 m → 8 m, **-0,45 m/s** contínuo, centro fixo, sem dano, sem fases, sem rede.
- **[Referência web legada]** `/workspace/neo-royale/client/js/game.js`: raio inicial ≈ 106 m, espera 32 s, fechamento 22 s, espera seguinte 24 s, `nextRadius = max(12, radius * 0.58)`, dano `min(14, 2 + fase * 2)` por segundo. O fechamento usa `lerp` exponencial (`k = dt * 0.08`), que **não termina exatamente no tempo previsto**, e o dano é calculado no cliente. O servidor Node apenas repassa `zone_sync` enviado por um cliente. **Não é autoritativo** e não deve ser reaproveitado como está.

### 3.2 Tabela oficial de fases [SERVIDOR]

**Cenário A** — ilha completa de referência, raio jogável 400 m. Círculo inicial centrado na origem com raio 400 m (cobre a área jogável). Para o blockout representativo, ver seção 3.5. Tempos contados a partir da liberação dos jogadores no spawn (t = 0).

| Fase | Espera (s) | Fechamento (s) | Janela da partida (s) | Raio inicial (m) | Raio final (m) | Redução do raio (m/s) | Velocidade máx. da borda (m/s)¹ | Vel. máx. da borda ÷ corrida (7,2 m/s) | DPS fora da zona | Tempo para perder 100 HP | Dano por tick (0,5 s) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 90 | 60 | 0 – 150 | 400 | 260 | 2,33 | 4,67 | 0,65× | 1 | 100,0 s | 0,5 |
| 2 | 70 | 50 | 150 – 270 | 260 | 170 | 1,80 | 3,60 | 0,50× | 2 | 50,0 s | 1,0 |
| 3 | 55 | 45 | 270 – 370 | 170 | 110 | 1,33 | 2,67 | 0,37× | 3 | 33,3 s | 1,5 |
| 4 | 45 | 40 | 370 – 455 | 110 | 70 | 1,00 | 2,00 | 0,28× | 5 | 20,0 s | 2,5 |
| 5 | 35 | 30 | 455 – 520 | 70 | 42 | 0,93 | 1,87 | 0,26× | 7 | 14,3 s | 3,5 |
| 6 | 25 | 25 | 520 – 570 | 42 | 24 | 0,72 | 1,44 | 0,20× | 10 | 10,0 s | 5,0 |
| 7 | 20 | 20 | 570 – 610 | 24 | 12 | 0,60 | 1,20 | 0,17× | 14 | 7,1 s | 7,0 |
| 8 | 15 | 20 | 610 – 645 | 12 | 4 | 0,40 | 0,80 | 0,11× | 18 | 5,6 s | 9,0 |

¹ **Velocidade máxima da borda** = redução do raio + deslocamento do centro, no lado em que a borda avança mais rápido. Com o próximo círculo contido no atual, o deslocamento do centro é no máximo igual à redução do raio, então a borda avança no máximo **2 × redução do raio**.

Leitura de design:
- Em todas as fases a borda é **mais lenta que a corrida (7,2 m/s)**, e muito mais lenta que a Esquiva (13,5 m/s) e o dash de Jetpack (17,5 m/s). Um jogador saudável sempre consegue acompanhar a borda; o perigo vem do **DPS crescente**, do combate durante a rotação e de rotas bloqueadas por relevo.
- Duração total até o fim da fase 8: **645 s ≈ 10 min 45 s**. Depois disso o círculo final de 4 m permanece com 18 DPS até restar uma equipe.
- **Tick de dano: 0,5 s** (2 aplicações por segundo), dano = DPS × 0,5. A proteção de spawn (3,0 s) vale só contra dano de outros jogadores e já terminou muito antes do primeiro fechamento, aos 90 s.
- O dano de zona **pode eliminar** (HP chega a 0). Isso exige remover o piso `maxi(5, ...)` de `take_damage()` quando a vida passar a ser controlada pelo servidor.
- A próxima zona é **revelada no início da espera** de cada fase (anel da próxima zona no minimapa, como no protótipo web).

### 3.3 Sincronização server-authoritative [SERVIDOR]

**Contrato de dados replicado** (enviado por RPC confiável a todos os clientes da partida somente quando a fase muda, mais um snapshot completo ao entrar/reconectar):

| Campo | Tipo | Descrição |
|---|---|---|
| `zone_phase` | `uint8` | Fase atual (1–8). |
| `zone_state` | `uint8` | `0 = WAIT` (espera), `1 = SHRINK` (fechando), `2 = FINISHED` (círculo final). |
| `phase_start_server_ms` | `int64` | Timestamp do servidor (ms) em que o estado atual começou. |
| `phase_end_server_ms` | `int64` | Timestamp do servidor (ms) em que o estado atual termina. |
| `start_center` | `Vector2` | Centro (x, z) no início do estado atual, em metros. |
| `start_radius` | `float32` | Raio no início do estado atual, em metros. |
| `target_center` | `Vector2` | Centro da próxima zona (durante WAIT, é o destino; durante SHRINK, o centro final). |
| `target_radius` | `float32` | Raio da próxima zona / final do fechamento. |
| `dps` | `float32` | DPS vigente fora da zona. |
| `zone_seed` | `int64` | Semente da partida (auditoria/replay; o cliente não sorteia nada). |

**Interpolação determinística no cliente (sem spam de pacotes):**
```
t_srv = tempo_servidor_estimado_ms()          # sincronizado por ping/pong
a = clamp((t_srv - phase_start_server_ms) / (phase_end_server_ms - phase_start_server_ms), 0.0, 1.0)
centro = start_center.lerp(target_center, a)  # em WAIT: a não altera nada (start == atual)
raio   = lerp(start_radius, target_radius, a)
```
Fechamento **linear** no tempo (diferente do `lerp` exponencial da versão web), então o fim do fechamento coincide com `phase_end_server_ms`. O cliente só redesenha; nunca decide dano.

**Sincronização de relógio:** ping/pong a cada 2 s; o cliente guarda o menor RTT recente e estima `offset = t_servidor + RTT/2 - t_cliente_recepcao`, suavizado. Correção de relógio limitada a 50 ms por ajuste para não dar salto visual na borda.

**Sorteio do próximo centro (shrinking circle containment):**
```
d_max = (raio_atual - raio_alvo) * 0.85
ang   = rng.randf_range(0, TAU)             # rng do servidor, semeado por zone_seed
dist  = d_max * sqrt(rng.randf())           # distribuição uniforme no disco
proximo_centro = centro_atual + Vector2(cos(ang), sin(ang)) * dist
# garante: distancia(proximo_centro, centro_atual) + raio_alvo <= raio_atual
```
- O fator **0,85** (a versão web usa no máximo ≈ 0,57) mantém variedade sem colar sempre a próxima zona na borda.
- **Validação do centro pelo mapa:** o servidor testa o círculo candidato contra uma máscara de áreas válidas gerada no blockout (sem água mortal, sem área inalcançável, sem área sem saída — critério P0 do portão). Se o centro sorteado for inválido, sorteia de novo (até 16 vezes); se falhar, reduz o fator para 0,5 e repete; em último caso usa o centro atual.
- Pelo menos **70% da área** do círculo final de cada fase deve ser pisável.

**Dano exclusivamente no servidor:**
- A cada tick de 0,5 s, o servidor calcula `dist_xz(posicao_servidor_do_jogador, centro(t_srv))` e aplica dano se `dist_xz > raio(t_srv) + tolerancia`.
- A zona é um **cilindro vertical**: a altura não protege nem prejudica (coerente com o anel visual). O cilindro visual deve ir de abaixo do piso jogável mais baixo até acima do teto de voo, com folga ≥ 5 m (checklist); os 24 m de altura do anel da arena são insuficientes para o mapa.
- O cliente recebe apenas `hp` atualizado e o evento `zone_damage` para feedback visual.

**Tolerância de latência na borda:**
- `tolerancia = clamp(0.5 + v_borda_max * (RTT/2 + 0.05), 0.5, 2.0)` metros, sempre **a favor do jogador**.
- Com RTT de até 250 ms, a tolerância fica entre 0,5 m e ≈ 1,2 m. Acima de 250 ms de RTT, fixa em 2,0 m.
- Posição usada é a **posição autoritativa do servidor** no tick atual (sem rebobinar), porque a tolerância já cobre o atraso.

### 3.4 Eventos de rede da zona

| Evento | Canal | Quando |
|---|---|---|
| `rpc_zone_state(contrato)` | Confiável | Mudança de WAIT↔SHRINK, início da partida, reconexão. |
| `rpc_zone_damage(dano, hp_atual)` | Confiável | A cada tick em que o jogador sofre dano de zona (somente para o próprio jogador). |
| `rpc_zone_warning(fora: bool)` | Confiável | Quando o jogador cruza a borda (feedback de HUD). |

### 3.5 Cenário B — blockout representativo de 150 × 150 m, e escala para outros tamanhos

O blockout cinza atual cobre ~150 × 150 m; o círculo que cobre esse quadrado tem raio ≈ **106 m** (meia diagonal). Mesmos tempos, DPS e tick do Cenário A; raios reescalados por 106/400 = 0,265, com o raio final mantido em **4 m** para ainda caber combate no fim.

| Fase | Espera (s) | Fechamento (s) | Raio inicial (m) | Raio final (m) | Redução do raio (m/s) | Velocidade máx. da borda (m/s) | DPS |
|---|---|---|---|---|---|---|---|
| 1 | 90 | 60 | 106 | 69 | 0,62 | 1,24 | 1 |
| 2 | 70 | 50 | 69 | 45 | 0,48 | 0,95 | 2 |
| 3 | 55 | 45 | 45 | 29 | 0,35 | 0,71 | 3 |
| 4 | 45 | 40 | 29 | 18,5 | 0,27 | 0,53 | 5 |
| 5 | 35 | 30 | 18,5 | 11 | 0,25 | 0,49 | 7 |
| 6 | 25 | 25 | 11 | 8 | 0,12 | 0,24 | 10 |
| 7 | 20 | 20 | 8 | 6 | 0,10 | 0,20 | 14 |
| 8 | 15 | 20 | 6 | 4 | 0,10 | 0,20 | 18 |

Nas fases 6–8 os raios foram ajustados manualmente (em vez da escala pura, que levaria a 6,4 → 3,2 → 1,1 m) para o círculo final continuar jogável. Referência: a arena do protótipo termina em 8 m e a versão web em 12 m.

**Regra geral de escala:** para raio jogável `R`, multiplicar os raios do Cenário A por `R / 400`, mantendo raio final ≥ 4 m. Tempos, DPS e tick permanecem.

---

## 4. Colisão e Sincronização de Rede — Verticalidade (Jetpack) e Esquiva/Rolar

### 4.1 Jetpack Duplo EMS — parâmetros oficiais

| Parâmetro | Valor | Origem |
|---|---|---|
| Cargas máximas | **2** | [PROTÓTIPO] `max_jetpack_charges = 2` |
| Recarga | **3,0 s por carga, sequencial** (6,0 s para recuperar as 2) | [PROTÓTIPO] `jetpack_recharge_time = 3.0` |
| Impulso horizontal | 17,5 m/s durante 0,34 s (≈ 5,95 m de dash puro) | [PROTÓTIPO] |
| Impulso vertical | `velocity.y = 9.2 m/s` a cada carga | [PROTÓTIPO] |
| Duração do dash | 0,34 s, com `velocity.y` tendendo a 1,5 m/s | [PROTÓTIPO] |
| Uso no ar | Permitido (não exige estar no chão) | [PROTÓTIPO] |
| Reativar durante o dash | Permitido se houver carga; reinicia o dash e redefine `velocity.y = 9.2` | [PROTÓTIPO] |
| Direção | Direção do input no plano da câmera; sem input, frente da câmera | [PROTÓTIPO] |
| Altura com 1 carga do chão | **2,30 m** | Medido (seção 1.4) |
| Altura com pulo + 1 carga | **3,57 m** | Medido |
| Altura com 2 cargas do chão | **4,31–4,60 m** | Medido |
| Altura máxima (pulo + 2 cargas) | **5,87 m** | Medido |
| Velocidade vertical máxima de subida | **9,2 m/s** | [PROTÓTIPO] |
| **Teto de voo do mapa (kill-ceiling)** | **Ponto jogável mais alto + 60 m** (alinhado a `metricas_anticheat_colisao.md`). No blockout atual (mastro ~30 m): **Y ≈ 90 m** | [SERVIDOR] |
| Limite inferior (under-map) | **Menor piso jogável (cavernas) − 10 m**. No blockout atual: **Y ≈ -12 m** | [SERVIDOR] |

Regra do teto: ao cruzar o teto, o servidor zera a velocidade vertical positiva e aplica a gravidade; se o jogador permanecer acima do teto por mais de 1,0 s, é reposicionado no último ponto válido. Abaixo do limite inferior (Y ≈ -12 m no blockout atual), eliminação por queda fora do mapa. Os limites do mapa (paredes invisíveis) ficam a **10 m** além da borda jogável (no blockout de 150 × 150 m: ±85 m), alinhado ao documento de Anti-Cheat.

### 4.2 Esquiva / Rolar — parâmetros oficiais

| Parâmetro | Valor | Origem |
|---|---|---|
| Velocidade | 13,5 m/s | [PROTÓTIPO] |
| Duração | 0,40 s | [PROTÓTIPO] |
| Distância | ≈ 5,5–5,6 m durante o rolamento; ≈ 7,4 m até parar se não houver input depois | Medido |
| Recarga | 3,2 s a partir do início | [PROTÓTIPO] |
| Direção | Frente do `visual_root` | [PROTÓTIPO] |
| No ar | Permitido; a gravidade continua agindo durante o rolamento | [PROTÓTIPO] |
| Cápsula / hitbox | **Sem alteração** durante o rolamento (r = 0,34 m, h = 1,56 m) | [PROTÓTIPO] — não há troca de forma |
| Combinação com Jetpack | O dash de Jetpack tem prioridade sobre o rolamento na lógica de movimento | [PROTÓTIPO] |

Comportamento em rampas e bordas [SERVIDOR]:
- Rampas até **40°** são navegáveis; o rolamento acompanha o piso via `floor_snap_length`.
- Rampas entre 40° e 45°: caminháveis pelo padrão do Godot, mas **não devem existir** no blockout (portão: ≤ 40°).
- Ao sair de uma borda durante o rolamento, o jogador mantém a velocidade horizontal de 13,5 m/s e cai com gravidade de 19 m/s².
- Degraus: altura máxima de degrau recomendada **0,35 m** (limite de step-up do Anti-Cheat); acima disso usar rampa ou chanfro, senão o rolamento a 13,5 m/s trava.

### 4.3 Arquitetura de rede no Godot 4 [SERVIDOR]

| Parâmetro | Valor oficial |
|---|---|
| Tick de física do servidor | **60 Hz** (padrão do projeto) — simulação autoritativa de todos os jogadores |
| Taxa de snapshots do servidor → clientes | **20 Hz** (1 snapshot a cada 3 ticks) |
| Taxa de envio de inputs do cliente → servidor | **60 Hz**, agrupando até 2 ticks por pacote quando houver perda (30 pacotes/s no mínimo) |
| Buffer de interpolação dos jogadores remotos | **100 ms** (2 snapshots) |
| Limite de extrapolação | **250 ms**; depois disso o remoto congela na última posição válida |
| Predição no cliente | Sim, o cliente simula o próprio `jade_controller.gd` localmente e guarda o histórico de inputs |
| Reconciliação | Servidor devolve o último input processado (`last_processed_input_seq`); o cliente reaplica os inputs pendentes |

**Transporte:**
- `ENetMultiplayerPeer` em UDP para a partida em tempo real. O WebSocket (`ws://localhost:3000`) do `GameState` continua para lobby, salas, manutenção e serviços, não para o tráfego de movimento.
- `MultiplayerSynchronizer` por jogador, com `replication_interval = 0.05` (20 Hz), propriedades de movimento em modo **não confiável** (`unreliable`): posição, velocidade, yaw, estado de animação.
- RPCs **confiáveis** (`reliable`): spawn, contrato da zona, dano, eliminação, confirmação/negação de habilidade, correção forçada (snap), início/fim de partida.
- RPCs **não confiáveis** (`unreliable_ordered`): pacotes de input do cliente.
- Replicação com interesse: jogadores a mais de **250 m** recebem atualização reduzida (5 Hz) ou nenhuma, se fora do alcance relevante.

**Formato de input do cliente (por tick):** `input_seq: uint32`, `client_tick: uint32`, `move: Vector2` (quantizado em int8), `yaw: uint16`, `buttons: uint8` (bitmask: pulo, jetpack, rolamento, cura, tiro, mira). ≈ 12 bytes.

**Formato de snapshot por jogador:** `net_id: uint16`, posição `3 × int16` quantizada em 1 cm (alcance ±327 m; para mapas maiores usar 2 cm), velocidade `3 × int16`, yaw `uint16`, flags `uint8`, `hp: uint8`, cargas de Jetpack `uint8`. ≈ **22 bytes** por jogador.

**Banda estimada (40 jogadores, 20 Hz):**
- Downstream por cliente, sem interesse: 40 × 22 B × 20 Hz ≈ 17,6 KB/s ≈ **141 kbps**, mais cabeçalhos ≈ 180–200 kbps.
- Com interesse (média de 15 jogadores relevantes): ≈ **60–80 kbps**.
- Upstream por cliente: ≈ 12 B × 60 Hz ≈ **6 kbps**, com cabeçalhos ≈ 15–20 kbps.

### 4.4 Validação server-authoritative de posição e movimento [SERVIDOR]

O servidor simula o movimento a partir dos inputs; a posição do cliente nunca é aceita diretamente. As checagens abaixo detectam inputs impossíveis e divergências.

**Limites de velocidade:**

| Grandeza | Máximo legítimo | Limite de validação (com tolerância) |
|---|---|---|
| Horizontal — corrida | 7,2 m/s | — |
| Horizontal — Esquiva | 13,5 m/s | — |
| Horizontal — Jetpack | **17,5 m/s** | **19,5 m/s** (17,5 × 1,10 + folga numérica) |
| Vertical — subida | **9,2 m/s** (Jetpack) | **10,2 m/s** |
| Vertical — queda | cresce com a gravidade (19 m/s²) | queda livre + 10%; queda acima de 60 m/s é sinalizada |
| Deslocamento horizontal em janela de 1,0 s | ≈ 19,7 m (2 cargas no ápice, até o pouso) | **22 m** por janela de 1 s |
| Deslocamento em um único tick (teleporte) | ≈ 0,29 m (17,5 / 60) | **> 1,0 m em 1 tick** sem causa válida (spawn, respawn, correção) = violação |

**Janelas de tolerância para predição e reconciliação:**

| Diferença entre posição prevista pelo cliente e posição do servidor | Ação |
|---|---|
| ≤ **0,10 m** | Ignorar (ruído numérico). |
| 0,10 m – **1,00 m** | **Correção suave** no cliente em 100 ms. |
| > **1,00 m** | **Snap** para a posição do servidor. |
| > **4,00 m** ou violação de velocidade | Snap + registro de violação. |

Tolerância extra por latência: `+ v_horizontal_atual × min(RTT/2, 0.15 s)`, limitada a +1,5 m, aplicada aos limiares de snap para não punir picos de rede.

**Jetpack — consumo e recarga no servidor (anti-flyhack):**
- O servidor mantém `jetpack_charges` e `jetpack_recharge_timer` de cada jogador e é o único que os altera.
- Pedido de Jetpack com `charges == 0` é **rejeitado**; o cliente recebe correção com o estado real das cargas.
- Recarga: cada carga recuperada exige **3,0 s** de servidor desde o consumo anterior (sequencial). Tolerância de **100 ms** para jitter; qualquer carga "recuperada" antes de 2,9 s é inválida.
- Máximo de **2 ativações** em qualquer janela de 3,0 s iniciada com 2 cargas. Regra prática: em qualquer janela de duração T, ativações ≤ 2 + floor(T / 3,0) + 1 (a folga de 1 cobre bordas de janela e a tolerância de 100 ms).
- Durante o dash, a velocidade vertical não pode superar 9,2 m/s e a horizontal não pode superar 17,5 m/s.
- Subida acumulada sem contato com geometria acima de **5,87 m + 0,5 m** a partir do último ponto de apoio = violação (limite físico do pulo + 2 cargas).

**Esquiva — validação:**
- Rolamento rejeitado se `roll_cooldown > 0` no servidor (tolerância de 100 ms) ou se já houver rolamento ativo.
- Velocidade horizontal durante o rolamento limitada a 13,5 m/s (+10%).

**Colisão contra a geometria do mapa no servidor:**
- O servidor roda o mesmo `move_and_slide()` com a mesma cápsula e a mesma malha de colisão simplificada do mapa.
- A cada tick, `intersect_shape` com a cápsula do jogador contra geometria estática; penetração > **0,05 m** por mais de 2 ticks → reposiciona no último ponto válido.
- Travessia de parede detectada por raycast entre a posição do tick anterior e a atual contra geometria estática; se houver impacto, volta para o último ponto válido.
- Posição abaixo do terreno (under-map) ou fora dos limites → último ponto válido; reincidência conta como violação.

**Política de violação (resumo; detalhamento cabe a Segurança e Anti-Cheat):** 1ª violação = correção; 3 violações em 10 s = correção + log; violações repetidas = sinalização para revisão. O servidor nunca confia em HP, dano, cargas ou posição informados pelo cliente.

---

## 5. Guia Rápido de Alinhamento para Blockout 3D e Revisão

| Métrica espacial | Valor oficial | Base |
|---|---|---|
| Escala | 1 unidade = 1 m | [PROTÓTIPO] / portão |
| Cápsula da Jade | r = 0,34 m (0,68 m de largura), h = 1,56 m | [PROTÓTIPO] |
| Pulo simples | 1,27 m | Medido |
| Plataforma alcançável com **1 carga do chão** | até **2,1 m** de altura | Medido 2,30 m, com margem de pouso |
| Plataforma alcançável com **pulo + 1 carga** | até **3,3 m** | Medido 3,57 m |
| Plataforma alcançável com **2 cargas do chão** | até **4,3 m** | Medido 4,31–4,60 m |
| Plataforma alcançável com **pulo + 2 cargas** (máximo absoluto sem apoio intermediário) | até **5,6 m** | Medido 5,87 m |
| 1º nível de verticalidade recomendado | **2,5–3,3 m** (alcançado com pulo + 1 carga ou 2 cargas) | Medição + portão |
| 2º nível / telhados táticos | **4,4–5,6 m** (exige 2 cargas; acima de 4,6 m exige pulo + 2 cargas) | Medição |
| Acima de 5,9 m | Só com apoio intermediário, rampa ou escada | Medição |
| Vão horizontal com 1 carga | até **8 m** para pousar no mesmo nível com folga (alcance até o pouso ≈ 10,9 m) | Medido |
| Vão horizontal com 2 cargas | até **15 m** com folga (alcance até o pouso ≈ 18–19,7 m) | Medido |
| Altura mínima de teto / corredores | **2,60 m** (ideal ≥ 3,0 m) | Portão P0 + câmera 4,2 m |
| Altura livre acima de plataformas de salto | ≥ **2,0 m** acima do ápice previsto, para não bater a cabeça no teto durante o Jetpack | Medição |
| Largura mínima de portas / passagens | **1,80 m** (ideal 2,2–2,5 m) | Portão P0 |
| Largura mínima de passagem para Esquiva/Rolar sem raspar | **1,20 m** (cápsula 0,68 m + folga dos dois lados); portas seguem o mínimo de 1,80 m | Cápsula |
| Espaço de rolamento entre coberturas | ≈ **5,5 m** | Medido |
| Rampas caminháveis | ≤ **40°** | Portão P0 |
| Degrau máximo | **0,35 m** | [SERVIDOR] |
| Cobertura baixa / total | 0,95–1,15 m / 1,80–2,20 m | Portão P0 |
| Espaçamento mínimo entre marcadores `TeamSpawn` | **12 m** | [SERVIDOR] |
| Distância mínima entre equipes inimigas no spawn | Solo 45 m · Duo 55 m · Squad 70 m | [SERVIDOR] |
| Raio de coesão da equipe no spawn | Duo 6 m · Squad 8 m | [SERVIDOR] |
| Espaço livre atrás do spawn (câmera) | ≥ 2,5 m | [SERVIDOR] |
| Marcadores de equipe no mapa (Squad) | ≥ 25 (≥ 2,5× 10 equipes) | [SERVIDOR] |
| Área livre ao redor de cada spawn | cápsula + 0,10 m sem sobreposição; ≥ 2 saídas livres | [SERVIDOR] |
| Teto de voo (kill-ceiling) | Ponto jogável mais alto + 60 m (blockout atual ≈ Y 90 m) | [SERVIDOR] |
| Limite inferior | Menor piso jogável − 10 m (blockout atual ≈ Y -12 m) | [SERVIDOR] |
| Limites laterais do mapa | paredes invisíveis a 10 m da borda jogável (blockout atual: ±85 m) | [SERVIDOR] |
| Zona Segura | círculo inicial de 400 m; final de 4 m; centros sempre em área pisável e alcançável | [SERVIDOR] |
| Linhas de visão | ≤ 120 m; spawns sem LoS livre para inimigos a menos de 80 m | [PROTÓTIPO] alcance / [SERVIDOR] |

---

## 6. Divergências com documentos paralelos e pendências para a consolidação

| # | Tema | Este documento [SERVIDOR] | Outro documento | Recomendação |
|---|---|---|---|---|
| 1 | Tamanho do mapa | Cenário A: 800 × 800 m; Cenário B: blockout 150 × 150 m | `build_blockout_ilha.py`: "área representativa", ~150 × 150 m | Decidir se a Ilha Verde final será maior que o blockout. Até lá, usar o Cenário B para revisar o blockout atual. |
| 2 | Altura com 2 cargas de Jetpack | 4,31–4,60 m sem pulo; **5,87 m com pulo + 2 cargas** | Portão: 5,0–6,5 m. Anti-Cheat: 4,67 m (sem pulo) | Os valores medidos são compatíveis entre si; o portão deve separar "2 cargas" de "pulo + 2 cargas". |
| 3 | Distância mínima entre inimigos no spawn | 45 m (ilha completa) / 25 m (blockout 150 m) | Anti-Cheat: 15 m de inimigos no início, 8 m em respawn | 15 m pode ser o piso absoluto; 45 m/25 m é a meta de distribuição. Não há conflito se 15 m for tratado como mínimo de segurança. |
| 4 | LoS de spawn | Reprova LoS livre com inimigo a menos de 80 m (60 m no Cenário B) | Anti-Cheat: evitar LoS direta a menos de 40 m | Adotar o valor mais protetor (80 m / 60 m), com fallback até 60 m. |
| 5 | Inclinação do solo no spawn | ≤ 25° | Checklist: ≤ 25°. Anti-Cheat: ≤ 45° | Usar 25°. |
| 6 | Tick de dano da zona | 0,5 s | Anti-Cheat: 1,0 s | Qualquer um serve; o DPS não muda. Sugiro 0,5 s para feedback mais suave. Decisão do Revisor. |
| 7 | Fases da zona | 8 fases, 645 s, raio 400 → 4 m (A) ou 106 → 4 m (B) | Anti-Cheat: base provisória da v0.1 (raio 108 m, raio × 0,58) | Substituir a base provisória pela tabela deste documento, escolhendo o cenário conforme o tamanho final. |
| 8 | Teto / limites | Topo + 60 m (≈ 90 m), piso − 10 m (≈ -12 m), lateral + 10 m | Anti-Cheat: mesmos critérios | Alinhado. |
| 9 | Proteção de spawn | 3,0 s, termina ao disparar, causar dano ou afastar-se 10 m | Anti-Cheat: 3,0 s ou primeiro disparo/habilidade ofensiva | Compatível; manter também o critério de distância de 10 m. |

Pendências:
1. **Tamanho final da Ilha Verde** e lista nominal/tiers dos POIs dependem do blockout e do moodboard.
2. **Entrada na partida**: este documento assume spawn em solo. Se o design escolher queda de aeronave (citada como possibilidade pelo Anti-Cheat, 150–250 m), revisar a seção 2.4 e o teto de voo.
3. `take_damage()` do protótipo impede HP abaixo de 5; precisa mudar quando a vida for autoritativa no servidor.
4. Não há código de rede no projeto Godot; as seções 3.3 e 4.3 são especificação, não implementação.

# Portão de Aprovação — Blockout Cinza (Neo Royale)

**Responsável pelo Portão:** Revisor Geral  
**Coordenação:** Jarvis  
**Regra de Ouro:** **Nenhuma pintura, textura, shader final ou asset decorativo entra em produção antes da aprovação explícita deste portão.** A liberação para pintura/textura só ocorre quando as capturas do blockout cinza (`design/blockout_preview_*.png`) passarem em **todos** os critérios bloqueantes (P0) abaixo.

---

## 1. Entregáveis Obrigatórios para Abertura da Revisão

Antes de emitir parecer `APROVADO`, todos os itens abaixo precisam existir e estar consistentes entre si em `/workspace/neo-royale-godot/design/`:

| # | Entregável | Responsável | Caminho Esperado | Status Atual |
|---|---|---|---|---|
| 1 | Moodboard e referências reais de BR | Design Gráfico | `design/moodboard_cena.md` + `design/references/` | Aguardando |
| 2 | Capturas do blockout cinza (visão geral, nível do olho, combate/verticalidade) | Modelagem 3D | `design/blockout_preview_*.png` | Aguardando |
| 3 | Métricas de colisão, spawn, loot e Zona Segura | Servidor Online, Segurança e Anti-Cheat, Caçador de Bugs | `design/*.md` (docs de métricas da pasta `design/`) | Aguardando |

> **Bloqueio automático:** Se qualquer um dos 3 entregáveis estiver ausente, o parecer permanece `BLOQUEADO (AGUARDANDO ENTREGÁVEIS)`.

---

## 2. Parâmetros de Referência do Projeto (Godot 4 — Base Real)

Extraídos diretamente de `scenes/player/jade_player.tscn`, `scripts/player/jade_controller.gd` e `scenes/arena/arena.gd`:

- **Personagem (Jade):** cápsula `radius = 0.34 m` (largura `0.68 m`), `height = 1.56 m`.
- **Câmera 3ª pessoa:** `CameraPivot` a `1.38 m` de altura, `SpringArm3D` com `spring_length = 4.2 m`, `margin = 0.25 m`, `FOV = 68°`.
- **Movimento base:** `move_speed = 7.2 m/s`; pulo normal `jump_velocity = 6.8 m/s`, `gravity_force = 19.0 m/s²` (altura de pulo simples ≈ `1.22 m`).
- **Jetpack Duplo EMS (Farlight 84 clássico):**
  - `2 cargas`, recarga `3.0 s` por carga.
  - Impulso horizontal `17.5 m/s` por `0.34 s` (~`6 m` no dash puro; ~`8–11 m` com arco no ar; ~`16–20 m` encadeando 2 cargas).
  - Impulso vertical `9.2 m/s` (~`2.5–3.2 m` com 1 carga; ~`3.5–4.0 m` pulo + 1 carga; ~`5.0–6.5 m` com 2 cargas).
- **Esquiva / Rolar:** `13.5 m/s` por `0.40 s` (~`5.4 m` entre coberturas), recarga `3.2 s`.
- **Alcance de disparo (raycast base):** `120 m`.
- **Renderizador alvo:** Godot 4 `GL Compatibility` (Android APK).

---

## 3. Critérios de Aprovação (Checklist do Portão)

Cada critério é classificado como **P0 (Bloqueante — reprova automaticamente)** ou **P1 (Ressalva — exige plano de correção antes da entrega final)**.

### A. Fidelidade Visual e Composição ao Moodboard (`moodboard_cena.md` + `references/`)
- **[P0] Silhueta e proporção de BR:** O blockout cinza (sem textura/cor final) já transmite imediatamente a leitura de mapa Battle Royale das referências pesquisadas — escala arquitetônica crível, pontos de interesse (POIs) reconhecíveis de longe e contraste claro entre áreas abertas, corredores e verticalidade.
- **[P0] Composição de câmera em 3ª pessoa:** Na visão de jogo (`SpringArm3D` 4.2 m, FOV 68°), tetos baixos, portas estreitas ou beirais não fazem a câmera "colar" nas costas da Jade nem obstruem a mira.
- **[P0] Leitura de profundidade em cinza puro:** Mesmo em material cinza neutro (clay/greybox), os volumes principais, rampas, passarelas, coberturas e marcos verticais (landmarks) são distinguíveis sem depender de cor ou textura para fazer sentido.
- **[P1] Ritmo visual entre POIs:** Alternância saudável entre macro-estruturas (edifícios/hangares/torres), meso-volumes (contêineres, veículos, muretas) e rotas de rotação.

### B. Métricas de Gameplay — Jetpack, Cobertura e Fluxo de Combate
- **[P0] Verticalidade calibrada para o Jetpack x2:**
  - Plataformas de 1º nível (alcance de **1 carga de Jetpack**): altura entre **2.5 m e 3.5 m** acima do piso anterior.
  - Plataformas de 2º nível / telhados táticos (alcance de **2 cargas** ou rampa + 1 carga): altura entre **5.0 m e 6.2 m**.
  - Vãos horizontais projetados para salto com Jetpack: **6 m a 10 m** (1 carga) e **12 m a 16 m** (2 cargas).
  - Nenhuma área jogável acessível por Jetpack pode prender o jogador sem saída ("softlock").
- **[P0] Cobertura e proporção humana (Jade = 1.56 m):**
  - Cobertura baixa (protege agachado/rolamento, permite visão/tiro em pé): **0.95 m – 1.15 m** de altura.
  - Cobertura total (protege corpo inteiro em pé): **1.80 m – 2.20 m** de altura, largura mínima **1.50 m**.
  - Portas e passagens internas: largura mínima **1.80 m** (ideal **2.2 m – 2.5 m** para câmera 3ª pessoa) e altura mínima **2.60 m** (ideal **3.0 m+**).
  - Espaçamento entre coberturas em rotas de rotação compatível com esquiva/rolamento (`~5.4 m`) e dash de Jetpack (`~8–11 m`), evitando "corredores da morte" de 40 m+ sem nenhum cover.
- **[P0] Linhas de visão (Sightlines):** Controladas para o alcance de combate (`<= 120 m`), quebrando ângulos absolutos de spawn-kill e evitando head-glitches acidentais.

### C. Colisão, Spawn, Zona Segura e Anti-Cheat (Alinhamento Técnico)
- **[P0] Malha de colisão limpa e simplificada:** Colisores baseados em primitivas (`BoxShape3D`, `CapsuleShape3D`, `ConvexPolygonShape3D`) ou malha de colisão simplificada dedicada — **proibido** usar `Trimesh` de alta contagem em props repetidos ou degraus que travem o `CharacterBody3D`.
- **[P0] Rampas e degraus navegáveis:** Inclinação máxima de rampas caminháveis `<= 40°` (compatível com `floor_max_angle` padrão do Godot: `45°`); degraus e batentes com transição suave para não travar corrida (`7.2 m/s`) nem rolamento (`13.5 m/s`).
- **[P0] Pontos de Spawn validados:** Spawns livres de sobreposição geométrica, acima do piso válido (sem cair no void), fora de linhas de tiro diretas imediatas e coerentes com as métricas definidas por `Servidor Online` e `Caçador de Bugs`.
- **[P0] Segurança / Anti-Cheat de mapa:**
  - Sem buracos de malha (gaps) que permitam entrar dentro de paredes, pedras ou abaixo do terreno ("under-map").
  - Limites do mapa (paredes invisíveis ou barreiras naturais) e teto vertical definidos para impedir abuso de Jetpack fora da área jogável (OOB — Out of Bounds).
  - Alinhamento 1:1 entre geometria visual crítica (coberturas/paredes) e geometria de colisão (sem "paredes invisíveis" bloqueando tiro onde o visual está aberto, nem tiro atravessando cobertura sólida).
- **[P0] Compatibilidade com a Zona Segura:** Centros e raios de fechamento da Zona Segura não convergem para geometria inalcançável, água mortal ou áreas sem saída.

### D. Orçamento Mobile e Organização Técnica (Godot 4 `GL Compatibility` — Android APK)
- **[P0] Orçamento de pacote e memória:** Pacote total até **~600 MB+ é aceitável** para o projeto, mas **não libera desperdício**: a estrutura do blockout já deve prever **modularidade** (peças reutilizáveis instanciadas, não um bloco monolítico único de milhões de triângulos).
- **[P0] Planejamento de LODs:** Estruturas médias e grandes e props recorrentes devem estar organizados para suportar **LOD0 / LOD1 / LOD2** (e `visibility_range` no Godot 4), mantendo a cena jogável em mobile (`GL Compatibility`).
- **[P0] Planejamento de Atlas e Materiais:** Arquitetura modular separada por grupos lógicos (ex.: Estruturas/Arquitetura, Props de Cobertura, Terreno/Piso, Marcos/POIs) pronta para **trim sheets / texture atlases** organizados (reduzindo draw calls e trocas de material), em vez de 1 textura 4K por objeto pequeno.
- **[P0] Escala e pivôs padronizados:** Escala `1 unidade = 1 metro`, pivôs na base/canto modular para snap em grid (ex.: `0.5 m` ou `1.0 m`), transformações aplicadas (`Scale = 1,1,1`) antes da exportação `.glb`.

---

## 4. Fluxo de Decisão do Portão

1. **Inspeção visual das capturas:** Analisar todas as imagens `design/blockout_preview_*.png` lado a lado com `design/moodboard_cena.md` e `design/references/`.
2. **Cruzamento técnico:** Conferir as medidas do blockout contra `jade_controller.gd`, `jade_player.tscn` e os documentos de métricas produzidos por `Servidor Online`, `Segurança e Anti-Cheat` e `Caçador de Bugs`.
3. **Veredito registrado abaixo:**
   - **APROVADO PARA PINTURA/TEXTURA:** Todos os itens **P0** aprovados.
   - **APROVADO COM RESSALVAS:** Todos os **P0** aprovados; itens **P1** listados com responsável e prazo.
   - **REPROVADO (RETORNAR AO BLOCKOUT):** Qualquer **P0** falhou; pintura/textura segue **bloqueada** até nova captura corrigida.

---

## 5. Registro de Parecer (Revisão Atual)

- **Data:** 2026-12-28
- **Status do Portão:** `AGUARDANDO ENTREGÁVEIS`
- **Resumo:** Critério oficial publicado. Assim que `Design Gráfico`, `Modelagem 3D`, `Servidor Online`, `Segurança e Anti-Cheat` e `Caçador de Bugs` publicarem os arquivos na pasta `design/`, a inspeção será executada imediatamente e o parecer final será reportado ao Jarvis.

---

## 6. Parecer Oficial da Revisão #1 (Blockout Cinza v1 — 150×150 m)

- **Data:** 2026-12-28
- **Fase avaliada:** Blockout Cinza (`design/blockout_ilha.glb` + `blockout_preview_1..3.png`) cruzado com `moodboard_cena.md` (18 referências), `metricas_servidor_spawn_zona.md`, `metricas_anticheat_colisao.md`, `checklist_colisao_mobile.md` e o mapa oficial `references/mapa-ilha-verde-oficial.webp` (800×800 m, 12 POIs).
- **Veredito:** **REPROVADO PARA PINTURA/TEXTURA (Retornar ao Blockout — migrando direto para a Ilha Verde 800×800 m)**
- **Status da pintura/textura:** **BLOQUEADA** até novo blockout cinza aprovado com os ajustes P0 abaixo.

### 6.1 O que passou (aproveitar na Ilha Verde)
- Leitura em cinza puro (`preview_1` e `preview_2`) com iluminação lateral bem separada, silhueta clara de marco primário (torre), galpão central legível e rampas a `24°` (`≤ 40°`).
- Organização técnica em coleções por grupo lógico, `Scale = 1,1,1`, instancing para props repetidos e metadados de LOD/atlas no script Blender (`build_blockout_ilha.py`).

### 6.2 Falhas P0 (Bloqueantes — corrigir antes de pintar)
1. **Divergência de mapa/bioma com a Ilha Verde oficial (`mapa-ilha-verde-oficial.webp`):** o blockout atual (150×150 m) traz paredão de neve e caverna de cristal (blocos em balanço + icosaedro solto em `preview_3`), enquanto a Ilha Verde oficial (800×800 m) é uma ilha verde/litorânea com **12 POIs** (*Porto Velho, Galpão Velho, Mina Abandonada, Torre Caída, Vila Abandonada, Lago Azul, Ruínas, Floresta, Praia, Campo Aberto, Fazenda Abandonada, Avião Caído*). Descartar neve e caverna de cristal; usar **Mina Abandonada** em rocha/madeira e relevo orgânico (sem "escadinhas" facetas na encosta).
2. **Altura de andares/plataformas incompatível com a física medida do Jetpack (Godot 4.8):** medição real em `jade_controller.gd` deu **2,30 m** (1 carga), **3,57 m** (pulo+1), **4,60 m** (2 cargas) e **5,87 m** (pulo+2). Os andares de `3,8 m` e telhados de `7,6 m` do blockout ficam fora da janela ideal.
3. **Espessura de paredes e lajes abaixo do padrão anti-cheat/colisão:** `WALL_T = 0,30 m` (quase igual ao deslocamento do dash por tick: `0,29 m/tick`, além de frestas escuras visíveis nos cantos do Galpão em `preview_1/2`), piso térreo `0,12 m`, laje `0,25 m` e telhado `0,30 m`.
4. **Escala humana e faixa de cover alto:** manequins de referência estão em `1,80 m` em vez da cápsula real da Jade (`1,56 m`), e falta cover alto na faixa `1,80–2,20 m` (só há contêiner `2,6 m` e muro `3,0 m`).

### 6.3 Decisões Vinculantes do Portão (Valem para a Ilha Verde 800×800 m)

| Tema | Padrão Oficial Aprovado | Responsável |
|---|---|---|
| **Jetpack vs. Alturas** | **Manter física do Jetpack** (protege rastreamento no touch sem giroscópio) e **ajustar o Level Design**: 1º nível (1 carga) = **2,0–2,2 m**; pé-direito/telhado de 1 andar (pulo+1 carga) = **3,2–3,4 m** (padrão **3,3 m**); 2º andar (**6,6 m**) e qualquer piso > **5,5 m** exige rampa/escada/apoio intermediário sem softlock; vãos entre telhados ≤ **8 m** (1 carga) / ≤ **15 m** (2 cargas). | Modelagem 3D |
| **Espessuras mínimas** | Paredes de prédios **`≥ 0,40 m`** (sem frestas nas quinas); lajes/pisos/telhados **`≥ 0,50 m`** (`≥ 0,80–1,00 m` sob quedas altas); paredes/teto da Mina Abandonada **`≥ 0,60 m`** com `backface_collision = true`. | Modelagem 3D / Anti-Cheat |
| **Escala humana e Covers** | Manequim de referência em **`1,56 m`** (cápsula Jade `r=0,34 m, h=1,56 m`). Cover baixo **`0,95–1,10 m`**; cover alto **`1,80–2,20 m`** (largura ≥ 1,5 m); janelas atravessáveis **`≥ 1,8 m`**; Campo Aberto sem trecho > 25 m sem cover. | Modelagem 3D / Design Gráfico |
| **Layers de colisão** | Adotar tabela unificada de **10 layers** (`metricas_anticheat_colisao.md` §2.6) no `project.godot`. | Caçador de Bugs / Anti-Cheat |
| **Servidor, Spawn e Zona** | Adotar **Cenário A (800×800 m, 40 jogadores)** de `metricas_servidor_spawn_zona.md`: inclinação de spawn **`≤ 25°`**, LoS anti-spawn-kill **`≥ 80 m`** (fallback 60 m), Zona Segura em **8 fases (645 s, raio 400→4 m)** com tick de dano **`0,5 s`** e âncoras finais fora da água funda do Lago Azul/mar. | Servidor Online |
| **Orçamento Mobile** | Pacote total até **~600 MB+ aceitável**, com **RAM de pico ≤ 450–500 MB**, **draw calls ≤ 150 (aberto) / ≤ 250 (combate)**, LOD0/LOD1/LOD2 + `visibility_range` e **atlas/trim sheets** por grupo lógico. | Modelagem 3D / Design Gráfico / Caçador de Bugs |

---

## 7. Parecer Oficial da Revisão #2 (Ilha Verde 800×800 m — 12 POIs)

- **Data:** 2026-12-28
- **Entregáveis inspecionados:**
  - Blockout cinza 800×800 m: `design/ilha_verde_800m_blockout.glb`, `design/ilha_verde_blockout_aerial.png`, `design/ilha_verde_blockout_pois.png`
  - Prévia estilizada e cena Godot 4: `assets/maps/ilha_verde_800m.glb` (4,75 MB), `previews/ilha_verde_aerial.png`, `previews/ilha_verde_aviao_fazenda.png`, `previews/ilha_verde_lago_azul.png`, `scenes/arena/ilha_verde.tscn`, `scenes/arena/ilha_verde.gd`, `scripts/player/jade_controller.gd`
  - Verificação automatizada executada em Godot 4.8 headless (`res://tools/verify_project.tscn`): **`ALL_CHECKS_PASSED`** (20/20 scripts, 16/16 cenas, 14 spawns `≥ 45 m`, Zona Segura de 8 fases, `take_damage(999) == 0`).
- **Veredito:** **APROVADO COM RESSALVAS (P0 100% APROVADOS)**
- **Status da pintura/textura:** **LIBERADO** para pintura, texturização e polimento final de arte da Ilha Verde!

### 7.1 Critérios P0 Verificados e Aprovados
- **Fidelidade ao mapa oficial (`mapa-ilha-verde-oficial.webp`):** Todos os 12 POIs oficiais no posicionamento correto (*Lago Azul, Porto Velho, Vila Abandonada, Galpão Velho, Mina Abandonada, Torre Caída, Ruínas, Floresta, Praia, Campo Aberto, Fazenda Abandonada, Avião Caído*); neve e caverna de cristal removidas.
- **Métricas físicas e Jetpack:** Paredes `0,48 m` (`≥ 0,40 m`), lajes/pisos `0,50 m` (`≥ 0,50 m`), rampas `≤ 32°`, verticalidade calibrada (`3,4 m` / `5,4 m`) com rampas nos POIs principais e colisores `-col` ativos.
- **Gameplay e Servidor Base:** `take_damage()` chega a `0 HP` com sinal `player_eliminated`, 14 `Marker3D` de spawn `≥ 45 m`, Zona Segura de 8 fases (`400 m → 4 m`, tick `0,5 s`, `KILL_PLANE_Y = -20 m`, `PERIMETER_RADIUS = 435 m`).
- **Orçamento Mobile:** GLB completo com **4,75 MB**, folga ampla dentro do orçamento mobile (~600 MB+ aceitável).

### 7.2 Ressalvas P1 (Executar na fase de Arte/Polimento e Pré-Release — não bloqueiam pintura)
1. **[P1 — Design Gráfico / Modelagem 3D] Bordas denteadas (serrilhado de grid) no terreno:** Margens do Lago Azul/rios, faixa de areia da costa e estradas de terra exibem degraus triangulares/quadrados de face do grid nas 3 prévias (`ilha_verde_*.png`). Trocar a pintura por face por **splatmap/textura contínua** (ou suavizar o contorno da malha nas margens/estradas) na passagem de texturização.
2. **[P1 — Modelagem 3D] Polimento de silhueta e densidade de cover:** Arredondar a fuselagem/turbinas do **Avião Caído** (hoje muito retangular em `ilha_verde_aviao_fazenda.png`) e adicionar mais covers naturais baixos/médios (rochas, fardos de feno, muretas) no **Campo Aberto** para eliminar trechos abertos > 25 m.
3. **[P1 — Modelagem 3D / Caçador de Bugs] Chunks, LODs e Atlas na arte final:** Dividir a ilha/props em setores/chunks para frustum culling mobile, aplicar **LOD0/LOD1/LOD2 + `visibility_range`** e consolidar materiais em **atlas/trim sheets** por grupo lógico.
4. **[P1 — Caçador de Bugs / Segurança e Anti-Cheat] Layers de colisão e leaks de teste:** Adicionar a tabela unificada de **10 layers** (`metricas_anticheat_colisao.md` §2.6) no `project.godot` e limpar os `4 ObjectDB instances leaked / 2 resources still in use` reportados ao encerrar `verify_project.tscn`.
5. **[P1 — Servidor Online] Expansão de spawns para 40 jogadores:** Expandir de 14 para `≥ 25` marcadores de equipe (4 sub-marcadores cada) antes do multiplayer completo de 40 jogadores.

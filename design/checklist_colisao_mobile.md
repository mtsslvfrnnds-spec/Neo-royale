# Checklist Técnico — Colisão, Spawn, Zona Segura e Performance Mobile (Neo Royale)

**Autor:** Caçador de Bugs  
**Destinatários:** Design Gráfico, Modelagem 3D e Revisor Geral  
**Coordenação:** Jarvis  
**Uso:** do blockout cinza até a exportação final **Blender 4.2 LTS → Godot 4 (GL Compatibility / Android APK)**  
**Documento complementar:** `design/portao_aprovacao_blockout.md` (portão do Revisor Geral). Os valores deste checklist foram **alinhados** às métricas já publicadas nesse portão; em caso de divergência futura, prevalece o valor validado no código e o portão deve ser atualizado junto.

**Legenda de severidade**

| Tag | Significado |
|---|---|
| **[P0]** | Bloqueante. Reprova a fase se falhar. |
| **[P1]** | Ressalva. Exige plano de correção com responsável antes da entrega final. |
| **[P2]** | Melhoria recomendada. Não bloqueia. |

**Legenda de origem dos valores**

- **[CÓDIGO]** — valor lido diretamente dos arquivos do repositório (caminho indicado).
- **[PORTÃO]** — valor já definido em `design/portao_aprovacao_blockout.md`.
- **[META]** — **Meta recomendada (a validar no código)**: ainda não existe no projeto.

---

## 0. Contexto do Projeto (extraído do repositório)

### 0.1 Engine e renderização

| Item | Valor encontrado | Origem |
|---|---|---|
| Versão declarada do projeto | `config/features = PackedStringArray("4.4", "GL Compatibility")` → projeto salvo com recursos do **Godot 4.4** | [CÓDIGO] `project.godot` |
| Versão citada no README | "Godot 4 (4.4+ ou 4.8-stable)" | [CÓDIGO] `README.md` |
| Binário disponível no ambiente de trabalho | `4.8.stable.official` (abrir/exportar sempre conferindo que não há migração silenciosa de formato) | ambiente |
| Renderizador | `renderer/rendering_method="gl_compatibility"` e `renderer/rendering_method.mobile="gl_compatibility"` | [CÓDIGO] `project.godot` |
| Viewport base | 1280 × 720, stretch `canvas_items`, aspect `expand` | [CÓDIGO] `project.godot` |
| Occlusion culling | **Não habilitado** (`rendering/occlusion_culling/use_occlusion_culling` ausente → padrão `false`) | [CÓDIGO] `project.godot` |
| Camadas de colisão nomeadas | **Nenhuma** (não existe seção `[layer_names]`; nenhuma cena define `collision_layer`/`collision_mask`) → tudo usa o padrão: camada 1, máscara 1 | [CÓDIGO] `project.godot`, `scenes/**/*.tscn` |
| Física | Nenhum override → `physics/3d/physics_engine = DEFAULT`, 60 ticks/s. Padrões confirmados no Godot 4.8 do ambiente: `floor_max_angle = 0,7854 rad (45°)`, `floor_snap_length = 0,1 m`, `safe_margin = 0,001 m`, máscara padrão do `SpringArm3D` = 1, máscara padrão de raycast = todas as camadas, `backface_collision = false` em `ConcavePolygonShape3D` | [CÓDIGO] `project.godot` + verificação headless |
| Importação de cenas 3D (ex.: `jade.glb`) | `nodes/use_name_suffixes=true`, `nodes/use_node_type_suffixes=true` (sufixos `-col` etc. **ativos**), `nodes/root_scale=1.0`, `meshes/generate_lods=true`, `meshes/create_shadow_meshes=true` | [CÓDIGO] `assets/characters/jade.glb.import` |

### 0.2 Personagem — Jade (`scenes/player/jade_player.tscn`, `scripts/player/jade_controller.gd`)

| Parâmetro | Valor | Observação |
|---|---|---|
| Corpo | `CharacterBody3D` | [CÓDIGO] |
| Cápsula de colisão | `CapsuleShape3D` **raio 0,34 m** (diâmetro **0,68 m**), **altura 1,56 m** | [CÓDIGO] `jade_player.tscn` |
| Posição da cápsula | centro em `y = 0,78` → a cápsula vai de **y = 0,00 a y = 1,56** a partir da origem do corpo (pés) | [CÓDIGO] |
| Malha visual da Jade (`jade.glb`, pose de repouso) | caixa envolvente ≈ **x −0,41…+0,41** (0,82 m com braços), **y 0,00…1,54**, **z −0,27…+0,20**; 1 malha, 20 superfícies/materiais, ~18,2 mil triângulos, 6 animações | medido no GLB |
| `floor_max_angle` | **não definido** → padrão **45° (0,7854 rad)** | [CÓDIGO] ausente |
| `floor_snap_length` | **não definido** → padrão **0,1 m** | [CÓDIGO] ausente |
| `floor_stop_on_slope`, `safe_margin` | **não definidos** → padrões (`true`, `0,001 m`) | [CÓDIGO] ausente |
| Degrau automático (step-up) | **não existe** no `CharacterBody3D` e o controller não implementa | [CÓDIGO] |
| Velocidade de corrida | `move_speed = 7.2` m/s | [CÓDIGO] |
| Pulo | `jump_velocity = 6.8` m/s, `gravity_force = 19.0` m/s² → altura ≈ **1,22 m** (`v²/2g`) | [CÓDIGO] + cálculo |
| Jetpack Duplo EMS | 2 cargas, recarga 3,0 s/carga, `jetpack_horizontal_boost = 17.5` m/s por `0.34` s (≈ 5,95 m de dash puro), `jetpack_vertical_boost = 9.2` m/s | [CÓDIGO] |
| Alcance vertical do Jetpack | 1º nível **2,5–3,5 m**; 2º nível/telhados **5,0–6,2 m** | [PORTÃO] |
| Esquiva / Rolar | `roll_speed = 13.5` m/s × `roll_duration = 0.40` s ≈ **5,4 m**; recarga 3,2 s | [CÓDIGO] |
| Vida | `max_hp = 100`; `take_damage()` limita o HP mínimo a **5** (`hp = maxi(5, hp - amount)`) → **hoje o dano não elimina**; dano letal da Zona Segura exige rever essa regra | [CÓDIGO] |

### 0.3 Câmera 3ª pessoa e tiro

| Parâmetro | Valor | Observação |
|---|---|---|
| `CameraPivot` | altura **1,38 m** | [CÓDIGO] `jade_player.tscn` |
| `SpringArm3D` | deslocamento local **(+0,35; +0,15; 0)** → origem do braço a ≈ **1,53 m**; `spring_length = 4.2` m; `margin = 0.25` m | [CÓDIGO] |
| Inclinação da câmera | `camera_pitch` limitado a **−0,85…+0,55 rad** (≈ −48,7°…+31,5°) | [CÓDIGO] `jade_controller.gd` |
| FOV | **68°** | [CÓDIGO] |
| Máscara do `SpringArm3D` | não definida → padrão (camada 1). Hoje colide com tudo que está na camada 1 | [CÓDIGO] ausente |
| Tiro | `shot_fired` sai da **posição da câmera** na direção `−Z` da câmera; `arena.gd` faz `intersect_ray` até **120 m**, excluindo só o RID do jogador, **sem máscara** (padrão: todas as camadas) | [CÓDIGO] `arena.gd` |
| Consequência | Como o raio parte da câmera (atrás e deslocada 0,35 m à direita), **qualquer colisor entre a câmera e a Jade** (parede, cover, moldura de janela) pode bloquear o tiro mesmo com a mira livre à frente da personagem | análise |

### 0.4 Arena e Zona Segura atuais (`scenes/arena/`)

| Item | Estado atual | Origem |
|---|---|---|
| Conteúdo da pasta | `arena.tscn`, `arena.gd` (+ `.uid`). **Não há** cenas/scripts de spawn, loot ou mapa final | inspeção |
| Piso | `Ground` = caixa **90 × 1 × 90 m**, topo em `y = 0`, ocupa x/z de −45 a +45 | [CÓDIGO] `arena.tscn` |
| Plataformas | 3 caixas **6 × 3,2 × 6 m**: Norte topo **3,2 m**, Leste topo **4,4 m**, Oeste topo **3,2 m** | [CÓDIGO] |
| Perímetro | **Sem paredes, sem kill-plane**: é possível sair andando pela borda e cair no vazio sem tratamento | [CÓDIGO] |
| Spawn da Jade | `(0; 0,2; 6)` — origem 0,2 m acima do piso | [CÓDIGO] |
| Bots-alvo | 4 `StaticBody3D` com cápsula raio 0,45 / altura 1,65 em `(-6,1,-8)`, `(7,1,-10)`, `(13, 5.4, -4)`, `(-13, 4.2, 5)` | [CÓDIGO] `arena.gd` |
| Zona Segura visual | `SafeZoneRing` = `CylinderMesh` raio 1, **altura 24 m**, centro `y = 12` (cobre y 0…24), escala inicial 36 → **raio 36 m**; material transparente, `cull_mode = 2`, emissão | [CÓDIGO] `arena.tscn` |
| Zona Segura lógica | `safe_zone_radius = 36.0`, `min_safe_zone_radius = 8.0`, encolhe em `_process`: `safe_zone_radius - delta * 0.45` (≈ 62 s até o mínimo) | [CÓDIGO] `arena.gd` |
| Centro da zona | **fixo na origem**; não há raio-alvo por fase, nem fases, nem âncoras | [CÓDIGO] |
| Dano da zona | **Não existe**: o raio só é desenhado e exibido no HUD | [CÓDIGO] |
| Autoridade | **Não existe**: `GameState` guarda perfil, lobby, `selected_map = "Ilha Verde"`, `team_size = "4 TPP"` e URLs de servidor (`server_http_url`, `server_ws_url`), mas **nenhum estado de partida/zona** | [CÓDIGO] `game_state.gd` |
| Ambiente | `glow_enabled = true`; `DirectionalLight3D` com `shadow_enabled = true` | [CÓDIGO] `arena.tscn` |

### 0.5 Riscos já identificados no estado atual (para referência)

- **[P1]** Zona encolhe por **acúmulo de `delta` local** em `_process`: qualquer pausa, hitch, entrada tardia ou diferença de FPS/tempo entre clientes gera raio diferente. Migrar para cálculo por **timestamp** (seção 3.2).
- **[P1]** Cilindro da zona tem 24 m de altura: com Jetpack e mapa com desnível, a barreira visual pode terminar abaixo do jogador enquanto o cálculo 2D continua valendo.
- **[P1]** Sem perímetro/kill-plane na arena de teste.
- **[P1]** Tiro parte da câmera sem máscara dedicada (risco de bloqueio por geometria atrás/ao lado da Jade).
- **[P2]** `take_damage()` nunca deixa o HP abaixo de 5.

---

## 1. Pipeline Blender → Godot 4 (Exportação Segura de Colisão)

### 1.1 Preparação no Blender

- [ ] **[P0]** Unidade da cena: `Unit Scale = 1.0`, sistema métrico, **1 unidade Blender = 1 metro** ([PORTÃO]). Conferir com a cápsula de referência da Jade (cilindro de 0,68 m de diâmetro × 1,56 m de altura) posicionada ao lado das peças.
- [ ] **[P0]** **Aplicar todas as transformações** antes de exportar: `Ctrl+A → All Transforms` (Location quando o pivô deve ir para a origem do mundo/módulo, Rotation e **Scale**). Resultado obrigatório: **Scale = (1, 1, 1)** e Rotation = (0, 0, 0) em todo objeto exportado ([PORTÃO]).
- [ ] **[P0]** Proibido escala **negativa** (espelhamento por escala −1): inverte a orientação das faces e das normais, gerando colisão de face única invertida. Espelhar com modificador *Mirror* aplicado.
- [ ] **[P0]** Proibido escala **não uniforme** em objeto com colisor: o Godot importa a escala no nó e formas como cápsula/esfera não aceitam escala não uniforme de forma confiável.
- [ ] **[P0]** Pivôs na base ou no canto modular para snap em grid de **0,5 m ou 1,0 m** ([PORTÃO]).
- [ ] **[P1]** Modificadores (Mirror, Array, Bevel, Solidify, Decimate) **aplicados** ou marcados para aplicar na exportação; nada de geometria "virtual" que não chega ao GLB.
- [ ] **[P0]** Exportação **glTF 2.0 / GLB** com **+Y Up** (padrão do exportador glTF do Blender; converte o Z-up do Blender). No Godot, conferir: chão horizontal no plano XZ, **+Y para cima**, frente dos assets orientada para **−Z**.
- [ ] **[P0]** Teste de orientação: importar um módulo "seta" apontando para a frente no Blender e verificar no Godot que ele aponta para **−Z**.

### 1.2 Normais e integridade da malha

- [ ] **[P0]** `Mesh → Normals → Recalculate Outside` em todas as malhas de colisão; nenhuma face com normal invertida.
- [ ] **[P0]** Sem vértices duplicados (`Merge by Distance`, tolerância ≤ 0,0001 m), sem faces degeneradas (área ~0), sem arestas soltas.
- [ ] **[P0]** Malhas de colisão de nível **fechadas/manifold** onde delimitam volume (sem buracos).
- [ ] **[P1]** Sem faces coplanares sobrepostas (z-fighting visual e contatos duplicados na física).
- [ ] **[P1]** Tangentes: manter `meshes/ensure_tangents=true` apenas se houver normal map; caso contrário, desligar economiza memória de vértice.

### 1.3 Convenções de nomenclatura (sufixos de importação do Godot 4)

Os sufixos estão **ativos** no projeto (`use_name_suffixes=true`, `use_node_type_suffixes=true`). Aceitam `-`, `_` ou `$` e não diferenciam maiúsculas.

| Sufixo no nome do objeto | Resultado na importação | Uso recomendado no Neo Royale |
|---|---|---|
| `-col` | Mantém a malha visível e adiciona um `StaticBody3D` filho com **`ConcavePolygonShape3D`** (trimesh) usando a **mesma geometria** | Só para terreno/estruturas estáticas **já simplificadas** e sem degraus/detalhes |
| `-convcol` | Mantém a malha visível e adiciona colisão **`ConvexPolygonShape3D`** | Props convexos simples (caixas, pedras maciças) |
| `-colonly` | **Remove a malha** e cria `StaticBody3D` com colisão trimesh | **Padrão para colisor dedicado**: malha de colisão simplificada, invisível, separada da visual |
| `-convcolonly` | **Remove a malha** e cria colisão convexa (com decomposição convexa) | Props de cover, rochas, contêineres — preferível a trimesh |
| `-occ` / `-occonly` | Cria `OccluderInstance3D` (mantendo ou substituindo a malha) | Oclusores simplificados de prédios/rochas grandes |
| `-navmesh` | Converte em malha de navegação | Bots, se houver navegação |
| `-noimp` | Remove o nó na importação | Guias, cápsulas de referência, helpers de blockout |

- [ ] **[P0]** Todo colisor dedicado segue o padrão `<NomeDoAsset>_COL-colonly` (trimesh simplificado) ou `<NomeDoAsset>_COL-convcolonly` (convexo).
- [ ] **[P0]** A malha visual **não** recebe `-col` quando existe colisor dedicado (evita colisão duplicada: visual detalhada + colisor simplificado no mesmo lugar).
- [ ] **[P0]** Props repetidos (vegetação, caixas, barris) **não** usam trimesh (`-col`/`-colonly`): usar primitivas (`BoxShape3D`, `CapsuleShape3D`, `CylinderShape3D`) ou convexo ([PORTÃO]).
- [ ] **[P1]** Preferir **primitivas** sempre que possível: melhor desempenho e contato mais estável que trimesh/convexo.
- [ ] **[P0]** Após importar, abrir a cena importada (ou cena herdada) e conferir na árvore: existe exatamente **um** corpo de colisão por peça colidível, e nenhum colisor "fantasma" vindo da malha visual.
- [ ] **[P1]** Não editar a cena importada diretamente; criar **cena herdada** (`New Inherited Scene`) para ajustes de camada/máscara, para que reexportar o GLB não apague as correções.

### 1.4 Malha visual × colisor simplificado

- [ ] **[P0]** Colisor com **≤ 5%** dos triângulos da malha visual em estruturas grandes; props de cover com **primitivas** (1 forma) ou convexo com **≤ 32 vértices**. **[META]**
- [ ] **[P0]** Desvio máximo entre silhueta visual e colisor em superfícies de gameplay (cover, paredes, rampas): **≤ 0,05 m** para dentro ou para fora ([PORTÃO]: alinhamento 1:1).
- [ ] **[P0]** Detalhes decorativos (frisos, tubulações, placas, folhagens, antenas) **sem colisão** ou fora do volume de passagem.
- [ ] **[P1]** Chanfro/arredondamento de **0,05–0,10 m** nas quinas verticais de colisores de cover e paredes para evitar "snagging".

### 1.5 Camadas e máscaras de colisão

**Estado atual:** nenhuma camada nomeada; tudo na camada 1 / máscara 1. **Proposta [META] (a validar no código e registrar em `project.godot → [layer_names] → 3d_physics`):**

| Camada | Nome proposto | Quem ocupa | Observação |
|---|---|---|---|
| 1 | `world` | Terreno, prédios, rampas, covers, perímetro | Padrão atual; mantém compatibilidade |
| 2 | `player` | `CharacterBody3D` da Jade e de outros jogadores/bots | |
| 3 | `shot` | Hitboxes de tiro de covers/paredes quando diferentes do movimento; hitboxes de personagens | Usada pelo raycast de tiro |
| 4 | `camera` | Reservada para bloqueadores exclusivos de câmera (uso opcional) | `SpringArm3D` deve colidir com `world` (e com `camera`, se usada) |
| 5 | `trigger` | `Area3D` de spawn, loot, kill-plane, zona, portas | Sem bloquear movimento |
| 6 | `movement_only` | Colisor liso de rampa sobre escada, "tampas" de grades decorativas | Bloqueia movimento, **não** bloqueia tiro/visão |
| 7 | `projectile` | Projéteis físicos, se existirem | |

Máscaras propostas **[META]**:

- [ ] **[P0]** Jade (`CharacterBody3D`): camada `player`; máscara = `world` + `player` + `movement_only`.
- [ ] **[P0]** `SpringArm3D`: máscara = `world` (+ `movement_only` se esses volumes devem afastar a câmera). **Não** incluir `player` nem `trigger`.
- [ ] **[P0]** Raycast de tiro (`PhysicsRayQueryParameters3D.collision_mask`): `world` + `shot` + `player`. **Excluir** `movement_only`, `camera` e `trigger`. Hoje o raio não define máscara (atinge tudo).
- [ ] **[P1]** Raycast de tiro deve ignorar colisores entre a câmera e a Jade **ou** partir de um ponto à frente da câmera/na altura do ombro, validando linha câmera→alvo e cano→alvo (corrige bloqueio por geometria atrás da personagem). Decisão a registrar no código.
- [ ] **[P0]** `Area3D` de triggers: camada `trigger`, máscara apenas `player`.
- [ ] **[P1]** Nomes das camadas registrados no `project.godot` para aparecerem no editor e evitar erro humano.

---

## 2. Pontos Críticos de Colisão no Mapa 3D

### 2.1 Rampas e escadas

Referência: `floor_max_angle` padrão **45°**; corrida **7,2 m/s**; rolamento **13,5 m/s**; `floor_snap_length` padrão **0,1 m**; pulo ≈ **1,22 m**.

- [ ] **[P0]** Rampas caminháveis com inclinação **≤ 40°** ([PORTÃO]), deixando 5° de margem até o limite de 45°. Medir no Blender com a ferramenta de ângulo, não "no olho".
- [ ] **[P0]** Superfícies entre **40° e 45°** só como transição curta; acima de **45°** a superfície é parede: não pode existir trecho "quase rampa" onde o jogador escorrega de forma imprevisível.
- [ ] **[P0]** **Escadas**: degraus visuais recebem por cima um **colisor de rampa lisa** (plano inclinado ≤ 35° **[META]**), na camada `movement_only` se a escada tiver vazados que devem deixar passar tiro; caso contrário, o colisor liso substitui a colisão dos degraus.
- [ ] **[P0]** Altura de espelho de degrau sem rampa lisa: **não recomendado**. Se inevitável, espelho **≤ 0,10 m** (limitado pelo `floor_snap_length` padrão de 0,1 m) e piso do degrau ≥ 0,30 m **[META]** — ou aumentar `floor_snap_length` no controller e registrar a mudança.
- [ ] **[P0]** **Transição piso→rampa e rampa→piso**: sem degrau/ressalto na junção (diferença ≤ 0,02 m **[META]**); sem fresta entre as duas malhas de colisão (sobrepor colisores em ≥ 0,05 m por baixo).
- [ ] **[P0]** Teste de subida e descida correndo (**7,2 m/s**) e rolando (**13,5 m/s**) em linha reta e em diagonal: sem travar, sem "pular" degrau, sem perder `is_on_floor()` de forma intermitente (animação piscando entre `Run` e `Jump`).
- [ ] **[P1]** Descida de rampa: verificar se o `floor_snap_length` de 0,1 m mantém o personagem colado; se houver "saltinhos", avaliar aumentar para **0,2–0,3 m** **[META]** e revalidar.
- [ ] **[P1]** Topo de rampa com Jetpack: pousar vindo de cima na rampa não pode lançar o jogador para fora nem prender em quina.
- [ ] **[P1]** Rampas laterais/encostas de terreno: mesma regra de ≤ 40° nas rotas principais; encostas acima disso devem ser claramente "não escaláveis" visualmente.

### 2.2 Janelas, portas e vãos

Referência: cápsula **0,68 m** de diâmetro × **1,56 m**; câmera com braço de **4,2 m**, margem **0,25 m**, deslocada **0,35 m** à direita.

- [ ] **[P0]** Portas e passagens internas: largura mínima **1,80 m**, ideal **2,2–2,5 m**; altura mínima **2,60 m**, ideal **3,0 m+** ([PORTÃO]).
- [ ] **[P0]** Janelas atravessáveis (pulo/Jetpack/vault): vão livre mínimo **1,20 m de largura × 1,80 m de altura** **[META]**; peitoril ≤ **1,00 m** se a intenção é entrar pulando (pulo ≈ 1,22 m) **[META]**.
- [ ] **[P0]** Janelas **não** atravessáveis: vidro/grade com colisão de movimento fechando o vão por completo; nada de fresta ≥ 0,30 m onde a cápsula possa se encaixar.
- [ ] **[P0]** Molduras, batentes e peitoris sem saliência de colisão > 0,05 m para dentro do vão.
- [ ] **[P0]** **Separação movimento × tiro/visão**: grades, venezianas e vidros quebráveis podem bloquear movimento, mas a regra de tiro deve ser explícita — se o visual deixa ver/atirar através, o colisor de tiro não pode bloquear (usar camada `movement_only`); se bloqueia visão, deve bloquear tiro.
- [ ] **[P0]** **Câmera em 3ª pessoa**: ao atravessar portas e ao encostar de costas em paredes/janelas, a câmera não "cola" nas costas da Jade nem atravessa a parede ([PORTÃO]). Testar com `SpringArm3D` (margem 0,25 m) em todos os vãos.
- [ ] **[P1]** Interiores com pé-direito: teto interno **≥ 3,0 m** **[META]** para a câmera não bater no teto ao olhar para baixo (pitch até +0,55 rad levanta a câmera atrás da Jade).
- [ ] **[P1]** Esquiva/rolamento (13,5 m/s) atravessando porta: sem atravessar a parede lateral por tunelamento; paredes com espessura ≥ **0,20 m** **[META]**.
- [ ] **[P1]** Dash de Jetpack (17,5 m/s) contra moldura de janela: sem atravessar geometria fina.

### 2.3 Entradas de cavernas, túneis e interiores

- [ ] **[P0]** Entrada de caverna/túnel: largura livre **≥ 2,5 m** e altura livre **≥ 3,0 m** **[META]** (cápsula 0,68 × 1,56 m + espaço para o `SpringArm3D` recuar sem colapsar a câmera).
- [ ] **[P0]** **Proibido colisor de face única sem espessura** (plano simples) em paredes de caverna, tetos e terreno: dar espessura **≥ 0,30 m** **[META]** ou volume fechado. `ConcavePolygonShape3D` colide por padrão só pela frente (`backface_collision = false`): por trás, o jogador atravessa.
- [ ] **[P0]** **Selagem de frestas** entre rochas modulares e terreno: nenhuma abertura ≥ **0,10 m** **[META]** entre peças; sobrepor as peças em ≥ 0,20 m ou usar saia/rodapé de colisão.
- [ ] **[P0]** Teto de caverna com colisão contínua; sem "bolsões" acima do teto acessíveis por Jetpack que prendam o jogador.
- [ ] **[P0]** Teste com Jetpack dentro de túnel: bater no teto não pode empurrar o jogador para dentro da rocha nem atravessar o teto.
- [ ] **[P1]** Câmera em túnel: com espaço reduzido, o `SpringArm3D` encurta; garantir que a câmera não entre na malha (margem 0,25 m) e não mostre o interior oco das rochas (faces internas/backfaces visíveis).
- [ ] **[P1]** **Occlusion culling sem pop-in**: oclusores (`-occ`/`-occonly`) de cavernas/prédios devem ser **ligeiramente menores** que a geometria real e nunca cobrir uma abertura visível; testar entrando/saindo em velocidade de Jetpack. Lembrar que `use_occlusion_culling` está **desligado** hoje e que o custo é de CPU — medir antes/depois em aparelho intermediário.
- [ ] **[P1]** Iluminação interna em GL Compatibility: evitar luzes dinâmicas extras; usar luz ambiente/baked.

### 2.4 Quinas de cover baixo e cover alto

Referência ([PORTÃO]): cover baixo **0,95–1,15 m**; cover alto **1,80–2,20 m**, largura mínima **1,50 m**; Jade **1,56 m**.

- [ ] **[P0]** Todo cover classificado e dentro da faixa: **baixo 0,95–1,15 m**, **alto 1,80–2,20 m**. Alturas intermediárias (1,20–1,75 m) proibidas em covers de combate, pois geram ambiguidade de tiro/visão **[META]**.
- [ ] **[P0]** Largura mínima de cover alto **1,50 m** ([PORTÃO]).
- [ ] **[P0]** Colisores de cover: **primitivas** (`BoxShape3D`) ou convexo simples; quinas verticais chanfradas **0,05–0,10 m** **[META]** para o strafe (corrida lateral) e o rolamento deslizarem sem prender.
- [ ] **[P0]** Teste de strafe e rolamento rente a cada tipo de cover, nos dois sentidos e em diagonal: sem "snagging", sem parada brusca.
- [ ] **[P0]** **Alinhamento silhueta × hitbox de tiro**: diferença ≤ **0,05 m** **[META]**. Sem **parede invisível** (colisor maior que o visual bloqueando tiro no peek) e sem **tiro atravessando** cover sólido (colisor menor que o visual).
- [ ] **[P0]** **Head-glitch**: o topo do colisor de tiro não pode ficar acima do topo visual; borda superior do cover sem rebaixo visual que exponha a cabeça enquanto o colisor protege.
- [ ] **[P1]** Topo de cover baixo plano e com colisão: se o jogador puder subir (pulo 1,22 m alcança cover baixo de até 1,15 m), o topo deve ser pousável sem prender e sem permitir sair do mapa.
- [ ] **[P1]** Espaçamento entre covers compatível com rolamento (~5,4 m) e dash de Jetpack (~8–11 m); sem corredores de 40 m+ sem cover ([PORTÃO]).
- [ ] **[P1]** Câmera sobre o ombro direito (+0,35 m): testar peek pelos dois lados do cover; o lado esquerdo não pode ser prejudicado por colisor de câmera maior que o visual.

### 2.5 Queda fora do mapa

- [ ] **[P0]** **Perímetro contínuo** ao redor de toda a área jogável, sem brechas ≥ 0,10 m, feito de barreiras naturais (penhascos, água, muros) + colisão invisível quando necessário ([PORTÃO]).
- [ ] **[P0]** **Anti-climb / teto vertical**: altura do perímetro e teto invisível acima do alcance máximo de **2 cargas de Jetpack + pulo** a partir do ponto mais alto acessível, com folga ≥ **3 m** **[META]**. Nenhuma saliência, beiral ou rocha junto ao perímetro pode servir de degrau para escalar.
- [ ] **[P0]** **Volume de segurança / kill-plane**: `Area3D` abaixo do mapa (ex.: **10 m abaixo do ponto mais baixo jogável** **[META]**) que recupera o jogador para o último ponto seguro válido **ou** o elimina de forma determinística — regra única, igual para todos, registrada no código.
- [ ] **[P0]** Auditoria de **junções de terreno** (tiles/chunks): sem fendas entre chunks; sobreposição vertical nas bordas.
- [ ] **[P0]** Bordas de **água e penhasco**: regra definida (água rasa caminhável? água profunda = eliminação/recuperação?) e colisão coerente com o visual; sem "prateleira invisível" sobre a água.
- [ ] **[P1]** Queda de altura com Jetpack: usar a segunda carga antes de tocar o chão não pode atravessar o piso (velocidade de queda alta + piso fino). Pisos/terreno com espessura de colisão ≥ **0,50 m** **[META]**.
- [ ] **[P1]** A arena de teste atual (90 × 90 m) **não tem** perímetro nem kill-plane: registrar como pendência antes de usá-la como base do mapa.

---

## 3. Prevenção de Spawn Preso em Geometria e Dessincronia de Zona Segura

### 3.1 Spawns de jogadores e loot

**Estado atual:** não há sistema de spawn; a Jade é posicionada fixa em `(0; 0,2; 6)` na cena.

- [ ] **[P0]** Todo ponto de spawn candidato passa por **raycast de solo** de cima para baixo (camada `world`): precisa atingir piso válido; se não atingir, ponto rejeitado.
- [ ] **[P0]** **Inclinação do solo** no ponto ≤ **25°** **[META]** (normal do impacto com `normal.y ≥ cos(25°) ≈ 0,906`).
- [ ] **[P0]** **Teste de cápsula** com `PhysicsShapeQueryParameters3D` + `intersect_shape`: cápsula de raio **0,34 + 0,10 = 0,44 m** e altura **1,56 + 0,10 = 1,66 m** **[META]**, posicionada com a base **0,05–0,20 m** acima do solo encontrado; resultado precisa ser **vazio** (máscara `world` + `player` + `movement_only`).
- [ ] **[P0]** **Clearance vertical** acima do spawn ≥ **3,0 m** **[META]** (raycast para cima), evitando spawn sob marquises baixas onde a câmera colapsa.
- [ ] **[P0]** **Distância mínima de paredes e props**: ≥ **1,0 m** para jogadores e ≥ **0,5 m** para loot **[META]** (medida horizontal até o colisor mais próximo).
- [ ] **[P0]** Loot: raycast de solo + teste de forma do item com folga de 0,10 m; item não pode nascer dentro de cover, embaixo do piso ou flutuando > 0,10 m.
- [ ] **[P0]** **Fallback determinístico**: se o ponto falhar, tentar deslocamentos fixos em ordem fixa (ex.: anel de 8 direções a 1,5 m, depois 3,0 m) e, por fim, um **spawn seguro pré-validado** por POI. Mesma entrada → mesmo resultado em todos os clientes/servidor (nada de aleatório sem seed compartilhada).
- [ ] **[P0]** Spawn nunca dentro de rocha, abaixo do terreno, fora do perímetro ou em área que a Zona Segura já fechou no momento do spawn.
- [ ] **[P1]** Spawns fora de linhas de tiro diretas imediatas ([PORTÃO]).
- [ ] **[P1]** Ferramenta de auditoria: script `@tool`/cena de teste que percorre todos os `Marker3D` de spawn/loot e gera relatório com aprovados/reprovados e motivo. **[META]**
- [ ] **[P1]** Revalidar spawns a cada alteração de blockout/colisão (os pontos podem ficar inválidos quando um prop muda de lugar).

### 3.2 Zona Segura (Safe Zone)

**Estado atual:** raio visual 36 → 8 m, centro fixo, encolhimento por `delta` em `_process`, cilindro de 24 m de altura, sem dano, sem autoridade.

- [ ] **[P0]** **Fonte única de verdade**: o estado da zona pertence à **autoridade da partida** (servidor; ou o host/estado local único enquanto não houver rede). Clientes **não** simulam o encolhimento por conta própria; apenas interpolam o estado recebido.
- [ ] **[P0]** Estado mínimo replicado: **centro 2D** (`Vector2(x, z)`), **raio atual** (derivado), **raio inicial/alvo**, **centro-alvo**, **instante de início** e **duração/instante de fim** da fase, **índice da fase**.
- [ ] **[P0]** **Cálculo por tempo absoluto, não por acúmulo de `delta`**: `t = clamp((agora - inicio) / duracao, 0, 1)`; `raio = lerp(raio_inicial, raio_alvo, t)`; `centro = centro_inicial.lerp(centro_alvo, t)`. Substituir o padrão atual `safe_zone_radius -= delta * 0.45`.
- [ ] **[P0]** Relógio comum: usar tempo do servidor sincronizado (ou tempo desde o início da partida definido pela autoridade), não o tempo local de cada cliente.
- [ ] **[P0]** **Sincronia visual × dano**: a malha/shader da barreira e o cálculo de dano usam **o mesmo raio e o mesmo centro** no mesmo frame. Escala do cilindro = raio atual (como hoje: `scale = Vector3(r, 1, r)` com malha de raio 1) e posição XZ = centro atual.
- [ ] **[P0]** **Dano em 2D (plano XZ)**: `fora = Vector2(p.x, p.z).distance_to(centro) > raio`. A altura `y` do jogador **não** entra no cálculo.
- [ ] **[P0]** **Altura do cilindro** cobre todo o desnível vertical do mapa **mais** o alcance vertical do Jetpack: de abaixo do ponto mais baixo jogável até acima do teto anti-climb, com folga ≥ 5 m **[META]**. Os 24 m atuais são insuficientes para um mapa com relevo + Jetpack.
- [ ] **[P1]** Barreira visível de dentro e de fora (material atual usa `cull_mode = 2`); conferir transparência/overdraw em mobile.
- [ ] **[P0]** **Âncoras válidas para o fechamento final**: lista de centros candidatos pré-validados (solo plano, dentro da área jogável, fora de rocha/prédio fechado/água mortal, com espaço para combate no raio mínimo de 8 m). O centro final é sorteado **pela autoridade** com seed da partida.
- [ ] **[P0]** Todo círculo intermediário alcançável a partir do anterior (sem exigir atravessar área inalcançável) ([PORTÃO]).
- [ ] **[P0]** Regra de dano letal definida: hoje `take_damage()` limita HP mínimo a 5 — a zona precisa de caminho de eliminação real.
- [ ] **[P1]** **Reconexão**: ao reconectar, o cliente recebe o estado completo da zona (fase, centros, raios, timestamps) e recalcula pelo tempo atual; nunca reinicia do raio 36.
- [ ] **[P1]** **Latência**: com 150–300 ms de atraso simulado e perda de pacotes, a diferença de raio entre cliente e autoridade ≤ **0,25 m** **[META]**; dano aplicado pela autoridade, com feedback visual coerente.
- [ ] **[P1]** Teste de hitch/pausa: congelar o app por alguns segundos e voltar — a zona deve "pular" para o raio correto do tempo atual, não continuar de onde parou.
- [ ] **[P2]** HUD mostra raio/tempo da fase a partir do mesmo estado (hoje mostra `int(safe_zone_radius)`).

---

## 4. Orçamento de Performance Mobile (Meta ~600 MB+ com folga)

> A meta de **~600 MB+** é tratada aqui como **teto de memória em tempo de execução** em aparelhos intermediários. Pacote em disco e memória RAM são coisas diferentes: texturas comprimidas em disco ocupam bem mais quando descomprimidas/na GPU. Todos os números abaixo são **[META]** até medição em aparelho real.

### 4.1 Orçamento de memória

- [ ] **[P0]** **Teto operacional seguro ≤ 450–500 MB em pico** (partida completa, POI mais denso, combate com efeitos), mantendo **≥ 100 MB de folga** dentro de ~600 MB e evitando OOM (low-memory killer do Android / jetsam do iOS).
- [ ] **[P0]** Distribuição-alvo do pico **[META]**:

| Categoria | Orçamento-alvo | Observação |
|---|---|---|
| Runtime Godot + drivers + buffers de render | 120–150 MB | GL Compatibility, framebuffer 720p, shadow map |
| Texturas / VRAM (mundo + personagens + UI) | 150–180 MB | Comprimidas ETC2/ASTC com mipmaps |
| Malhas + colisores + LODs | 50–70 MB | Colisores simplificados (seção 1.4) |
| Áudio | 25–40 MB | Músicas em streaming (OGG), SFX curtos |
| UI / HUD / fontes | 20–30 MB | Atlas de UI |
| Scripts, física, partículas, margem | 30–40 MB | |
| **Total pico** | **≤ 450–500 MB** | |

- [ ] **[P0]** Medir em aparelho Android intermediário (3–4 GB RAM) e iPhone equivalente: `Performance.MEMORY_STATIC`, `Performance.RENDER_VIDEO_MEM_USED`, `Performance.RENDER_TEXTURE_MEM_USED` + memória do processo pelo sistema (`adb shell dumpsys meminfo`). Registrar pico por POI.
- [ ] **[P1]** Sem crescimento contínuo de memória ao longo da partida (vazamento): comparar início × fim de 3 partidas seguidas; variação ≤ 5% **[META]**.
- [ ] **[P1]** Tela de carregamento libera recursos do lobby antes de carregar a arena.

### 4.2 Draw calls

- [ ] **[P0]** **Área aberta (rotação entre POIs): ≤ 150 draw calls/frame** **[META]**.
- [ ] **[P0]** **Combate em POI denso (efeitos, vários jogadores): ≤ 250 draw calls/frame** **[META]**.
- [ ] **[P0]** Medir com `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` e `RENDER_TOTAL_OBJECTS_IN_FRAME` nos piores pontos de vista.
- [ ] **[P0]** Vegetação e props repetidos (grama, arbustos, pedras pequenas, caixas) em **`MultiMeshInstance3D`**, divididos por região/chunk para o frustum culling continuar funcionando.
- [ ] **[P1]** Agrupar por material: mesmo material = possibilidade de batching; evitar material único por objeto.
- [ ] **[P1]** **Overdraw/transparência**: limitar superfícies transparentes sobrepostas (folhagem alpha, partículas, barreira da zona). Folhagem preferencialmente com **alpha scissor** em vez de alpha blend; partículas com área de tela limitada.
- [ ] **[P1]** Objetos estáticos pequenos que compartilham material podem ser mesclados por chunk (menos nós, menos chamadas).

### 4.3 LODs e Culling

- [ ] **[P0]** `meshes/generate_lods=true` mantido na importação (já é o padrão do projeto) e LODs conferidos visualmente (sem buracos/silhueta quebrada).
- [ ] **[P0]** Faixas de `visibility_range` para HLOD/props **[META]**:

| Nível | Distância aproximada | Conteúdo |
|---|---|---|
| LOD0 | 0–25 m | Malha completa |
| LOD1 | 25–60 m | ~50% dos triângulos |
| LOD2 | 60–120 m | ~20–25% |
| LOD3 / HLOD | 120 m+ | Impostor/silhueta simplificada ou oculto (props pequenos somem) |

- [ ] **[P1]** `visibility_range_fade_mode` com histerese/suavização para evitar pop-in; transição sem "piscar" em movimento de Jetpack.
- [ ] **[P0]** **Teto de triângulos em tela: ≤ 150–250 mil** em mobile intermediário **[META]** (`Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME`).
- [ ] **[P1]** `OccluderInstance3D` apenas em volumes grandes (prédios, morros, rochas maciças), com geometria simples; habilitar `rendering/occlusion_culling/use_occlusion_culling` só após medir ganho × custo de CPU.
- [ ] **[P1]** **Sombras**: 1 luz direcional com sombra (estado atual); distância máxima de sombra reduzida em mobile (**≤ 60–80 m** **[META]**), atlas de sombra ≤ 2048; props pequenos e vegetação **sem** projetar sombra.
- [ ] **[P1]** **Luzes**: evitar `OmniLight3D`/`SpotLight3D` dinâmicas; em GL Compatibility o custo por objeto cresce com luzes adicionais. Preferir emissão em material.
- [ ] **[P2]** `glow_enabled = true` na arena: medir custo em mobile; desligar em qualidade baixa se necessário.
- [ ] **[P1]** **Stutter de compilação de shader** no GL Compatibility: durante o carregamento, exibir por 1 frame cada material/efeito atrás da tela de loading (recomendação oficial para Compatibility).

### 4.4 Atlas de textura e materiais

- [ ] **[P0]** Resolução máxima **[META]**: atlas de arquitetura/terreno **2048²**; props **1024²**; personagens principais **2048²**; props pequenos/vegetação **512²**; UI em atlas **2048²**. **Nenhuma textura 4K** em mobile.
- [ ] **[P0]** **Trim sheets / atlas** por grupo lógico: Estruturas/Arquitetura, Props de Cobertura, Terreno/Piso, Marcos/POIs ([PORTÃO]).
- [ ] **[P0]** Compressão **VRAM Compressed** na importação, com **mipmaps** ativados para texturas 3D. Android: **ETC2** (obrigatório em GLES 3.0) e **ASTC** quando disponível; iOS: ASTC.
- [ ] **[P1]** Texturas de UI/pixel art sem compressão com perdas se houver artefato visível; nunca usar compressão Lossless/VRAM sem necessidade para 3D.
- [ ] **[P0]** **Materiais únicos no mapa ≤ 30–40** **[META]**; por POI ≤ 10–15.
- [ ] **[P1]** Personagens: a Jade atual tem **20 superfícies/materiais** em 1 malha (~18,2 mil triângulos). Para vários jogadores em tela, consolidar em **1–2 materiais/atlas por personagem** **[META]**.
- [ ] **[P1]** Canais empacotados (ORM: oclusão/rugosidade/metálico em uma textura) para reduzir amostras e memória.
- [ ] **[P2]** Terreno com splat/vertex color em vez de muitas texturas únicas.

### 4.5 Metas de quadro

- [ ] **[P0]** **30 FPS estáveis** em aparelho intermediário; **60 FPS** em aparelho alto **[META]**. Tempo de quadro ≤ 33 ms (30 FPS) no pior POI.
- [ ] **[P1]** Física: tempo de física por tick dentro do orçamento; trimesh apenas onde necessário (seção 1.3).

---

## 5. Gate de Aprovação QA (Blockout Cinza → Arte Final)

Checklist resumido para o **Revisor Geral**. Complementa `design/portao_aprovacao_blockout.md` (não o substitui).

### 5.1 Bloqueadores P0 — precisam estar todos marcados

**Pipeline**
- [ ] Escala aplicada (1, 1, 1), sem escala negativa/não uniforme, +Y up / −Z forward conferidos.
- [ ] Sufixos de colisão corretos; sem colisão duplicada (visual + colisor dedicado).
- [ ] Normais recalculadas para fora; malhas de colisão sem buracos.
- [ ] Camadas/máscaras definidas e registradas (mundo, player, tiro, câmera, trigger, movement_only).

**Colisão do mapa**
- [ ] Rampas caminháveis ≤ 40°; escadas com colisor liso; transições piso-rampa sem ressalto.
- [ ] Portas ≥ 1,80 m × 2,60 m; janelas atravessáveis ≥ 1,20 m × 1,80 m; câmera não cola nem atravessa.
- [ ] Cavernas/túneis ≥ 2,5 m × 3,0 m; nenhum colisor de face única sem espessura; frestas seladas.
- [ ] Covers dentro das faixas (baixo 0,95–1,15 m; alto 1,80–2,20 m); sem snagging; silhueta × hitbox ≤ 0,05 m; sem head-glitch.
- [ ] Perímetro contínuo, anti-climb/teto acima do Jetpack, kill-plane/volume de segurança funcional.

**Spawn e Zona Segura**
- [ ] 100% dos spawns de jogador e loot aprovados no raycast de solo + teste de cápsula com folga; fallback determinístico existente.
- [ ] Zona Segura com fonte única de verdade e cálculo por timestamp (sem acúmulo de `delta`).
- [ ] Barreira visual e dano 2D usando o mesmo centro/raio; cilindro cobrindo todo o desnível + Jetpack.
- [ ] Âncoras de fechamento final validadas.

**Performance**
- [ ] Pico de memória ≤ 450–500 MB em aparelho intermediário.
- [ ] Draw calls ≤ 150 (área aberta) / ≤ 250 (combate).
- [ ] LODs/`visibility_range` configurados; triângulos em tela dentro do teto.
- [ ] Texturas dentro das resoluções máximas, VRAM compressed com mipmaps; materiais únicos dentro do limite.
- [ ] Modularidade, escala 1 u = 1 m e pivôs padronizados ([PORTÃO]).

### 5.2 Ressalvas P1 — exigem plano com responsável e prazo

- [ ] Ajustes de `floor_snap_length` / origem do raycast de tiro decididos e registrados.
- [ ] Occlusion culling medido (ganho × CPU) antes de habilitar.
- [ ] Testes de reconexão e latência da Zona Segura executados.
- [ ] Sombras, glow e luzes dinâmicas ajustados para mobile.
- [ ] Materiais da Jade consolidados para múltiplos jogadores.
- [ ] Arena de teste atual: perímetro/kill-plane pendentes registrados.

### 5.3 Registro do parecer

| Campo | Valor |
|---|---|
| Data | |
| Fase avaliada | Blockout cinza / Arte intermediária / Arte final |
| P0 reprovados | |
| P1 com plano | |
| Veredito | APROVADO / APROVADO COM RESSALVAS / REPROVADO |
| Revisor | Revisor Geral |

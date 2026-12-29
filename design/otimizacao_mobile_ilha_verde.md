# Otimização Mobile — Ilha Verde (1600×1600 m)

**Projeto:** Neo Royale (Godot 4, renderer `gl_compatibility`)  
**Frente:** Caçador de Bugs — performance mobile / prevenção de bugs  
**Escopo:** guia de importação de texturas (VRAM / ETC2 / ASTC) + integração do `DistanceOptimizer`.  
**Referência de orçamento:** `design/checklist_colisao_mobile.md`, seção 4 (teto de pico ≤ 450–500 MB, ≥ 100 MB de folga dentro de ~600 MB; ≤ 150 draw calls em área aberta, ≤ 250 em combate; 30 FPS estáveis em aparelho intermediário).

> Os números de resolução/VRAM abaixo são **[META]** até medição em aparelho Android real.

---

## 1. Estado atual detectado

| Item | Valor encontrado | Fonte |
|---|---|---|
| Versão do motor no ambiente | Godot `4.8.stable.official` | `godot --version` |
| `config/features` | `"4.4", "GL Compatibility"` | `project.godot` |
| Renderer (desktop e mobile) | `gl_compatibility` | `project.godot` `[rendering]` |
| `rendering/textures/vram_compression/import_etc2_astc` | **`false` (padrão, não declarado)** → **faltando para Android** | consulta headless ao `ProjectSettings` |
| `rendering/textures/vram_compression/import_s3tc_bptc` | `false` (padrão, não declarado) → desktop também sem S3TC/BPTC | idem |
| `rendering/textures/vram_compression/compress_with_gpu` | `true` (padrão) | idem |
| Filtro anisotrópico | `anisotropic_filtering_level = 2` (padrão) — adequado para mobile | idem |
| Occlusion culling | `use_occlusion_culling = false` (padrão) | idem |
| Preset de exportação Android | `export_presets.cfg` **não existe** ainda | listagem do projeto |
| Texturas de UI (`lobby_bg`, `minimap_ilha_verde`, sheets) | `compress/mode=0` (Lossless), `mipmaps/generate=false`, `vram_texture: false` — correto para UI 2D | `assets/ui/*.import` |
| `assets/maps/ilha_verde_1600m.glb` | 1 imagem embutida: `ilha_verde_terrain_2k` **2048×2048 RGB PNG (~1,6 MB)**; 174 materiais. (Às 15:33 o arquivo ainda embutia `ilha_verde_terrain_4k` 4096×4096; foi regerado por outra frente às 15:40 com a versão 2K) | leitura do GLB (somente leitura) |
| `assets/maps/ilha_verde_terrain_2k.png` | PNG 2048×2048 RGB, ainda sem `.import` (o antigo `ilha_verde_terrain_4k.png` não está mais na pasta) | listagem |
| `assets/textures/ilha_verde/*_painterly.png` | 5 texturas 512×512 RGB (grass, dirt_road, sand_beach, stone_moss, wood_planks), ainda sem `.import` | listagem |
| `assets/maps/ilha_verde_800m.glb` / `jade.glb` | sem imagens embutidas (materiais só com cor) | leitura do GLB |

**Conclusão:** hoje **nenhuma** flag de compressão VRAM está ativa. Mesmo marcando texturas como *VRAM Compressed*, sem `import_etc2_astc=true` o projeto não gera as variantes ETC2/ASTC para mobile. O terreno da Ilha Verde 1600 m agora usa textura **2048²**, dentro do teto do checklist de colisão/mobile (a versão anterior, 4K, estava acima). As texturas novas ainda não foram importadas, então o modo de compressão delas será definido na primeira importação.

---

## 2. Checklist de importação de texturas (Godot 4)

### 2.1 Ativar a compressão mobile no projeto

- [ ] **[P0]** Em *Project Settings → Rendering → Textures → VRAM Compression*, ativar **Import ETC2 ASTC** (`rendering/textures/vram_compression/import_etc2_astc=true`). É o que gera as versões ETC2/ASTC usadas no Android.
- [ ] **[P1]** Ativar também **Import S3TC BPTC** se o jogo for testado/rodado em desktop (senão o desktop usa outra variante e a medição não representa o mobile).
- [ ] **[P0]** Depois de mudar essas flags, **reimportar** as texturas (reabrir o projeto ou *Reimport*): a mudança não reescreve arquivos já importados.
- [ ] **[P1]** Criar o preset de exportação Android com renderer `gl_compatibility` (coerente com `rendering_method.mobile`).

> Estas alterações em `project.godot` **não foram aplicadas** por esta frente (fora do escopo dos dois entregáveis). Ficam como recomendação para o responsável pelo projeto.

### 2.2 Modo de compressão por textura (`.import`)

- [ ] **[P0]** Toda textura usada em material 3D: **Compress → Mode = `VRAM Compressed`** (`compress/mode=2`).
  - *Lossless* / *Lossy* comprimem só **em disco**: ao carregar, a textura é descomprimida para pixels crus (RGBA8 = 4 bytes/pixel) na RAM/VRAM.
  - *VRAM Compressed* permanece comprimida **na GPU**: ETC2 RGB8 = 4 bits/pixel (**8× menor** que RGBA8); ETC2 RGBA8 e ASTC 4×4 = 8 bits/pixel (**4× menor**). Também reduz banda de memória, crítica em GPU mobile.
- [ ] **[P1]** Não usar *VRAM Uncompressed* em mobile (só para casos de precisão extrema, ex.: lookup tables).

### 2.3 ETC2 × ASTC e o renderer atual (`gl_compatibility`)

| Formato | Quando é usado no Godot 4 | Observação |
|---|---|---|
| **ETC2** | `VRAM Compressed` com *High Quality* **desligado**; mobile/web | Obrigatório em OpenGL ES 3.0 → funciona em praticamente todo Android compatível com GL Compatibility |
| **ASTC** | `VRAM Compressed` com *High Quality* **ligado**; mobile | Melhor qualidade; suportado pela maioria (não todos) dos aparelhos |

- **Importante:** na documentação do Godot 4, *High Quality* é **sempre considerado desligado no renderer Compatibility**. Como o projeto usa `gl_compatibility` no desktop e no mobile, na prática as texturas mobile saem em **ETC2**, mesmo com *High Quality* marcado. ASTC só entra se o projeto migrar para o renderer **Mobile** (Vulkan).
- [ ] **[P0]** Padronizar ETC2 para a Ilha Verde enquanto o renderer for GL Compatibility; conferir artefatos de ETC2 em degradês (céu, água, terreno) e, se incomodar, aumentar um nível a resolução em vez de trocar de formato.
- [ ] **[P2]** Se no futuro houver build Vulkan/Mobile, reavaliar ASTC (qualidade superior) mantendo ETC2 como fallback.

### 2.4 Mipmaps, filtro e espaço de cor

- [ ] **[P0]** **Mipmaps ligados** (`mipmaps/generate=true`) em todas as texturas 3D (terreno, props, vegetação, personagens). Sem mipmaps, superfícies distantes cintilam e a GPU lê mais texels.
- [ ] **[P0]** **Mipmaps desligados** em UI 2D (HUD, minimapa, menus) — já é o estado atual das texturas de `assets/ui/`.
- [ ] **[P1]** Folhagem com recorte alpha: ativar `mipmaps/preserve_alpha_test_coverage=true` para as folhas não “sumirem” nos mipmaps distantes.
- [ ] **[P1]** Filtro anisotrópico moderado: manter `anisotropic_filtering_level = 2` (padrão atual) em mobile; 4 só em aparelhos altos.
- [ ] **[P0]** Espaço de cor: **Albedo/Base Color em sRGB**; **Normal, ORM (Occlusion/Roughness/Metallic), Roughness, Metallic e máscaras em Linear** (não marcar como sRGB).
- [ ] **[P1]** Normal map: `compress/normal_map=1` (Enable) quando a textura for normal map.

### 2.5 Resolução máxima recomendada — Ilha Verde 1600×1600 m

VRAM estimada **com mipmaps** (≈ +33%): RGBA8 = 4 B/px · ETC2 RGB8 = 0,5 B/px · ETC2 RGBA8 / ASTC 4×4 = 1 B/px.

| Categoria | Resolução máx. [META] | Sem compressão (RGBA8 + mips) | ETC2 RGB8 + mips | ETC2 RGBA8 / ASTC 4×4 + mips |
|---|---|---|---|---|
| Splatmap / terreno (hoje 2048²) | **2048²** (4096² só como fonte) | 21,3 MB (4K: 85,3 MB) | 2,7 MB (4K: 10,7 MB) | 5,3 MB (4K: 21,3 MB) |
| Trim sheets / atlas de POIs | **2048²** | 21,3 MB | 2,7 MB | 5,3 MB |
| Vegetação / folhagem (atlas com alpha) | **512²** (até 1024² se atlas único) | 1,3 MB | — (usa alpha) | 0,33 MB |
| Props pequenos (caixas, cercas, pedras) | **512²** | 1,3 MB | 0,17 MB | 0,33 MB |
| Personagens principais | **1024²** (2048² só se indispensável) | 5,3 MB | 0,67 MB | 1,33 MB |
| Armas | **512²–1024²** | 1,3–5,3 MB | 0,17–0,67 MB | 0,33–1,33 MB |
| Skybox / panorama | **1024×512** a **2048×1024** | — | ~0,35–1,3 MB | — |
| UI / HUD / minimapa | atlas **2048²**, Lossless (ou VRAM se não houver artefato) | 16 MB sem mips | — | 4 MB sem mips |

- [ ] **[P0]** Manter o terreno em **2048²** no mobile (hoje `ilha_verde_terrain_2k`); se uma fonte 4K voltar a ser usada, limitar com `process/size_limit=2048` na importação — **[META]**.
- [ ] **[P0]** Orçamento total de texturas/VRAM: **150–180 MB** (checklist seção 4.1).

### 2.6 Channel packing e atlas

- [ ] **[P1]** **ORM**: empacotar Occlusion (R), Roughness (G) e Metallic (B) em **uma** textura linear → 1 amostra e 1 textura em vez de 3.
- [ ] **[P1]** Reaproveitar **atlas / trim sheets** por família (madeira, pedra, metal, telhado) nos POIs; menos materiais únicos = menos trocas de estado e menos draw calls.
- [ ] **[P1]** Vegetação: um atlas único de folhas/grama com alpha, compartilhado por `tree_*` e `bush_*`.
- [ ] **[P2]** Terreno: splatmap + poucas texturas tileáveis em vez de uma textura gigante única.
- [ ] **[P1]** `meshes/generate_lods=true` mantido na importação dos GLBs (já é o padrão do projeto).

---

## 3. Integração do `DistanceOptimizer`

Arquivo: `res://scripts/arena/distance_optimizer.gd` (`class_name DistanceOptimizer`, `extends Node`).

### 3.1 Como adicionar na `ilha_verde.tscn` (quando o mapa estiver liberado para edição)

1. Adicionar um nó `Node` chamado `DistanceOptimizer` como **filho direto da raiz** da cena da Ilha Verde e atribuir o script.
2. Deixar `map_root_path` vazio (usa o pai) ou apontar para o nó do mapa importado.
3. Deixar `player_path` vazio: o nó procura o grupo `"player"` e, se não achar, usa a `Camera3D` ativa.

> A cena `ilha_verde.tscn` e `assets/maps/` **não foram alterados** nesta entrega.

### 3.2 Grupos recomendados

| Grupo | Onde aplicar | Efeito |
|---|---|---|
| `"landmark"` | Torres, pontes, moinho, farol, estruturas-símbolo | Nunca recebe culling por distância (inclui filhos) |
| `"poi"` | Nó raiz de cada POI (ou só as peças grandes) | Preserva tudo abaixo do nó |
| `"always_visible"` | Qualquer objeto que precise aparecer de longe | Preservado |
| `"terrain"` | Terreno, água, oceano | Preservado |
| `"player"` | Jogador local (Jade) | Preservado; usado como referência de distância |
| `"npc"`, `"bot"`, `"enemy"` | NPCs/bots | Sleep/wake por distância; malhas deles não recebem culling |
| `"ambient_animator"` | Pássaros, moinhos girando, bandeiras, partículas ambientais | Sleep/wake por distância |
| `"sleepable"` | Qualquer outra entidade que possa dormir | Sleep/wake por distância |

Alternativas sem grupo: metadata `keep_visible = true` no nó, ou palavras-chave no nome (`landmark_name_keywords`). Por tamanho, qualquer malha com diagonal ou maior eixo do AABB mundial acima de `landmark_min_size` (18 m) fica sempre visível. O nome da **raiz varrida** (ex.: `IlhaVerde`) não conta como palavra-chave.

Entidades instanciadas em tempo de execução: `register_sleepable(node)` / `unregister_sleepable(node)`; props novos: `rescan_scene()`.

### 3.3 Presets de distância para 1600×1600 m (padrão do script)

| Faixa (maior eixo do AABB mundial) | `visibility_range_end` | Exemplos na Ilha Verde |
|---|---|---|
| ≤ 1,2 m | 55–70 m | pedras pequenas (`rock_*`), folhagem rasteira, caixotes |
| ≤ 3,5 m | 110–130 m | arbustos (`bush_*`), rochas médias, cercas |
| ≤ 8,0 m | 210–240 m | árvores (`tree_*`), carros, contêineres |
| ≤ 18,0 m | 360–420 m | casas, galpões, ruínas médias |
| > 18,0 m ou landmark/POI/terreno | sem limite (0.0) | terreno, água, pontes, torres, POIs |

- Fade suave: `fade_margin = 8 m`, `visibility_range_fade_mode = SELF`.
- `foliage_distance_scale` (padrão 1.0) multiplica as faixas de folhagem/props ≤ 3,5 m.
- Sleep/wake: dorme acima de **180 m**, acorda abaixo de **165 m** (histerese de 15 m), avaliação a cada **0,25 s** com distância ao quadrado.
- Ao dormir: salva `is_processing`, `is_physics_processing`, processamento interno e `speed_scale`/`active` de `AnimationPlayer`, `GPUParticles3D` e `CPUParticles3D` filhos; ao acordar restaura exatamente o que foi salvo.

### 3.4 Modo FPS Estável no Android

- [ ] Ativar `stable_fps_enabled = true` em builds Android (ou via script quando `OS.has_feature("android")`).
- [ ] `target_fps = 30` para aparelhos intermediários; `max_fps_cap = 60` para aparelhos altos.
- [ ] Queda sustentada abaixo de `target_fps - 3` por ~3 s → reduz `current_distance_scale` em passos de 0,10 até `min_distance_scale = 0.55` e limita `Engine.max_fps` a 30.
- [ ] FPS confortável (> `target_fps + 8`) sustentado por ~8 s → recupera a escala em passos de 0,05 até 1.0 e restaura `Engine.max_fps` original.
- [ ] Cooldown de 4 s entre ajustes para evitar oscilação.
- Debug: `get_stats()` retorna props otimizados, preservados, entidades dormindo/acordadas, escala atual, FPS médio e `Engine.max_fps`.

---

## 4. Checklist rápido de validação pré-build Android

- [ ] `project.godot`: `import_etc2_astc=true` e texturas reimportadas depois da mudança.
- [ ] Em `.godot/imported/`, conferir os `.ctex` das texturas 3D: tamanho coerente com ETC2 (muito menor que a versão RGBA8) e presença de mipmaps. Comparar o tamanho do `.ctex` antes/depois da troca para *VRAM Compressed*.
- [ ] Nenhuma textura 3D acima de 2048² no pacote mobile (o terreno atual já está em 2048²).
- [ ] Texturas 3D com mipmaps; UI sem mipmaps.
- [ ] Albedo em sRGB; Normal/ORM em Linear.
- [ ] Rodar a Ilha Verde em aparelho intermediário com overlay de debug lendo:
  - `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)` → ≤ 150 (área aberta) / ≤ 250 (combate em POI);
  - `Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)` → texturas dentro de 150–180 MB;
  - `Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)` e `RENDER_TOTAL_PRIMITIVES_IN_FRAME` antes/depois do `DistanceOptimizer`.
- [ ] `DistanceOptimizer.get_stats()`: confirmar que POIs/landmarks estão em “preservados” e que bots distantes aparecem como “dormindo”.
- [ ] Verificar visualmente pop-in de folhagem em velocidade de Jetpack (ajustar `fade_margin` se necessário).
- [ ] Pico de memória do processo (`adb shell dumpsys meminfo`) ≤ 450–500 MB.

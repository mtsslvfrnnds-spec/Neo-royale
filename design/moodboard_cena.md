# Moodboard de Cena — Neo Royale (Ilha Verde)

**Responsável:** Design Gráfico  
**Coordenação:** Jarvis  
**Destinatários:** Modelagem 3D, Revisor Geral (portão de aprovação do blockout cinza)  
**Data:** 2026-12-28  
**Pipeline:** Blender 4.2 LTS → Godot 4 (`GL Compatibility`, Android APK)  
**Estilo alvo:** cartoon low-poly, leitura limpa  
**Público:** mobile, controle touch **sem giroscópio**

Este documento traduz referências reais de seis Battle Royales em regras mensuráveis para o blockout cinza. Ele se alinha a `design/portao_aprovacao_blockout.md` e usa as medidas do controlador real publicadas em `design/metricas_servidor_spawn_zona.md` (seção 1.4). Quando o portão e a medição divergem, vale a **medição**, e a divergência fica registrada na seção 6.

> Regra do portão: nenhuma pintura, textura ou shader final entra antes da aprovação do blockout cinza. As paletas HEX abaixo são **alvo de leitura para a fase de pintura**, não autorização para pintar agora. No blockout, a mesma separação precisa existir só por **valor (luminosidade)** e **silhueta**.

---

## 0. Base de escala do projeto

| Parâmetro | Valor | Fonte |
|---|---|---|
| Escala | 1 unidade = 1 m | Portão |
| Cápsula da Jade | raio 0,34 m (largura 0,68 m), altura **1,56 m** | `jade_player.tscn` |
| Câmera 3ª pessoa | pivô 1,38 m, `SpringArm3D` 4,2 m, FOV 68° | `jade_player.tscn` |
| Corrida | 7,2 m/s | `jade_controller.gd` |
| Pulo simples | ápice **1,27 m** | Medido |
| Jetpack | 2 cargas, recarga 3,0 s por carga | `jade_controller.gd` |
| Esquiva/rolar | ≈ 5,5 m durante o rolamento | Medido |
| Alcance de tiro | 120 m | Portão |
| Área do blockout | ≈ 150 × 150 m (x, y em [−75, 75]) | `build_blockout_ilha.py` |

**Atenção de escala:** os manequins `ScaleRef_Jade_1m8_*` do blockout têm **1,8 m**. A cápsula real tem **1,56 m**. Toda proporção de cobertura deve ser conferida contra **1,56 m**, ou o manequim deve ser reescalado. Um cover calibrado para 1,8 m fica alto demais para a Jade.

---

## 1. Composição de cena e POIs

### 1.1 O que as referências mostram
- **Fortnite (01, 02):** um marco alto com silhueta única (pagoda de telhados sobrepostos; torre de vigia de madeira com escada externa em zigue-zague). O marco se lê contra o céu e já indica a rota vertical (escada visível).
- **Apex (04, 05):** POI industrial dentro de cânion, com plataformas em vários níveis e módulos de cor distinta; formação de cristal gigante como marco de bioma.
- **Farlight 84 (13, 15):** foguete vertical isolado no horizonte do deserto; letreiro vertical de motel como marco secundário de rua.
- **Warzone Mobile (16, 18):** roda-gigante e caixa-d'água elevada como marcos de silhueta acima da linha dos telhados.
- **Blood Strike (10):** porto lido de cima, com guindastes altos marcando o POI e fileiras de contêineres organizando o chão.
- **PUBG Mobile (09):** vista aérea da ilha; POIs separados por campo aberto e relevo, com névoa de distância separando planos.

### 1.2 Hierarquia de marcos
| Nível | Função | Altura acima do piso local | Quantidade no blockout 150 m |
|---|---|---|---|
| **Marco primário** | Identifica a ilha inteira; visível de qualquer ponto jogável | **18–26 m** | 1 (Torre de Antena/Radar + cristal-farol no topo) |
| **Marco secundário** | Identifica um POI ou bioma | **10–16 m** | 2–3 (cumeeira do Galpão ~11 m; arco/cristais da caverna; pico da montanha) |
| **Marco terciário** | Orienta dentro do POI (rua, pátio) | **4–8 m** | letreiros, caixa-d'água, contêiner empilhado 5,2 m |

Regras:
1. Cada marco primário/secundário precisa de **silhueta assimétrica** (o prato de radar inclinado e deslocado da torre já cumpre isso). Dois marcos não podem ter o mesmo contorno.
2. O marco primário deve ocupar a faixa superior do quadro na câmera de jogo a partir de pelo menos 3 bordas do mapa.
3. Marco não pode ser só decorativo: deve ter rota de acesso legível (rampa, escada, passarela) visível de longe.

### 1.3 Leitura em 3 planos
- **Primeiro plano (0–15 m):** coberturas e props de combate. Silhuetas simples, sem detalhe fino.
- **Plano médio (15–60 m):** fachadas, telhados, rampas e passarelas do POI. É onde se decide rota.
- **Fundo (60–150 m+):** marcos e relevo. Separado por valor mais claro e menos saturado (perspectiva atmosférica leve).

### 1.4 Linhas de visão
- Nenhuma linha de visão livre acima de **120 m** (alcance de tiro).
- Em campo aberto, quebrar a visão a cada **25–40 m** com relevo, rocha ou cover alto, para não criar corredor de tiro longo.
- Spawn sem linha de visão livre para inimigo a menos de **80 m** (60 m no blockout de 150 m), conforme Servidor.
- Evitar bordas de cover com altura entre 1,45 m e 1,70 m: geram *head-glitch* (cabeça exposta sem corpo).

---

## 2. Cobertura e rotas de combate

### 2.1 O que as referências mostram
- **PUBG Mobile (07, 08):** composto de casas baixas com pedras e vegetação como cover intermediário; campo aberto com grama alta mas quase sem cover sólido — mostra o risco de área exposta.
- **Blood Strike (11, 12):** hangares e caixas no pátio; rua com escadaria larga ligando níveis, muretas e contêineres curtos.
- **Apex (04, 06):** módulos industriais e contêineres sob arco rochoso; rotas laterais pelas bordas do cânion.
- **Warzone Mobile (17):** fachada com grade regular de janelas e coberturas baixas no terraço em primeiro plano.

### 2.2 Proporções de cobertura (Jade = 1,56 m)
| Tipo | Altura | Largura mínima | Função | No blockout atual |
|---|---|---|---|---|
| Cover baixo | **0,95–1,15 m** | 1,5 m | Protege agachado/rolando; permite atirar em pé por cima | Muretas 1,1 m, barreiras 1,0 m, caixas 1,1 m — **ok** |
| Cover alto (corpo inteiro) | **1,80–2,20 m** | 1,5 m | Esconde em pé | Contêineres 2,6 m — **acima da faixa**; aceitável como cover alto, mas não deve ser a única altura |
| Paredão / bloqueio de visão | 2,8–3,4 m | — | Corta linha de visão e rota | Paredões 2,8–3,4 m — ok como bloqueio, não como cover de peek |
| Platibanda de telhado | **0,9–1,1 m** se for cover; ≤ 0,5 m só se for borda visual | — | Cover baixo no telhado | Platibanda **0,5 m** — **não protege** nem agachado com folga; revisar se o telhado deve ter cover |

Recomendação: incluir pelo menos um tipo de cover alto dentro de **1,80–2,20 m** (ex.: contêiner curto, gerador, muro de 2,0 m), para que o jogador tenha cover de corpo inteiro sem depender de um volume de 2,6 m que também bloqueia a câmera.

### 2.3 Proporção entre tipos
Por zona de combate (POI ou trecho de rotação):
- **Cover baixo:** 50–60% das peças.
- **Cover alto:** 25–35%.
- **Bloqueios de visão / paredes:** 10–15%.

Ritmo: alternar baixo → alto → baixo ao longo da rota principal, para o jogador avançar de peek em peek.

### 2.4 Espaçamento e rotas de flanco
- **Regra das múltiplas rotas:** todo POI tem no mínimo **3 entradas/saídas** distintas (frente, lateral, vertical por telhado/passarela).
- **Campo aberto:** distância máxima entre coberturas utilizáveis **≤ 12 m** (cerca de 2 rolamentos de ~5,5 m). Acima de **25 m** sem cover é "corredor da morte" e reprova.
- **Dentro de POI urbano:** cover a cada **5–8 m** na rota principal.
- **Flanco vertical:** pelo menos uma rota elevada (passarela/telhado) e uma rota baixa (corredor da caverna) por POI principal.
- **Rota de flanco** deve chegar ao objetivo sem cruzar a linha de visão da entrada principal por mais de 8 m.

---

## 3. Iluminação e contraste de silhueta

Sem giroscópio, o jogador mira com o polegar direito e move com o esquerdo. O inimigo precisa "saltar" do fundo sem depender de ajuste fino de câmera.

### 3.1 Separação por valor (luminosidade, 0–100)
| Camada | Valor alvo | Observação |
|---|---|---|
| Céu | 70–90 | Claro, pouco saturado perto do horizonte |
| Fundo / marcos distantes | 60–80 | Mais claro que o plano médio |
| Terreno | 40–65 | Médio; nunca igual ao personagem |
| Props e coberturas | 35–60 | Diferente do terreno em ≥ 10 pontos |
| **Personagem (inimigo)** | **15–35** ou contorno escuro | Diferença mínima de **25 pontos** contra o fundo imediato |
| Sombra projetada | 20–40 | Não pode ser preta a ponto de esconder inimigo dentro dela |

No blockout cinza, o teste equivalente é: renderizar com material neutro e verificar se rampas, coberturas e marcos se distinguem por sombra e contorno (critério P0 "leitura de profundidade em cinza puro").

### 3.2 Esquema de luz
- **Luz principal (DirectionalLight3D):** elevação **40–55°**, azimute diagonal (~35–50° em relação aos eixos do mapa), para gerar sombra lateral que desenha volume sem achatar fachadas. Energia ~1,2–1,4 (arena atual: 1,35).
- **Preenchimento (ambiente):** céu frio, energia 0,6–0,8 (arena atual: 0,75). Não subir acima de 0,9, senão a sombra some e o volume fica chapado.
- **Rim / contorno:** no GL Compatibility, rim light por shader é caro. Preferir **contorno por geometria invertida (outline)** ou borda escura no material do personagem, espessura equivalente a 1–2 px em 1080p. Contorno só no personagem e em loot importante, não no cenário inteiro.
- **Sombras:** uma cascata só, distância curta (~60–80 m), para custo mobile.

### 3.3 WorldEnvironment e névoa
- Fundo: céu procedural ou cor, horizonte claro. Arena atual: `background_color` azul claro (0,45, 0,72, 0,92).
- Névoa: começar **depois de 80–100 m** e saturar perto de 250–300 m (referência do cliente web: névoa 0x7BE0FF de 115 a 290 m). A névoa deve separar o fundo, **não** lavar inimigos dentro do alcance de combate (≤ 120 m): densidade baixa, e nunca névoa volumétrica no mobile.
- Sem bloom forte e sem SSAO pesado no GL Compatibility.
- Caverna de cristal: interior mais escuro (valor 25–40), com cristais emissivos ciano como guia de rota; a saída deve ser sempre mais clara que o interior, para orientar.

### 3.4 Cores de identidade (UI e acentos)
Da `neo_theme.gd`: ciano `#16D3C9`, ciano claro `#46F4EA`, rosa `#FF4A8C`, dourado `#F5C23B`, verde `#19B87A`, ardósia `#0F2433` / `#234357`.  
Uso no cenário: ciano reservado para **cristais, farol da torre e itens de escudo**; rosa e dourado para sinalização de loot/objetivo. Não usar essas cores saturadas em grandes superfícies de terreno, para não competir com o personagem.

---

## 4. Zonas, biomas e leitura de terreno

Biomas do blockout: **urbano**, **montanhas/neve**, **caverna de cristal**, **áreas abertas**.

### 4.1 Paletas por bioma (alvo para a fase de pintura)
| Bioma | Piso | Volumes / props | Acento | Valor dominante |
|---|---|---|---|---|
| Urbano | concreto `#B8BEC6`, asfalto `#6B7280`, calçada `#DBEAFE` | paredes claras `#F0F9FF` / `#FFF7ED`, telhados coloridos `#3B82F6`, `#F97316`, `#EAB308` | portas `#78350F`, vidro `#38BDF8` | médio-claro |
| Montanhas / neve | neve `#E8F1F8`, sombra da neve `#B9CCE0` | rocha `#94A3B8`, rocha escura `#64748B` | pinheiros `#2F6B4F` | claro |
| Caverna de cristal | rocha interna `#4B5563`, piso `#3F4654` | cristais `#22D3EE`, núcleo `#46F4EA` | emissão ciano `#06B6D4` | escuro |
| Áreas abertas | grama `#4ADE80` / `#22C55E`, terra `#C8A46A`, areia `#FDE68A` | arbustos `#15803D`, troncos `#92400E` | flores/props pontuais | médio |

As cores de concreto, areia, grama, rocha e cristal vêm do cliente web existente (`world3d.js`), para manter continuidade visual.

### 4.2 Transições limpas
- Transição entre biomas em faixa de **6–12 m**, com troca gradual de piso e 2–3 props de transição (rochas na borda da neve, cristais pequenos na boca da caverna, calçada quebrada na borda urbana).
- Borda de bioma deve coincidir com mudança de relevo quando possível (subida para a montanha, descida para a caverna), para ser lida também em cinza.
- Evitar mistura de três biomas no mesmo ponto de vista de combate.

### 4.3 Textura e sombreamento low-poly
- **Flat shading** nas massas de terreno e rocha; normais suaves só em superfícies orgânicas grandes se necessário.
- Uma cor base por face/material, variação por vértice (vertex color) em vez de textura detalhada.
- Sem ruído de alta frequência no piso: o chão precisa ser "quieto" para o personagem se destacar.
- Atlas por grupo lógico: `Atlas_Urban`, `Atlas_PropsCover`, terreno, POI (já previsto nas coleções do blockout).
- Desníveis de calçada/rua ≤ **0,12 m** (como no blockout), legíveis e sem travar corrida.

---

## 5. Escala de mapa e mobilidade com Jetpack

Jetpack Duplo EMS, estilo Farlight 84 clássico: **2 cargas, recarga de 3 s por carga**.

### 5.1 Alcance medido (controlador real)
| Manobra | Ápice dos pés | Distância horizontal até o pouso |
|---|---|---|
| Pulo simples | 1,27 m | 5,28 m |
| 1 Jetpack do chão | 2,30 m | 10,87 m |
| Pulo + 1 Jetpack | 3,57 m | 14,47 m |
| 2 Jetpacks | 4,31–4,60 m | 18,03–19,71 m |
| Pulo + 2 Jetpacks | **5,87 m** | 23,07 m |

### 5.2 Alturas de plataforma recomendadas
| Nível | Altura do piso de pouso | Como se alcança |
|---|---|---|
| Plataforma baixa | até **2,1 m** | 1 carga do chão |
| 1º nível | **2,5–3,3 m** | pulo + 1 carga, ou 2 cargas |
| 2º nível / telhado tático | **3,8–4,3 m** | 2 cargas |
| Máximo sem apoio | **4,4–5,6 m** | pulo + 2 cargas |
| Acima de **5,9 m** | — | só com apoio intermediário, rampa, escada ou passarela |

### 5.3 Prédios, aberturas e circulação
| Elemento | Medida | Observação |
|---|---|---|
| Pé-direito por andar | **3,8 m** | Blockout: 1 andar → telhado a 3,8 m; 2 andares → laje a 3,8 m e telhado a 7,6 m |
| Prédio de 1 andar | telhado a **3,8 m** | Alcançável com 2 cargas; idealmente também por rampa |
| Prédio de 2 andares | telhado a **7,6 m** | **Acima de 5,87 m**: exige rampa, escada, passarela ou apoio intermediário. Não pode depender só de Jetpack |
| Prédio de 3 andares | telhado a ~11,4 m | Só com rota construída; usar como marco, não como rota principal de Jetpack |
| Porta | largura **2,4 m**, altura **3,0 m** | Mínimo do portão: 1,8 m × 2,6 m; ideal 2,2–2,5 m de largura |
| Janela | **1,6 m** de largura × **1,8 m** de altura, peitoril **1,1 m** | Passável pela cápsula (0,68 m), mas abaixo do mínimo de porta (1,8 m). Se a janela for rota de entrada, alargar para **≥ 1,8 m** |
| Passagem para rolamento | ≥ **1,2 m** | Cápsula + folga |
| Teto interno / corredor | ≥ **2,6 m**, ideal ≥ 3,0 m | Evita câmera colada |
| Altura livre acima de plataforma de salto | ≥ 2,0 m acima do ápice previsto | Evita bater a cabeça no Jetpack |
| Rampa caminhável | inclinação **≤ 40°** (blockout usa 24°), largura **≥ 3,0 m** | `floor_max_angle` 45° |
| Escada | degrau ≤ **0,35 m**; largura ≥ 1,8 m | Sem travar corrida nem rolamento |
| Passarela | largura ≥ **2,5 m**, guarda-corpo 0,9 m com vãos de acesso | Blockout: passarelas a 3,8 m |
| Vão entre telhados | ≤ **8 m** para 1 carga; ≤ **15 m** para 2 cargas | Para pousar em cima, com folga |
| Espaço atrás de spawn (câmera) | ≥ 2,5 m | Servidor |

### 5.4 Leitura do blockout atual frente a estas medidas
- Prédios A e C (2 andares) têm telhado a 7,6 m: conferir se existe rampa/passarela até cada um.
- Plataformas da torre a 3,8 m e 7,6 m: a de 7,6 m precisa de rampa a partir de 3,8 m (prevista no script, lado leste da torre).
- Galpão: 30 × 18 m, pé-direito 9,5 m, cumeeira ~11 m, porta de carga 8 × 6,5 m — escala de marco secundário, ok.
- Boca da caverna: ~8 m de largura × ~5,6 m de altura — folga ampla para câmera e Jetpack.

---

## 6. Divergências a registrar para o Revisor Geral

| Tema | Portão de aprovação | Medição real | Recomendação deste moodboard |
|---|---|---|---|
| 1 carga de Jetpack | 2,5–3,2 m | 2,30 m do chão | Plataforma de 1 carga: até 2,1 m |
| 2 cargas | 5,0–6,2 m | 4,31–4,60 m sem pulo; 5,87 m com pulo + 2 cargas | Separar "2 cargas" de "pulo + 2 cargas" |
| Vão horizontal | 6–10 m (1 carga), 12–16 m (2 cargas) | pouso ≈ 10,9 m (1 carga), ≈ 18–19,7 m (2 cargas) | Vão útil para pousar em cima: ≤ 8 m / ≤ 15 m |
| Escala humana | Jade 1,56 m | manequins do blockout com 1,8 m | Conferir covers contra 1,56 m |
| Cover alto | 1,80–2,20 m | contêineres do blockout com 2,6 m | Adicionar cover alto dentro da faixa |

---

## 7. Índice de referências

Todas as imagens foram baixadas das galerias públicas do VGTimes (`files.vgtimes.com`) e convertidas de WEBP para JPG. São capturas de cena/gameplay, não logos.

| Arquivo | Jogo | Fonte | O que observar |
|---|---|---|---|
| [references/01_fortnite_poi_landmark_pagoda.jpg](references/01_fortnite_poi_landmark_pagoda.jpg) | Fortnite | [arquivo](https://files.vgtimes.com/gallery/main/964/1000195094_1678482984_2074.webp) · [galeria](https://vgtimes.com/games/fortnite/screenshots/) | Marco com silhueta única; escadaria larga como rota vertical legível; cerca baixa em primeiro plano (cover baixo) |
| [references/02_fortnite_torre_vigia_landmark.jpg](references/02_fortnite_torre_vigia_landmark.jpg) | Fortnite | [arquivo](https://files.vgtimes.com/gallery/main/964/1505232923_8513.webp) · [galeria](https://vgtimes.com/games/fortnite/screenshots/) | Torre alta acima da copa das árvores; escada em zigue-zague externa; névoa separando fundo |
| [references/03_fortnite_bioma_neve.jpg](references/03_fortnite_bioma_neve.jpg) | Fortnite | [arquivo](https://files.vgtimes.com/gallery/main/964/2629454698_1798435871_6404.webp) · [galeria](https://vgtimes.com/games/fortnite/screenshots/) | Bioma de neve cartoon; construções pequenas como marcos secundários; luzes quentes contrastando com neve fria |
| [references/04_apex_verticalidade_poi_industrial.jpg](references/04_apex_verticalidade_poi_industrial.jpg) | Apex Legends | [arquivo](https://files.vgtimes.com/gallery/main/169870/1250230025_1715282077_7301.webp) · [galeria](https://vgtimes.com/games/apex-legends/screenshots/) | POI industrial em cânion; plataformas em níveis; módulos coloridos distintos; rotas pelas bordas |
| [references/05_apex_bioma_neve_cristal.jpg](references/05_apex_bioma_neve_cristal.jpg) | Apex Legends | [arquivo](https://files.vgtimes.com/gallery/main/169870/1635311457_4122.webp) · [galeria](https://vgtimes.com/games/apex-legends/screenshots/) | Neve + formação de cristal gigante como marco de bioma; estradas guiando rotação |
| [references/06_apex_caverna_cover_rotas.jpg](references/06_apex_caverna_cover_rotas.jpg) | Apex Legends | [arquivo](https://files.vgtimes.com/gallery/main/169870/1659467664_52.webp) · [galeria](https://vgtimes.com/games/apex-legends/screenshots/) | Abrigo rochoso com aberturas; contêineres e cerca como cover; rota lateral sob a rocha |
| [references/07_pubg_mobile_composto_urbano.jpg](references/07_pubg_mobile_composto_urbano.jpg) | PUBG Mobile | [arquivo](https://files.vgtimes.com/gallery/main/166852/1581468194_5712.webp) · [galeria](https://vgtimes.com/games/pubg-mobile/screenshots/) | Composto de casas de 1–2 andares; pedra em primeiro plano como cover; leitura em tela mobile com HUD |
| [references/08_pubg_mobile_campo_aberto.jpg](references/08_pubg_mobile_campo_aberto.jpg) | PUBG Mobile | [arquivo](https://files.vgtimes.com/gallery/main/166852/629967095_screenshot_20180316-000530.webp) · [galeria](https://vgtimes.com/games/pubg-mobile/screenshots/) | Campo aberto quase sem cover sólido — exemplo do que evitar em travessias longas |
| [references/09_pubg_mobile_leitura_mapa_aerea.jpg](references/09_pubg_mobile_leitura_mapa_aerea.jpg) | PUBG Mobile | [arquivo](https://files.vgtimes.com/gallery/main/166852/487264991_screenshot_20180316-000141.webp) · [galeria](https://vgtimes.com/games/pubg-mobile/screenshots/) | Vista aérea: POIs separados por campo e relevo; névoa de distância |
| [references/10_blood_strike_poi_porto_aereo.jpg](references/10_blood_strike_poi_porto_aereo.jpg) | Blood Strike | [arquivo](https://files.vgtimes.com/gallery/main/200421/1212580099_1790722160_1822.webp) · [galeria](https://vgtimes.com/games/blood-strike/screenshots/) | Porto com guindastes como marco; fileiras de contêineres organizando cover; transição costa/POI |
| [references/11_blood_strike_hangares_gameplay.jpg](references/11_blood_strike_hangares_gameplay.jpg) | Blood Strike | [arquivo](https://files.vgtimes.com/gallery/main/200421/1449165871_906082d3361c405a406c7415683f9f7a.webp) · [galeria](https://vgtimes.com/games/blood-strike/screenshots/) | Hangares de silhueta simples; caixas no pátio; torre treliçada ao fundo; gameplay mobile em primeira pessoa a partir de altura |
| [references/12_blood_strike_rua_cover_escadas.jpg](references/12_blood_strike_rua_cover_escadas.jpg) | Blood Strike | [arquivo](https://files.vgtimes.com/gallery/main/200421/747485541_1790722152_445.webp) · [galeria](https://vgtimes.com/games/blood-strike/screenshots/) | Escadaria larga entre níveis; fachadas limpas; inimigo em silhueta contra parede clara |
| [references/13_farlight84_landmark_foguete_deserto.jpg](references/13_farlight84_landmark_foguete_deserto.jpg) | Farlight 84 | [arquivo](https://files.vgtimes.com/gallery/main/178294/126553807_709264766424475_56237839880880.webp) · [galeria](https://vgtimes.com/games/farlight-84/screenshots/) | Foguete vertical como marco distante; casas baixas; rochas como cover em área aberta |
| [references/14_farlight84_jetpack_combate_vertical.jpg](references/14_farlight84_jetpack_combate_vertical.jpg) | Farlight 84 | [arquivo](https://files.vgtimes.com/gallery/main/178294/192024376_1793820460_9036.webp) · [galeria](https://vgtimes.com/games/farlight-84/screenshots/) | Combate com personagens no ar usando propulsão; passarelas e escadas industriais; silos como marco |
| [references/15_farlight84_gameplay_motel_predios.jpg](references/15_farlight84_gameplay_motel_predios.jpg) | Farlight 84 | [arquivo](https://files.vgtimes.com/gallery/main/178294/918613603_ss_55c65d407c487cc94b64bf35939d18bd0d95f.webp) · [galeria](https://vgtimes.com/games/farlight-84/screenshots/) | Gameplay em 3ª pessoa: letreiro vertical e caixa-d'água como marcos; prédios de 1–2 andares; jetpack visível nas costas |
| [references/16_warzone_mobile_landmark_roda_gigante.jpg](references/16_warzone_mobile_landmark_roda_gigante.jpg) | Warzone Mobile | [arquivo](https://files.vgtimes.com/gallery/main/187754/1547882960_6-zcz7rhedfnw.webp) · [galeria](https://vgtimes.com/games/call-of-duty-warzone-mobile/screenshots/) | Roda-gigante como marco acima dos telhados; mureta curva em primeiro plano; montanhas ao fundo |
| [references/17_warzone_mobile_fachadas_janelas_predio.jpg](references/17_warzone_mobile_fachadas_janelas_predio.jpg) | Warzone Mobile | [arquivo](https://files.vgtimes.com/gallery/main/187754/3502681854_4-4nbses1qbru.webp) · [galeria](https://vgtimes.com/games/call-of-duty-warzone-mobile/screenshots/) | Fachada com grade de janelas jogáveis; jogadores descendo de paraquedas junto ao prédio; terraço com coberturas |
| [references/18_warzone_mobile_caixa_dagua_predios.jpg](references/18_warzone_mobile_caixa_dagua_predios.jpg) | Warzone Mobile | [arquivo](https://files.vgtimes.com/gallery/main/187754/9358690335_1709320248_8123.webp) · [galeria](https://vgtimes.com/games/call-of-duty-warzone-mobile/screenshots/) | Caixa-d'água elevada como marco secundário; conjunto de prédios de 3–4 andares; rampas externas |

Cobertura por jogo: Fortnite 3, Apex Legends 3, PUBG Mobile 3, Blood Strike 3, Farlight 84 3, Warzone Mobile 3. Total: **18**.

---

## 8. Checklist de auditoria do blockout cinza

Para o Revisor Geral usar junto com `portao_aprovacao_blockout.md`. P0 reprova; P1 exige plano de correção.

### Composição e POIs
- [ ] **P0** Marco primário (torre/antena) com silhueta assimétrica, visível das bordas do mapa na câmera de jogo.
- [ ] **P0** Volumes principais, rampas, passarelas e coberturas distinguíveis em cinza puro, sem cor.
- [ ] **P1** Hierarquia primário / secundário / terciário presente, sem dois marcos de mesmo contorno.
- [ ] **P1** Leitura em 3 planos nas capturas de nível do olho.

### Cobertura e rotas
- [ ] **P0** Cover baixo entre 0,95 e 1,15 m, medido contra a Jade de **1,56 m** (não contra o manequim de 1,8 m).
- [ ] **P0** Existe cover de corpo inteiro entre 1,80 e 2,20 m, largura ≥ 1,5 m.
- [ ] **P0** Campo aberto sem trecho > 25 m sem cover; meta ≤ 12 m entre covers.
- [ ] **P0** Cada POI com ≥ 3 rotas de entrada/saída, incluindo uma vertical e uma de flanco.
- [ ] **P1** Proporção aproximada 50–60% baixo / 25–35% alto / 10–15% bloqueio.
- [ ] **P1** Platibandas de telhado revistas se a intenção for servir de cover (hoje 0,5 m).

### Iluminação e silhueta
- [ ] **P0** Capturas em cinza mostram sombra lateral que separa volumes (luz principal a 40–55°).
- [ ] **P1** Plano de contraste: personagem com diferença ≥ 25 pontos de valor contra o fundo imediato.
- [ ] **P1** Névoa só a partir de ~80–100 m, sem lavar o alcance de combate.

### Biomas
- [ ] **P0** Urbano, montanha/neve, caverna de cristal e área aberta reconhecíveis pela forma e relevo, mesmo em cinza.
- [ ] **P1** Transições em faixa de 6–12 m com props de transição.
- [ ] **P1** Saídas da caverna mais claras que o interior.

### Escala e Jetpack
- [ ] **P0** 1º nível entre 2,5 e 3,3 m; 2º nível entre 3,8 e 5,6 m conforme a manobra exigida.
- [ ] **P0** Todo piso jogável acima de 5,9 m (telhados de 2 andares a 7,6 m, plataforma da torre a 7,6 m) tem rampa, escada, passarela ou apoio intermediário, e saída sem softlock.
- [ ] **P0** Portas ≥ 1,8 m de largura e ≥ 2,6 m de altura (blockout: 2,4 × 3,0 m).
- [ ] **P0** Rampas ≤ 40°, degraus ≤ 0,35 m.
- [ ] **P0** Vãos entre telhados ≤ 8 m (1 carga) ou ≤ 15 m (2 cargas).
- [ ] **P1** Janelas usadas como rota de entrada com largura ≥ 1,8 m (hoje 1,6 m).
- [ ] **P1** Manequins de escala ajustados para 1,56 m ou anotados como 1,8 m.

### Técnico (do portão)
- [ ] **P0** Colisão em primitivas ou malha simplificada; sem gaps de under-map.
- [ ] **P0** Escala 1 unidade = 1 m, pivôs modulares, `Scale = 1,1,1`.
- [ ] **P0** Coleções organizadas para LOD e atlas por grupo lógico.

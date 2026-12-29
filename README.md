# Neo Royale — Projeto Nativo Godot 4 + Blender

Base oficial do **Neo Royale** construída em **Godot 4** (renderizador `GL Compatibility` para alta performance em Android APK) com modelagem, rig e animações 3D reais feitas no **Blender 4.2 LTS**.

## Estrutura do Projeto

- `project.godot` — Configuração principal do Godot 4, mapa de controles e autoloads (`RankSystem`, `GameState`).
- `assets/characters/jade.glb` — Modelo 3D rigado e animado da **Jade (Paramédica Aventureira)** com Jetpack Duplo EMS e 6 animações (`Idle`, `Run`, `Jump`, `JetpackDash`, `Roll`, `Heal`).
- `tools/build_jade_blender.py` — Script reproduzível do Blender que modela, riga, anima, exporta `jade.glb` e gera os renders de estúdio.
- `previews/` — Renders 3D de verificação (`jade_3d_front.png` e `jade_3d_back.png`).
- `references/` — As 5 imagens de referência originais do projeto (Jade, Sistema de Patentes, Lobby Pedestais/Hangar e Tela de Vitória/MVP).
- `scripts/autoload/rank_system.gd` — Sistema de 7 patentes: **Bronze** (0-100), **Prata** (100-200), **Ouro** (200-400), **Diamante** (400-700), **Mítico** (700-1100), **Radiante** (1100-1800) e **Apex** (1800+ PTS).
- `scripts/autoload/game_state.gd` — Perfil do jogador, slots de esquadrão, estatísticas da partida e configuração de servidor/manutenção.
- `scenes/player/jade_player.tscn` + `scripts/player/jade_controller.gd` — Controlador 3D em 3ª pessoa com movimentação estilo **Farlight 84 clássico** (**Jetpack x2 / 3s**, **Cura +20 HP / 25s** e **Esquiva / Rolar**).
- `scenes/lobby/lobby.tscn` — Lobby 3D Sci-Fi Hangar com pedestais luminosos, Jade 3D ao vivo e abas (`LOBBY`, `RANQUEADA`, `SALAS`, `TORNEIOS`, `HERÓIS`, `CONFIG`).
- `scenes/arena/arena.tscn` — Arena 3D jogável com plataformas para testar o Jetpack, Zona Segura encolhendo, bots-alvo e HUD da Jade.
- `scenes/ui/victory_screen.tscn` — Tela de **VITÓRIA / MVP** com pontuação de combate, KDA e ganho de RP.

## Como Abrir no Godot 4

1. Abra o **Godot 4** (4.4+ ou 4.8-stable) e clique em **Importar** apontando para `project.godot`.
2. Pressione **F5** para iniciar no Lobby 3D e clique em **JOGAR** para testar a Jade na Arena 3D.

## Como Regerar a Jade no Blender

```bash
blender --background --python tools/build_jade_blender.py
```

## Exportação para Android APK

1. No Godot 4, instale os **Export Templates** oficiais e configure o Android SDK/JDK em *Editor -> Editor Settings -> Export -> Android*.
2. Adicione um preset **Android** em *Project -> Export* (com renderizador `GL Compatibility` já ativado) e exporte o `.apk` (ou configure build automatizado via GitHub Actions).

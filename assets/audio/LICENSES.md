# Licenças de Áudio — Efeitos reais de estúdio (Neo Royale)

Este documento cobre os **19 arquivos** de `assets/audio/sfx/`, que substituíram os áudios sintetizados por Python. Todos agora vêm de **gravações e produções reais** baixadas de bibliotecas CC0 (OpenGameArt e o espelho CC0 da Free Firearm Sound Library no GitHub). Nenhum foi sintetizado e nenhum é chiptune/8-bit.

Todos são **CC0 1.0 Universal (domínio público)**: uso pessoal, educacional e comercial liberado, sem atribuição obrigatória. Os créditos ficam registrados por transparência.

## Formato

- Os 18 `.wav`: **PCM 16-bit (`pcm_s16le`), 44,1 kHz**. Silêncios das pontas removidos, micro fade-in (1–15 ms) e fade-out curto no fim para não estalar, pico normalizado em **−1,5 dBFS** (sem clipping).
- `lobby_ambient.ogg`: **Ogg Vorbis, 44,1 kHz, estéreo**, qualidade `-q:a 6`, com loop preparado por crossfade de potência constante.

## Tabela

| Arquivo | Uso no jogo | Arquivo / pack original | Autor / fonte (URL exata) | Licença |
|---|---|---|---|---|
| `sfx/gun_ar.wav` | Disparo de rifle de assalto (0,28 s) | *The Free Firearm Sound Library* — `Prepared SFX/AR-15/D_32P.wav` (AR-15/M4, .223/5.56, disparo único, perto do atirador) | Ben Jaszczak et al. — https://opengameart.org/content/the-free-firearm-sound-library · arquivo: https://github.com/buddingmonkey/FreeFirearmsSFXLibrary/blob/main/Prepared%20SFX/AR-15/D_32P.wav | CC0 1.0 Universal |
| `sfx/gun_smg.wav` | Disparo curto de submetralhadora (0,19 s) | *The Free Firearm Sound Library* — `Prepared SFX/Carl Gustav M45/G_31P.wav` (Carl Gustav M45 / Swedish K, submetralhadora 9 mm, disparo único, perto) | Ben Jaszczak et al. — https://opengameart.org/content/the-free-firearm-sound-library · arquivo: https://github.com/buddingmonkey/FreeFirearmsSFXLibrary/blob/main/Prepared%20SFX/Carl%20Gustav%20M45/G_31P.wav | CC0 1.0 Universal |
| `sfx/gun_shotgun.wav` | Disparo pesado de escopeta (0,52 s) | *The Free Firearm Sound Library* — `Prepared SFX/Nova/O_21P.wav` (Benelli Nova, escopeta pump 12, perto) | Ben Jaszczak et al. — https://opengameart.org/content/the-free-firearm-sound-library · arquivo: https://github.com/buddingmonkey/FreeFirearmsSFXLibrary/blob/main/Prepared%20SFX/Nova/O_21P.wav | CC0 1.0 Universal |
| `sfx/gun_sniper.wav` | Tiro de precisão de alto calibre com cauda (0,70 s) | *The Free Firearm Sound Library* — `Prepared SFX/Tikka/W_29P.wav` (Tikka T3, rifle de ferrolho .30-06, perto) | Ben Jaszczak et al. — https://opengameart.org/content/the-free-firearm-sound-library · arquivo: https://github.com/buddingmonkey/FreeFirearmsSFXLibrary/blob/main/Prepared%20SFX/Tikka/W_29P.wav | CC0 1.0 Universal |
| `sfx/gun_pistol.wav` | Disparo seco de pistola (0,24 s) | *The Free Firearm Sound Library* — `Prepared SFX/Walther PPQ/X_39P.wav` (Walther PPQ, pistola 9 mm, perto) | Ben Jaszczak et al. — https://opengameart.org/content/the-free-firearm-sound-library · arquivo: https://github.com/buddingmonkey/FreeFirearmsSFXLibrary/blob/main/Prepared%20SFX/Walther%20PPQ/X_39P.wav | CC0 1.0 Universal |
| `sfx/reload.wav` | Recarga: inserção e travamento do carregador (0,52 s) | *Gun reload sounds* — `assaultriflereload1.wav`, trecho de 1,035 s a 1,555 s (download: https://opengameart.org/sites/default/files/assaultriflereload1_0.wav) | SpringySpringo — https://opengameart.org/content/gun-reload-sounds | CC0 1.0 Universal |
| `sfx/hitmarker.wav` | Tick de acerto no inimigo (0,09 s) | Kenney *Interface Sounds* — `Audio/pluck_001.ogg` (espelho: https://opengameart.org/sites/default/files/kenney_interfaceSounds.zip) | Kenney (Kenney Vleugels) — https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |
| `sfx/headshot.wav` | Confirmação de headshot, toque metálico/vítreo (0,24 s) | Kenney *Interface Sounds* — `Audio/glass_001.ogg` (mesmo pack acima) | Kenney (Kenney Vleugels) — https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |
| `sfx/shield_break.wav` | Quebra de escudo: vidro estilhaçando (0,85 s) | *Glass Break* — `glass_breaking.wav` (download: https://opengameart.org/sites/default/files/glass_breaking.wav) | Till Behrend (enviado por TinyWorlds) — https://opengameart.org/content/glass-break | CC0 1.0 Universal |
| `sfx/footstep_grass.wav` | Passo na grama (0,28 s) | *Fantozzi's Footsteps (Grass/Sand & Stone)* — `flac/Fantozzi-SandL2.flac` (a página diz que os passos "Sand" também soam como grama; pack: https://opengameart.org/sites/default/files/Fantozzi-footsteps.7z) | Fantozzi (enviado por qubodup; origem Freesound CC0) — https://opengameart.org/content/fantozzis-footsteps-grasssand-stone | CC0 1.0 Universal |
| `sfx/slide_swoosh.wav` | Deslize tático: swoosh de tecido (0,56 s) | Kenney *RPG Audio* — `OGG/cloth1.ogg` (pack: https://opengameart.org/sites/default/files/RPGsounds_Kenney.zip) | Kenney — https://kenney.nl/assets/rpg-audio | CC0 1.0 Universal |
| `sfx/jetpack_ignite.wav` | Ignição do jetpack: propulsor subindo (0,65 s) | *Thruster* — `space_ship_0.ogg`, primeiros 0,65 s (download: https://opengameart.org/sites/default/files/space_ship_0.ogg) | EZduzziteh — https://opengameart.org/content/thruster | CC0 1.0 Universal |
| `sfx/jetpack_dash.wav` | Dash do jetpack: rajada de propulsor (0,70 s) | Kenney *Sci-Fi Sounds* — `Audio/thrusterFire_001.ogg` (pack: https://opengameart.org/sites/default/files/sci-fi_sounds.zip) | Kenney — https://kenney.nl/assets/sci-fi-sounds | CC0 1.0 Universal |
| `sfx/heal.wav` | Cura: harpa/brilho ascendente (1,15 s) | *Magic Words + Healing Sound Effect* — `health_restore.wav` (download: https://opengameart.org/sites/default/files/health_restore.wav) | Julie Damsgaard / Spring Enterprises, enviado por PFNienow — https://opengameart.org/content/magic-words-healing-sound-effect | CC0 1.0 Universal |
| `sfx/loot_pickup.wav` | Coleta de item/arma (0,33 s) | *Item Pickup / Key* — `key-176034.mp3` (download: https://opengameart.org/sites/default/files/key-176034.mp3) | musheran — https://opengameart.org/content/item-pickup-key | CC0 1.0 Universal |
| `sfx/crate_open.wav` | Abertura de caixa de suprimentos: trinco metálico + tampa abrindo (0,88 s) | Mixagem de dois sons CC0: Kenney *RPG Audio* — `OGG/metalLatch.ogg` (trinco) + `OGG/doorOpen_1.ogg` (tampa/porta abrindo, a partir de 0,11 s) | Kenney — https://kenney.nl/assets/rpg-audio | CC0 1.0 Universal |
| `sfx/ui_click.wav` | Clique de botão sci-fi (0,13 s) | *UI Click Sounds (Sci Fi)* — `sfx_ui_click_7.mp3` (download: https://opengameart.org/sites/default/files/sfx_ui_click_7.mp3) | EZduzziteh — https://opengameart.org/content/ui-click-sounds-sci-fi | CC0 1.0 Universal |
| `sfx/nova_studio_intro.wav` | Vinheta da Nova Studio: tema cinematográfico com impacto orquestral e cauda (3,40 s) | *Adventure Intro Title [Cinematic, Epic]* — `Adventure Theme Intro.wav`, trecho de 23,05 s a 26,45 s (o impacto principal e sua cauda) (download: https://opengameart.org/sites/default/files/Adventure%20Theme%20Intro.wav) | nene — https://opengameart.org/content/adventure-intro-title-cinematic-epic | CC0 1.0 Universal |
| `sfx/lobby_ambient.ogg` | Trilha eletrônica do Lobby em loop (16,52 s, 377 KB) | *Dance Music Pack* — `the_celebrity_v2.wav` ("Celebrity V2", loop eletrônico curto; download: https://opengameart.org/sites/default/files/the_celebrity_v2.wav) | umplix — https://opengameart.org/content/dance-music-pack | CC0 1.0 Universal |

## Ajustes feitos

- **Armas**: de cada gravação (96 kHz / 24-bit estéreo) foi usado só o primeiro disparo, começando ~5 ms antes do transiente. Os cortes mantêm o estalo, o corpo grave e parte da ação mecânica/eco, e terminam com fade-out (35–120 ms). Reamostradas para 44,1 kHz / 16-bit.
- **`crate_open.wav`**: o trinco metálico toca no início e a abertura da tampa entra 0,11 s depois; fade-out nos últimos 0,12 s.
- **`nova_studio_intro.wav`**: fade-in de 60 ms antes do impacto e fade-out de 700 ms na cauda.
- **`lobby_ambient.ogg`**: silêncio inicial (~20 ms) e final removidos; o trecho vai até 16,79 s, ponto em que o padrão rítmico volta a coincidir com o começo. Crossfade de potência constante de 250 ms do final sobre o início, para o loop repetir sem estalo nem queda de volume. O `SoundManager.play_bgm()` já define `loop = true` nos streams Ogg em tempo de execução.
- **Observação**: o `SoundManager` procura primeiro em `assets/audio/sfx/`, então estes arquivos têm prioridade sobre os homônimos em `combat/`, `ambient/` e na raiz de `assets/audio/`.

## Licença

- CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/
- LICENSE do espelho da Free Firearm Sound Library: https://github.com/buddingmonkey/FreeFirearmsSFXLibrary/blob/main/LICENSE (CC0 1.0)

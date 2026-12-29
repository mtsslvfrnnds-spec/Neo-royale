# Créditos de Áudio — Combate e Loot (Neo Royale)

Todos os arquivos desta pasta são **CC0 1.0 Universal (domínio público)**: livres para uso pessoal, educacional e comercial, sem necessidade de atribuição. Os créditos abaixo ficam registrados por transparência e organização.

Nenhum som foi sintetizado: todos foram baixados de bibliotecas públicas reais (OpenGameArt e Kenney) e convertidos para **Ogg Vorbis, 44,1 kHz, qualidade `-q:a 5`**, com silêncios iniciais removidos quando havia, fades curtos nas pontas e pico normalizado em torno de −1,5 dBFS. Os sons foram escolhidos para serem diferentes dos já usados em `assets/audio/`, `assets/audio/ambient/` e `assets/audio/ranked/`.

| Arquivo | Uso no jogo | Arquivo / pack original | Autor | Fonte (URL exata) | Licença |
|---|---|---|---|---|---|
| `gun_ar.ogg` | Disparo seco e moderno de rifle de assalto estilizado (0,18 s) | *150 Combat Sound Effects* (untamedpixels) — `02_combat_ranged/ShootShort_s01.wav`, origem [s01] CoMiGo's Bleeps and Bloops (pack: https://opengameart.org/sites/default/files/150gameeffectsounds.zip) | Cosmo Myzrail Gorynych (CoMiGo), compilado por untamedpixels | https://opengameart.org/content/100-combat-sound-effects | CC0 1.0 Universal |
| `gun_shotgun.ogg` | Disparo pesado de escopeta com punch (0,32 s) | *150 Combat Sound Effects* — `02_combat_ranged/HeavyShot_02_s01.wav`, origem [s01] CoMiGo's Bleeps and Bloops (mesmo pack acima) | Cosmo Myzrail Gorynych (CoMiGo), compilado por untamedpixels | https://opengameart.org/content/100-combat-sound-effects | CC0 1.0 Universal |
| `gun_sniper.ogg` | Tiro de precisão agudo e potente com cauda curta (0,40 s) | *150 Combat Sound Effects* — `02_combat_ranged/Shoot_03_s01.wav`, origem [s01] CoMiGo's Bleeps and Bloops (mesmo pack acima) | Cosmo Myzrail Gorynych (CoMiGo), compilado por untamedpixels | https://opengameart.org/content/100-combat-sound-effects | CC0 1.0 Universal |
| `gun_reload.ogg` | Clique mecânico de recarga de carregador — trecho da inserção e do travamento do carregador (0,55 s) | *Gun reload sounds* — `assaultriflereload1.wav` (download direto: https://opengameart.org/sites/default/files/assaultriflereload1_0.wav) | SpringySpringo | https://opengameart.org/content/gun-reload-sounds | CC0 1.0 Universal |
| `hitmarker.ogg` | Tick nítido e satisfatório de acerto no inimigo (0,08 s) | Kenney *Interface Sounds* — `Audio/pluck_001.ogg` (espelho CC0: https://opengameart.org/sites/default/files/kenney_interfaceSounds.zip) | Kenney (Kenney Vleugels) | https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |
| `loot_pickup.ogg` | Som rápido e agradável de coletar arma/item do chão — tilintar curto de coleta (0,25 s) | *RPG Sound Pack* — `RPG Sound Pack/inventory/coin3.wav` (pack: https://opengameart.org/sites/default/files/rpg_sound_pack.zip) | artisticdude | https://opengameart.org/content/rpg-sound-pack | CC0 1.0 Universal |

## Ajustes feitos na conversão

- **`gun_ar.ogg`**: silêncio inicial mínimo removido; recorte nos primeiros 0,18 s do disparo curto, com fade-in de 2 ms e fade-out de 12 ms; pico em −1,5 dBFS.
- **`gun_shotgun.ogg`**: recorte nos primeiros 0,32 s do disparo pesado (o original tinha ~0,56 s com cauda), fade-in de 2 ms e fade-out de 15 ms; pico em −1,5 dBFS.
- **`gun_sniper.ogg`**: recorte nos primeiros 0,40 s do disparo mais agudo da série `Shoot_`, fade-in de 2 ms e fade-out de 15 ms para uma cauda curta sem estalo; pico em −1,5 dBFS.
- **`gun_reload.ogg`**: o arquivo original tem ~1,56 s (retirada do carregador, pausa e inserção). Foi usado o trecho de 1,00 s a 1,55 s, que contém a inserção e o travamento mecânico do carregador (0,55 s). Fade-in de 4 ms e fade-out de 14 ms. O pico foi deixado em −1,4 dBFS depois da codificação Vorbis, para não haver clipping.
- **`hitmarker.ogg`**: `pluck_001.ogg` tem 0,10 s; foi mantido o ataque e cortado em 0,085 s, com fade-in de 1 ms e fade-out de 10 ms. É diferente de `tick_004.ogg` (barra de pontos) e de `glass_001.ogg` (confirmação de abate).
- **`loot_pickup.ogg`**: silêncio inicial removido; o tilintar foi cortado em 0,25 s, depois dos quiques principais, com fade-in de 2 ms e fade-out de 18 ms; pico em −1,5 dBFS.

## Licença

- CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/
- Origem [s01] citada no `LICENSES.txt` do pack de 150 efeitos: https://comigo.itch.io/bleeps-n-bloops (CC0 1.0 Universal).

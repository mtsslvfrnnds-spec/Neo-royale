# Créditos de Áudio — Sistema Completo da Ranqueada (Neo Royale)

Todos os arquivos desta pasta são **CC0 1.0 Universal (domínio público)**: livres para uso pessoal, educacional e comercial, sem necessidade de atribuição. Os créditos abaixo ficam registrados por transparência e organização.

Nenhum som foi sintetizado: todos foram baixados de bibliotecas públicas reais (OpenGameArt e Kenney) e convertidos para **Ogg Vorbis, 44,1 kHz, qualidade `-q:a 5`**, com silêncios das pontas removidos e pico normalizado em torno de −1,5 dBFS. Os sons foram escolhidos para serem diferentes dos já usados em `assets/audio/` (`ui_click`, `ui_tab`, `ui_play`, `victory_fanfare` etc.).

| Arquivo | Uso no jogo | Arquivo / pack original | Autor | Fonte (URL exata) | Licença |
|---|---|---|---|---|---|
| `rank_up.ogg` | Fanfarra curta e épica de promoção de patente (2,42 s) | *Classic fanfare lick* — `fanfare_3.ogg` (download direto: https://opengameart.org/sites/default/files/fanfare_3.ogg) | fvcalderan | https://opengameart.org/content/classic-fanfare-lick | CC0 1.0 Universal |
| `rank_points_tick.ogg` | Clique/bipe curto e satisfatório para a animação da barra de pontos (0,06 s; funciona bem repetido rapidamente) | Kenney *Interface Sounds* — `Audio/tick_004.ogg` | Kenney (Kenney Vleugels) | https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |
| `safezone_alert.ogg` | Aviso tático limpo quando uma nova área segura é definida — ping de sonar (1,75 s) | *Sonar Ping* — `sonar_ping_0.mp3` (download direto: https://opengameart.org/sites/default/files/sonar_ping_0.mp3) | spiceman | https://opengameart.org/content/sonar-ping | CC0 1.0 Universal |
| `storm_warning.ogg` | Alerta tenso curto quando a tempestade começa a fechar — alarme de dois pulsos (1,43 s) | *Short alarm* — `alarm_0.ogg` (download direto: https://opengameart.org/sites/default/files/alarm_0.ogg) | yd | https://opengameart.org/content/short-alarm | CC0 1.0 Universal |
| `kill_confirm.ogg` | Som seco e satisfatório de confirmação de abate — impacto curto seguido de toque agudo e limpo (0,28 s) | Kenney *Interface Sounds* — `Audio/glass_001.ogg` | Kenney (Kenney Vleugels) | https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |

## Ajustes feitos na conversão

- **`rank_up.ogg`**: removidos ~0,16 s de entrada quase muda antes do ataque da fanfarra e o final do decaimento abaixo de −46 dB; fade-in de 4 ms e fade-out de 80 ms; pico em −1,5 dBFS. É uma fanfarra de metais diferente da `victory_fanfare.ogg` (jingle sci-fi de MintoDog).
- **`rank_points_tick.ogg`**: fade-in de 1 ms e fade-out de 8 ms; pico em −1,5 dBFS. Curtíssimo (55 ms), sem cauda, para poder repetir várias vezes por segundo na barra de pontos.
- **`safezone_alert.ogg`**: o ping original tinha ~2,7 s com decaimento longo; foi cortado em 1,75 s com fade-out de 400 ms para caber como aviso curto. Reamostragem não foi necessária (origem já em 44,1 kHz, decodificada do MP3).
- **`storm_warning.ogg`**: removidos ~0,19 s de silêncio inicial e ~0,08 s de silêncio final; fade-in de 4 ms e fade-out de 100 ms.
- **`kill_confirm.ogg`**: fade-in de 1 ms e fade-out de 30 ms; pico em −1,5 dBFS.

## Licença

- CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/

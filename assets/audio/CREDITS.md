# Créditos de Áudio — Neo Royale

Todos os arquivos desta pasta são **CC0 1.0 Universal (domínio público)**: livres para uso pessoal, educacional e comercial, sem necessidade de atribuição. Os créditos abaixo ficam registrados por transparência e organização.

Os arquivos foram convertidos para **Ogg Vorbis, 44,1 kHz, qualidade `-q:a 5`**, com os silêncios das pontas removidos e os picos normalizados (efeitos em torno de −1,5 dBFS; trilha em torno de −16 LUFS). Nenhum som foi sintetizado: todos vêm de bibliotecas públicas reais.

| Arquivo | Descrição / uso no jogo | Arquivo / pack original | Autor / Fonte | Licença |
|---|---|---|---|---|
| `ui_click.ogg` | Clique futurista leve de botão | Kenney *Interface Sounds* — `Audio/click_001.ogg` | Kenney — https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |
| `ui_tab.ogg` | Troca de aba (Loja, Missões, Inventário, Personagens, Passe) | Kenney *Interface Sounds* — `Audio/toggle_001.ogg` | Kenney — https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |
| `ui_play.ogg` | Som marcante ao apertar JOGAR (confirmação) | Kenney *Interface Sounds* — `Audio/confirmation_002.ogg` | Kenney — https://kenney.nl/assets/interface-sounds | CC0 1.0 Universal |
| `lobby_bgm.ogg` | Trilha leve/futurista de lobby (loop) | *Loading screen loop* — `TremLoadingloopl.wav` (versão remasterizada; download direto: https://opengameart.org/sites/default/files/TremLoadingloopl.wav) | Brandon Morris (enviado por HaelDB) — https://opengameart.org/content/loading-screen-loop | CC0 1.0 Universal |
| `jetpack_boost.ogg` | Impulso de jetpack (propulsor sci-fi) | *Thruster* — `space_ship_0.ogg` (download direto: https://opengameart.org/sites/default/files/space_ship_0.ogg) | EZduzziteh — https://opengameart.org/content/thruster | CC0 1.0 Universal |
| `heal_cast.ogg` | Som de cura da Jade (+20 HP) | *Cure Magic* — `Cure2.wav` (pack: https://opengameart.org/sites/default/files/curemagic.zip) | Someoneman — https://opengameart.org/content/cure-magic | CC0 1.0 Universal |
| `dodge_roll.ogg` | Esquiva/rolar rápido (dash sci-fi) | Kenney *Digital Audio* — `Audio/phaseJump2.ogg` | Kenney — https://kenney.nl/assets/digital-audio | CC0 1.0 Universal |
| `victory_fanfare.ogg` | Fanfarra curta de Vitória/MVP | *Sci-fi Puzzle Jingle & Result* — `Sci-fi Puzzle Clear (Jingle).ogg` (pack: https://opengameart.org/sites/default/files/ogg_sci-fi_puzzle_jingle_result.zip) | MintoDog — https://opengameart.org/content/sci-fi-puzzle-jingle-result | CC0 1.0 Universal |

## Ajustes feitos na conversão

- **lobby_bgm.ogg**: crossfade de potência constante de 250 ms entre o final e o início da faixa, para o loop não dar estalo (o arquivo original terminava com um salto de amplitude). **Atenção:** no Godot 4.8 instalado aqui, a importação padrão de `.ogg` vem com `loop=false` (verificado numa cópia de teste do projeto). Para a trilha repetir, ative **Loop** no painel Importar do `lobby_bgm.ogg` ou faça `stream.loop = true` no `SoundManager` antes de tocar a BGM.
- **jetpack_boost.ogg**: recorte dos primeiros 1,8 s do propulsor original (depois de remover o silêncio inicial), com fade-in de 20 ms e fade-out de 450 ms.
- **dodge_roll.ogg**: silêncio inicial removido e fade-in curtíssimo de 5 ms.
- Demais arquivos: apenas remoção de silêncio nas pontas, normalização de pico e conversão para Ogg Vorbis.

## Licenças

- CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/

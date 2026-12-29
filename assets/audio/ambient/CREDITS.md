# Créditos de Áudio Ambiente — Ilha Verde (Neo Royale)

Todos os arquivos desta pasta são **CC0 1.0 Universal (domínio público)**: livres para uso pessoal, educacional e comercial, sem necessidade de atribuição. Os créditos ficam registrados por transparência.

Nenhum som foi sintetizado: todos foram baixados de bibliotecas públicas reais e convertidos para **Ogg Vorbis, 44,1 kHz, estéreo**. Os loops ambientes usam qualidade `-q:a 4` e os passos `-q:a 5`.

| Arquivo | Uso no jogo | Arquivo / pack original | Autor | Fonte | Licença |
|---|---|---|---|---|---|
| `amb_forest_wind.ogg` | Loop de vento suave + pássaros na Floresta / Campo Aberto e no interior da ilha (24,0 s) | *CC0 Nature, Rain & Water Ambiences* — `08_Autumn_Forest_Morasko.mp3` (ambiência de floresta no outono; trecho a partir de 40 s; pack: https://opengameart.org/sites/default/files/australwaves_cc0_ambience_pack.zip) | yorgen (AustralWaves) | https://opengameart.org/content/cc0-nature-rain-water-ambiences-11-long-field-recordings-%C2%B7-52-min | CC0 1.0 Universal |
| `amb_ocean_waves.ogg` | Loop de ondas calmas na Praia / Porto Velho e na costa (26,0 s) | *CC0 Nature, Rain & Water Ambiences* — `05_Ocean_Surf_Chuburna.mp3` (trecho a partir de 60 s; mesmo pack acima) | yorgen (AustralWaves) | https://opengameart.org/content/cc0-nature-rain-water-ambiences-11-long-field-recordings-%C2%B7-52-min | CC0 1.0 Universal |
| `amb_lake_water.ogg` | Loop de água calma no Lago Azul (24,0 s) | *Park ambiences* — `park_ambience_river.wav` (pequeno rio com queda d'água baixa, pássaros e vida selvagem; trecho a partir de 60 s; download direto: https://opengameart.org/sites/default/files/park_ambience_river.wav) | Thimras | https://opengameart.org/content/park-ambiences | CC0 1.0 Universal |
| `footstep_grass.ogg` | Passo curto da Jade na grama (0,24 s) | Kenney *Impact Sounds* — `Audio/footstep_grass_001.ogg` | Kenney | https://kenney.nl/assets/impact-sounds | CC0 1.0 Universal |
| `footstep_wood.ogg` | Passo curto da Jade em madeira — pontes, píeres do Porto Velho, deque da Praia (0,25 s) | Kenney *Impact Sounds* — `Audio/footstep_wood_001.ogg` | Kenney | https://kenney.nl/assets/impact-sounds | CC0 1.0 Universal |

## Ajustes feitos na conversão

- **Loops ambientes (`amb_forest_wind`, `amb_ocean_waves`, `amb_lake_water`)**: recorte de um trecho estável da gravação original e crossfade de potência constante do final sobre o início (3 s na floresta e no lago, 4 s no oceano), para o loop repetir sem estalo. Volume ajustado por ganho linear (picos entre −6,2 e −3,2 dBFS, média em torno de −20 a −22 dB). Reamostrados para 44,1 kHz quando a origem estava em 48 kHz.
- **`footstep_grass.ogg`**: o arquivo original do Kenney tem ~0,67 s, mas o passo em si termina por volta de 0,14 s e o resto é silêncio. Foi cortado em 0,24 s, com fade-in de 3 ms e fade-out de 50 ms.
- **`footstep_wood.ogg`**: fade-in de 3 ms; pico ajustado para −1,5 dBFS.
- **Loop no Godot 4**: a importação padrão dos `.ogg` vem com `loop=false`. O script `scripts/arena/ambient_audio.gd` duplica cada stream ambiente e define `loop = true` em tempo de execução, então os loops funcionam sem mexer na importação.

## Licença

- CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/

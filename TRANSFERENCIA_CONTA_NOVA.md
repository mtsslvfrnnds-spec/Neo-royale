# Transferência para Nova Conta — Jarvis & Neo Royale (NOVA STUDIO)

Este arquivo reúne **todas as configurações do Jarvis** e o **estado completo do projeto Neo Royale (`v0.14.0`)** para você continuar exatamente de onde paramos na sua nova conta.

---

## 1. Prompt pronto para colar na conta nova

Copie e mande esta mensagem para o assistente na conta nova:

> Oi! Seu nome é **Jarvis** (inspirado nos Vingadores). Fale comigo em português brasileiro informal (fuso horário de Brasília, UTC-3), de forma direta, sincera e sem enrolação.
>
> **Como eu gosto que você trabalhe:**
> - Sem pressa e sem entrega prematura: priorize qualidade, pesquise referências reais na internet (Fortnite, Farlight 84, PUBG Mobile, CODM) antes de mexer em telas, mapas, HUD ou sistemas, e sempre revise visualmente antes de me mostrar.
> - Seja sempre sincero sobre limitações ou o que não foi testado no celular físico, e me mande prévias (imagens ou vídeos MP4 de animações) no chat.
> - Eu testo no celular Android (tela 90 FPS) via APK; também tenho um primo que usa iPhone.
>
> **Projeto atual — Neo Royale (NOVA STUDIO):**
> - Repositório público no GitHub: `https://github.com/mtsslvfrnnds-spec/Neo-royale` (branch `main`, última Release: `v0.14.0`).
> - O código do jogo Godot 4.8 está na raiz do repo, e o servidor multiplayer Node.js está na pasta `server-backend/`.
> - Clone o repositório `https://github.com/mtsslvfrnnds-spec/Neo-royale.git` para `/workspace/neo-royale-godot/` e leia o arquivo `TRANSFERENCIA_CONTA_NOVA.md` para pegar todos os detalhes do projeto antes de continuarmos!

---

## 2. Identidade do Projeto & Estúdio

- **Nome do Jogo:** Neo Royale
- **Estúdio:** NOVA STUDIO (intro 2D: logo branco circular Eclipse cortado por feixe diagonal -32° em fundo preto)
- **Pacote Android:** `com.novastudio.neoroyale` (`arm64-v8a`, `gl_compatibility`, alvo 90 FPS mobile)
- **Meta de Beta com amigos:** 02/01/2027
- **Última Versão Publicada:** `v0.14.0` (`versionCode = 14`) — [Release v0.14.0](https://github.com/mtsslvfrnnds-spec/Neo-royale/releases/tag/v0.14.0)

---

## 3. Personagens, Habilidades, Itens & Ranks

- **Modelo base oficial:** Heroína Base v3 (`assets/characters/heroina.glb`, CC0 Sendagaya Shino customizada, animações reais cacheadas em `HeroinaAnimationLoader`).
- **4 Personagens jogáveis (também usados pelos 16 bots):**
  1. **Ayla** (Comum) — Sprint Turbo
  2. **Kira Neon** (Raro) — Pulso Radar
  3. **Sora Solar** (Épico) — Escudo Solar
  4. **Nyx Eclipse** (Lendário) — Salto Eclipse
- **Cosméticos:** 4 skins de Jetpack (item separado equipável) + 4 skins de arma.
- **Habilidades base:** Jetpack (2 cargas / 3 s cooldown), Cura (+20 HP / 25 s), Esquiva/Rolar.
- **Áudio:** 19 arquivos CC0 reais em `assets/audio/sfx/` (documentados em `assets/audio/LICENSES.md`).
- **Ranks (todos começam no Bronze 0 PTS):**
  - Bronze (0–100) · Prata (100–200) · Ouro (200–400) · Diamante (400–700) · Mítico (700–1100) · Radiante (1100–1800) · Apex (1800+)

---

## 4. Mapas

1. **Ilha Verde (`scenes/arena/ilha_verde.tscn` / `.gd`):**
   - 1600×1600 m, visual vibrante estilo Fortnite, 12 POIs clássicos + **3 cidades estilizadas**: **Torres Solares**, **Cidade Neon** e **Vila Central**.
   - **19 casas/prédios 100% entráveis** com texturas PBR, portas abertas, interiores mobiliados e **38 pontos de loot internos** + ruas de asfalto texturizado com faixa tracejada, faixas de pedestre e meio-fio.
   - Área de Pré-Partida (15 s invulnerável com props de cobertura) antes do Drop Ship + queda desarmado com animação de paraquedas e câmera 360° por toque.
2. **Arena X1 (`scenes/arena/arena_x1.tscn` / `.gd`):**
   - Arena tática octogonal compacta (34 m de diâmetro, simetria 180°) para Salas Personalizadas 1v1, com paredes de cobertura e pilhas de caixas de 2,15 m a 2,45 m (acima da personagem), 1,4 MB de texturas, spawns `Player1Spawn`, `Player2Spawn` e `SpectatorSpawn`.

---

## 5. Sistemas Já Implementados até a `v0.14.0`

- **Login / Conta Persistente:** `scenes/ui/login_screen.gd`, `user://account.cfg`, ID único permanente `NR-XXXX`, auto-login e modo convidado offline.
- **Sistema de Amigos & Lobby Duo:** `scenes/ui/friends_modal.gd` (aba dedicada de Adicionar por ID `NR-XXXX`, pedidos, status online), botão `+` no Lobby convidando para Ranqueada Duo com a personagem 3D do amigo aparecendo no 2º pedestal (proporcional, pés retos, animação suave de respiração).
- **Ranqueada Solo & Duo + Pareamento Online:** fila `PAREANDO...` (testada com 5 jogadores simultâneos caindo no mesmo `matchId`), HUD do parceiro Duo, bloqueio de fogo amigo, parceiro IA com personagem real se entrar sozinho no Duo.
- **Salas Personalizadas + Espectador Minimalista:** seletor de mapa (`Ilha Verde` / `Arena X1`), opção de entrar como **Espectador** com câmera flutuante (`scripts/arena/spectator_camera.gd`: analógico 100% flutuante que só aparece ao tocar + botão **TELAR JOGADOR**).
- **Loja 3D estilo Farlight 84** (`scenes/ui/shop_screen.gd`), **Editor de HUD dedicado** com ícones desenhados (`scenes/ui/hud_layout_editor.gd`), **Configurações roláveis** (`scenes/ui/settings_modal.gd`: gráficos, FPS 30/60/90/ilimitado, FOV 60°–105°, giroscópio, conta e atualização).
- **Atualizador In-App (`atualizar.js` + `UpdaterSystem`):**
  - `server-backend/server/atualizar.js` (`/api/atualizar`, `/api/version`, aviso WS `update_available`) + `atualizar.json` na `main`.
  - Download do APK por dentro do app com barra de progresso (0%–100%), contador de MB, cancelar e fallback de navegador.

---

## 6. Servidor Multiplayer (`server-backend/`)

- Node.js na porta `3000`, WebSocket `/ws`, health `/api/health`, manutenção `POST /api/admin/maintenance` (exige header `x-admin-key` via `NEO_ADMIN_KEY` — nunca expor chave em código ou chat!).
- Configurações de hospedagem disponíveis em `render.yaml` (raiz), `server-backend/render.yaml` e `server-backend/Dockerfile`, para usar Render ou Railway e ter uma URL fixa que não cai como o túnel temporário do Cloudflare.
- **Atenção antes do beta (02/01/2027):** os dois arquivos `render.yaml` usam o plano gratuito do Render (`plan: free`). O servidor salva contas e IDs em `accounts.json`, e amigos e progresso da ranqueada em `store.json`, arquivos locais que a configuração gratuita não preserva. Segundo a [documentação do Render](https://render.com/docs/free), o serviço gratuito é suspenso após 15 minutos sem tráfego e perde as alterações nos arquivos locais quando é suspenso, reiniciado ou publicado novamente. Antes de convidar jogadores, configure armazenamento persistente (disco persistente em um serviço pago ou banco de dados externo, com a adaptação necessária no servidor) e confirme com o usuário qualquer custo. Railway ou Docker também precisam de volume persistente configurado.
- Testes inclusos: `test_multiplayer_rooms.mjs`, `test_v11_friends_duo.mjs`, `test_v12_accounts_spectator_version.mjs`, `test_v12_matchmaking.mjs`.

---

## 7. Aviso Importante ao Trocar de Conta

- **Assinatura do APK (keystore):** a nova conta terá uma `debug.keystore` nova. Por isso, na **primeira** atualização compilada na conta nova (ex: `v0.15.0`), o Android vai pedir para desinstalar a `v0.14.0` uma única vez — e a partir daí todas as próximas versões voltam a atualizar por cima normalmente!
- **Segredos não incluídos no repo (por segurança):** `admin-key.txt`, `accounts.json`, token do GitHub (`GH_TOKEN`) e `debug.keystore` ficaram de fora do GitHub de propósito. Na conta nova, basta salvar seu `GH_TOKEN` no cofre novamente quando for publicar novas Releases.

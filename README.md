# UserMods

Aplicativo Android do EoUser para organizar perfis, preferências locais, controles do jogo e integração com os serviços EoUser-BR.

## Versão 2.4.0

- Interface preta e branca com fonte VCR OSD Mono.
- Navegação: Painel, Perfis, Mods, Jogar, Optimizar e Logs.
- Painel de jogo com preferências de FPS, modo de entrada, sensibilidade do mouse, escala de controles e elementos de interface.
- Modos de teclado e mouse: Ligado, Automático (padrão) e Desligado. O Android detecta periféricos físicos.
- Tela de configurações com 50 preferências locais, busca, categorias, favoritos persistentes e restauração dos padrões.
- Integração EoUser-BR com controles de ativar, desativar e remover.
- Troca segura do ticket de identidade emitido pelo comando `/site`.
- Tela Jogar Comigo com fila, chat, confirmação manual de entrada, denúncias e ferramentas de moderação.

## Conectar a identidade EoUser-BR

1. Ative a integração EoUser-BR dentro do UserMods.
2. Entre em uma sala do servidor EoUser-BR no Among Us.
3. Digite `/site` no chat do jogo.
4. Compartilhe o link privado recebido e selecione UserMods.
5. O aplicativo envia o ticket de uso único para `POST /tickets/exchange` e guarda a identidade retornada no Android Keystore via `flutter_secure_storage`.

O ticket do comando `/site` expira em cinco minutos e só pode ser usado uma vez. Digitar um Friend Code não autentica uma conta e não concede permissões de proprietário ou moderador.

## Jogar Comigo

A tela usa a API do EoUser-BR e requer uma identidade emitida pelo servidor.

- O proprietário abre e fecha a disponibilidade manualmente e informa o código da sala.
- Jogadores autenticados entram ou saem da fila e conversam no chat.
- A chamada tem uma janela de dez segundos.
- A vez não é liberada automaticamente: o jogador confirma que entrou; se não conseguir, pode pedir ajuda manual.
- O proprietário ou um moderador nomeado pelo proprietário pode avançar a fila, remover mensagens, silenciar, expulsar da fila ou bloquear participação.
- Denúncias e histórico de ações são armazenados no servidor.
- Links, algumas palavras inadequadas, mensagens repetidas e envios muito rápidos são bloqueados pelo filtro inicial.

A notificação de abertura de sala nesta versão depende de o UserMods estar ativo em primeiro plano com a tela Jogar aberta e das duas preferências locais de popup/notificação ativadas. Notificações push em segundo plano exigem serviço remoto de entrega, registro de tokens de dispositivo e configuração de provedores; isso ainda não está configurado.

A entrada automática no lobby do Among Us não foi ativada porque não há uma integração pública e confirmada no app que permita inserir o código e confirmar a entrada com segurança. O aplicativo abre o jogo, copia o código e aguarda a confirmação manual do jogador.

## API EoUser-BR

Base URL: `https://eouser-br.duckdns.org:20991/siteapi`

A integração utiliza os seguintes endpoints:

- `GET /health`
- `GET /profiles/{friendCode}`
- `POST /tickets/exchange`
- `GET /community/state`
- `POST /community/room/open`
- `POST /community/room/close`
- `POST /community/queue/join`
- `POST /community/queue/leave`
- `POST /community/queue/confirm`
- `POST /community/queue/next`
- `POST /community/chat/send`
- `POST /community/chat/report`
- `POST /community/moderation/{delete|mute|kick|ban}`
- `GET /community/moderators`
- `POST /community/moderators`

As ações privadas usam Bearer token de identidade emitido pelo servidor. A API grava a sala, fila, mensagens, denúncias, moderadores e auditoria no arquivo `jogar-comigo.json` dentro do diretório de dados privado do EoUser-BR.

## Ativar o backend novo no VPS

O código do backend foi adicionado ao repositório EoUser-BR e validado pelo workflow .NET. Para ativá-lo no servidor real, o VPS ainda precisa receber a nova versão. No Termux, conecte-se ao VPS e execute o instalador oficial do próprio repositório:

```bash
ssh -p 20990 root@fr2.switched.cloud
curl -fsSL https://raw.githubusercontent.com/EoUserMan/EoUser-BR/main/vps/install.sh -o /root/install-eouser-br.sh
bash /root/install-eouser-br.sh
```

O instalador faz backup, recompila a API e o plugin e reinicia os serviços. Não envie senhas ou chaves privadas pelo chat.

## Login oficial do Among Us (sem conta UserMods)

1. Toque em **JOGAR**.
2. No primeiro acesso ou quando a sessão expirar, o UserMods abre o fluxo Google do site oficial `accounts.innersloth.com`.
3. No navegador compatível, toque em **Usar este login** na barra do Custom Tab. O navegador devolve o endereço ao UserMods sem precisar copiar ou compartilhar manualmente.
4. O app valida o ID token com o Google e guarda a sessão no armazenamento seguro do Android.
5. Com a sessão válida, **JOGAR** abre o Among Us. Quando expirar, o mesmo botão abre novamente o login, sugere a conta usada anteriormente e retoma a abertura do jogo após a confirmação.

Não existe cadastro, senha ou conta própria do UserMods.

**Limite atual:** o fluxo do site, a validação local e a renovação antes de abrir o jogo estão implementados. O repositório ainda não contém o bootstrap/runtime e o plugin que entregam o token ao processo do Among Us; portanto, o login do Google dentro do jogo ainda não está concluído. O Friend Code também ainda não é extraído automaticamente nem enviado ao Supabase. Isso exige a integração dentro do processo do jogo, sem pedir que o usuário digite o código.


## Limitações dos controles do jogo

- FPS, mouse, HUD e controles do painel são preferências do UserMods; não são gravados silenciosamente nas configurações internas do Among Us.
- O modo de teclado/mouse é salvo localmente e os periféricos físicos podem ser detectados pelo Android. Alterar o modo de entrada dentro do jogo exige integração cliente compatível.
- A tela pode abrir a instalação oficial do Among Us, mas a entrada automática em uma sala requer mecanismo suportado pelo jogo e confirmação confiável.
- DLLs importadas são armazenadas como arquivos; a tela de importação não executa esses arquivos.
- Preparar um ZIP do BepInEx não garante compatibilidade do runtime com a versão atual do jogo.
- Preferências de otimização não prometem ganhos de FPS nem alteram configurações do sistema Android.

## Segurança

O app não inclui chaves service-role ou senhas administrativas. Friend Code é identificador, não senha. Ações de proprietário e moderador são autorizadas no servidor.

## Build

O GitHub Actions executa análise Dart, testes Flutter, compila o APK release e envia o APK versionado como artefato.

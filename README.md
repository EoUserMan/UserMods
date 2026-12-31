# UserMods

Aplicativo Android do EoUser para perfis, mods, preferências locais e integração com Among Us.

## Versão

A versão de teste atual continua separada da integração nova, que está sendo desenvolvida na branch `feature/supabase-account-community`.

## Conta e identidade do jogo

O UserMods não cria conta própria.

1. Toque em **JOGAR**.
2. Entre pelo fluxo Google no site oficial `accounts.innersloth.com`.
3. Confirme em **Usar este login** no navegador.
4. Na primeira utilização, informe manualmente o Friend Code do Among Us.
5. O UserMods envia o token Google ao Supabase. O servidor valida o token no Google, associa o Friend Code à identidade Google e impede que o mesmo código seja vinculado por duas contas diferentes.

O token fica no armazenamento seguro do Android. A senha Google não é solicitada nem armazenada pelo UserMods.

O Friend Code é identificador, não senha. A primeira conta Google que vincular o código de proprietário recebe o cargo; o Supabase fixa o `sub` Google no registro único `usermods_owner_claim`, para que o cargo não possa ser transferido ao mudar o Friend Code. Faça essa primeira vinculação antes de distribuir o APK, porque o Friend Code por si só não prova quem está usando a conta.

## Jogar Comigo

A tela Jogar Comigo usa as Edge Functions do Supabase, sem depender da API do EoUser-BR.

- O proprietário abre e encerra a sala manualmente e informa o código do lobby.
- Outros usuários entram e saem da fila.
- A chamada dura dez segundos. Quando o prazo termina, o jogador volta ao final da fila.
- O jogador confirma que entrou; se não conseguir, pede ajuda. Um moderador pode avançar a fila.
- O chat limita o tamanho das mensagens, bloqueia links e aplica limite de envio.
- O proprietário pode nomear moderadores. Moderadores podem remover mensagens, silenciar ou expulsar participantes e aplicar bloqueios.
- Denúncias e histórico de moderação ficam no Supabase.
- O app consulta o estado da fila periodicamente e pode notificar quando uma sala abre, conforme as preferências locais.

A entrada no lobby e a confirmação de que a pessoa entrou continuam manuais. Esta branch ainda não possui o plugin/runtime no processo do Among Us que faria a leitura automática do Friend Code, entregaria o token ao jogo e automatizaria a entrada no código da sala.

## Supabase

Projeto: `esbykzqgrdfpivanbzui`.

As tabelas da comunidade têm RLS habilitado e não concedem acesso direto a clientes anônimos ou autenticados. As Edge Functions validam o ID token Google recebido, executam as operações no servidor e guardam as chaves privilegiadas fora do APK.

Funções:
- `link-game-account`: valida o token Google e vincula o Friend Code.
- `usermods-community`: salas, fila, chat, denúncias, moderação e auditoria.
- `bind-eouser-identity`: endpoint antigo desativado; retorna HTTP 410.

A tabela legada `eouser_site_identities` e os três registros existentes foram preservados. O índice único normalizado foi adicionado sem apagar dados.

## Limitações do jogo

- O botão JOGAR valida o login no site da Innersloth e abre o Among Us instalado.
- Ainda não há o plugin Android/FusionCore equivalente ao CriCriConta para entregar o token ao processo do jogo.
- A extração automática do Friend Code e a entrada automática no lobby dependem desse runtime.
- FPS, mouse, HUD e outras opções do painel são preferências do UserMods; não são aplicadas silenciosamente às configurações internas do Among Us.
- Importar uma DLL não garante que ela seja compatível nem que seja carregada pelo runtime Android.

## Build

O GitHub Actions executa análise Dart, testes Flutter, compila o APK release e publica o APK versionado como artefato.

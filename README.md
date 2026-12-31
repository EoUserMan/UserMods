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

A entrada no lobby e a confirmação de que a pessoa entrou continuam manuais. O runtime Android IL2CPP está sendo integrado nesta branch para inicializar o BepInEx dentro do processo do Among Us; essa integração ainda depende do build e de teste em aparelho antes de ser considerada funcional.

## Supabase

Projeto: `esbykzqgrdfpivanbzui`.

As tabelas da comunidade têm RLS habilitado e não concedem acesso direto a clientes anônimos ou autenticados. As Edge Functions validam o ID token Google recebido, executam as operações no servidor e guardam as chaves privilegiadas fora do APK.

Funções:
- `link-game-account`: valida o token Google e vincula o Friend Code.
- `usermods-community`: salas, fila, chat, denúncias, moderação e auditoria.
- `bind-eouser-identity`: endpoint antigo desativado; retorna HTTP 410.

A tabela legada `eouser_site_identities` e os três registros existentes foram preservados. O índice único normalizado foi adicionado sem apagar dados.

## Limitações do jogo

- A inicialização dos perfis passa pelo bootstrap Android baseado no FusionCore, em vez de abrir o jogo diretamente.
- O build prepara o BepInEx Fusion, o .NET ARM64, as bibliotecas nativas e os hooks do Unity IL2CPP.
- Um plugin de diagnóstico mínimo é empacotado para registrar `USERMODS_ANDROID_RUNTIME_SMOKE_TEST: PLUGIN_LOADED` no `LogOutput.log`. Esse marcador só comprova a inicialização do plugin quando aparecer no log do jogo.
- As DLLs importadas são copiadas para `BepInEx/plugins` depois de validação básica de PE/.NET. Isso não garante compatibilidade de APIs, dependências ou hooks do mod.
- São esperadas DLLs gerenciadas compatíveis com o runtime Android/IL2CPP. DLLs nativas de Windows e plugins que dependem de APIs exclusivas do PC não são convertidos automaticamente.
- O runtime é ARM64 e depende da versão do Unity/IL2CPP do jogo; o primeiro APK ainda precisa ser testado no aparelho.
- FPS, mouse, HUD e outras opções do painel são preferências do UserMods; não são aplicadas silenciosamente às configurações internas do Among Us.

## Runtime Android IL2CPP

A branch integra o FusionCore do projeto All Of Us Mods como módulo Android e fixa a origem no commit `37cd79c057a3807d885f9010a7ec1d9a54f2c2fa`. O código é obtido durante o workflow de build, e a licença GPL-3.0 upstream é preservada em `android/fusioncore/FUSIONCORE-LICENSE.txt` e incluída nos assets do runtime no APK.

O workflow também compila um plugin de diagnóstico `.NET Standard 2.0` contra as assemblies BepInEx do runtime. Ele não altera partidas: apenas escreve um marcador no log quando BepInEx chama `Load()`.

O uso e a redistribuição do runtime FusionCore devem respeitar a GPL-3.0 e os avisos de terceiros. O runtime não torna DLLs Windows universalmente compatíveis com Android.

## Build

O GitHub Actions executa análise Dart, testes Flutter, compila o APK release e publica o APK versionado como artefato.

# Supabase do UserMods — cliente desconectado

A versão 2.1.0 do aplicativo UserMods não inicializa o cliente Supabase e não envia solicitações de autenticação, cadastro, CC ou sincronização. O aplicativo pode abrir sem depender da disponibilidade do backend.

## O que foi desativado no aplicativo

- Login UserMods por e-mail e senha.
- Cadastro e sessão de conta do UserMods.
- Painel de conta online e operações de associação CC.
- Chamadas de leitura ou escrita no backend.
- Captura/armazenamento de links de sessão do jogo.

Os perfis, preferências, arquivos importados e logs locais continuam sendo armazenados no aparelho.

## Recursos preservados para o futuro

As migrações e Edge Functions em \`supabase/\` permanecem versionadas como histórico. Elas não são implantadas nem executadas pelo aplicativo.

O ID de projeto anteriormente documentado para o backend UserMods é \`hgfegckrukgzrlluoqnp\`. O estado remoto deve ser conferido no painel Supabase: a desconexão do cliente neste repositório não pausa, apaga ou altera o projeto remoto.

## Retomada futura

Antes de reativar login, CC ou sincronização:
1. Restaurar o projeto e confirmar que está saudável.
2. Revisar RLS e a Edge Function \`review-cc-request\`.
3. Integrar um provedor de autenticação sem expor chaves secretas no APK.
4. Testar operações do app e do site que compartilham o backend.

Nunca coloque \`service_role\` ou chaves secretas no APK, em código público ou em commits.

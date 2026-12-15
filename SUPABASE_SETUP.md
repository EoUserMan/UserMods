# Configuração Supabase do UserMods

O UserMods e o site EoUser-BR usam o mesmo projeto Supabase e as mesmas contas Auth. A chave publicável pode ficar no cliente; a segurança depende de RLS e Edge Functions. Nunca coloque a service-role key no APK, site, GitHub ou chat.

## CC compartilhado

- cc_requests continua sendo a fila única de solicitações enviada pelo UserMods ou pelo site EoUser-BR.
- cc_memberships é a autorização oficial compartilhada: approved libera recursos CC; revoked remove o acesso.
- Usuários autenticados só podem ler sua própria autorização. Somente a função administrativa pode alterar a autorização.
- A aprovação pelo UserMods ou pelo site atualiza a mesma autorização.
- O site usa o mesmo e-mail/senha cadastrados no UserMods.

## Banco de dados

A migração supabase/migrations/202612140001_cc_memberships.sql cria a tabela de autorização e a função transacional review_cc_request. Ela já foi aplicada ao projeto Supabase hgfegckrukgzrlluoqnp.

## Autenticação e proprietário

1. O app e o site usam Supabase Auth (e-mail/senha).
2. O proprietário deve ter app_metadata.role = "owner"; nunca use user_metadata para autorização.
3. A Edge Function review-cc-request verifica o JWT com auth.getUser() e exige o papel owner antes de aprovar, rejeitar ou revogar.
4. A service-role key permanece somente nos secrets do Supabase.

## Testes

- Cadastre ou entre com a mesma conta no UserMods e no site.
- Envie uma solicitação por qualquer uma das interfaces; ela aparece na mesma fila.
- Aprovar deve criar/atualizar cc_memberships.status = approved.
- Revogar deve mudar para revoked.
- A conta comum só pode ler sua própria solicitação e autorização.

O status de CC é separado do login Among Us/Starlight. A conexão do servidor Impostor e a expulsão automática ainda precisam ser integradas ao processo de criação de sala.

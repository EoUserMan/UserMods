# Supabase do UserMods — integração pausada

O aplicativo UserMods 2.0 não inicializa nem acessa o Supabase durante a abertura. Isso permite que o app continue iniciando quando o projeto estiver pausado.

## O que mudou no aplicativo

- Login comum por e-mail e senha removido.
- Dependência supabase_flutter removida do app.
- Painel de conta online substituído por um aviso de serviço pausado.
- Envio de solicitações CC e consulta de cc_memberships desativados no cliente.
- As migrações e a Edge Function continuam versionadas neste repositório como histórico; não são executadas pelo aplicativo.

## Estado do backend

O projeto Supabase associado anteriormente ao UserMods é hgfegckrukgzrlluoqnp. Este arquivo registra a intenção de manter a integração em pausa. Nenhuma alteração de schema, remoção de dados ou restauração do projeto é feita pelo aplicativo.

O site EoUser-BR que compartilha esse projeto e suas contas Auth também pode ficar indisponível enquanto o mesmo projeto estiver pausado.

## Retomada futura

Antes de reativar login, CC ou sincronização:
1. Restaurar o projeto e confirmar que está saudável.
2. Revisar RLS e a Edge Function review-cc-request.
3. Reintegrar autenticação com o provedor escolhido, sem expor service-role keys.
4. Testar a leitura e envio de solicitações a partir do app e do site.

Não coloque chaves secretas no APK, no código público, em commits ou em mensagens.

# Supabase — UserMods

Projeto Supabase: `esbykzqgrdfpivanbzui`.

O UserMods não mantém conta ou senha própria. A identidade é baseada no login Google usado pelo Among Us no site oficial da Innersloth.

## Fluxo de login e vínculo

1. O app abre `accounts.innersloth.com`.
2. O usuário entra com a conta Google vinculada ao Among Us e toca em **Usar este login**.
3. O app aceita apenas o endereço HTTPS do domínio oficial, valida o ID token no Google e guarda a sessão no Android Keystore por `flutter_secure_storage`.
4. Na primeira utilização, o usuário digita o Friend Code.
5. O app envia o token Google e o Friend Code para a Edge Function `link-game-account`.
6. A função valida novamente o ID token no Google, associa o Friend Code ao `sub` Google e rejeita Friend Codes já vinculados a outra conta.

A função `link-game-account` utiliza a tabela `usermods_game_accounts`. A chave publishable fica no app; a chave privilegiada é lida apenas dentro da Edge Function.

## Proprietário

O Friend Code configurado no servidor é `closesense#5474`. A primeira conta Google que vincular esse código recebe o papel `owner`. O registro singleton `usermods_owner_claim` fixa permanentemente o `sub` Google dessa conta, mesmo que o Friend Code seja alterado depois; uma segunda conta não pode assumir o cargo.

**Importante:** Friend Code não é segredo. Faça a primeira vinculação com a conta Google do proprietário antes de distribuir o APK. O registro legado de `eouser_site_identities` não contém um vínculo Google/email confirmado que permita migrar automaticamente a propriedade.

## Comunidade

A Edge Function `usermods-community` trata:
- estado da sala, fila e posição;
- abrir/encerrar sala;
- entrar/sair da fila;
- chamada com prazo de dez segundos, confirmação e pedido de ajuda;
- avanço da fila;
- chat, filtro de links, limite de mensagens e silenciamento;
- denúncias, remoção de mensagens, expulsão e bloqueio;
- nomeação/remoção de moderadores e histórico de auditoria.

As tabelas têm RLS habilitado. Clientes não recebem permissões diretas nas tabelas. As funções usam o cliente administrativo apenas no backend após validar o token Google.

## Funções

- `link-game-account`: ativa, verifica token Google e vincula o Friend Code.
- `usermods-community`: ativa, API da comunidade.
- `bind-eouser-identity`: substituída por resposta HTTP 410; não chama mais o EoUser-BR.

## Runtime dentro do jogo

O login do site e o vínculo Supabase funcionam no lado do UserMods. A leitura automática do Friend Code dentro do processo do Among Us e a entrega do token ao jogo exigem um plugin/runtime Android que ainda não está incluído no repositório UserMods. Por enquanto o jogador informa o Friend Code e confirma manualmente a entrada na sala.

# Autenticação do UserMods

O UserMods não possui cadastro nem conta própria. A identidade usada para jogar é a conta Google vinculada ao Among Us pelo site oficial da Innersloth.

## Login oficial do Among Us

1. Ao tocar em **JOGAR** sem uma sessão válida, o app abre o fluxo Google usado por `accounts.innersloth.com`.
2. O navegador exibe a ação **Usar este login** na barra do Custom Tab. Ao tocá-la, o navegador devolve o endereço oficial diretamente ao UserMods.
3. O app valida o domínio e consulta o endpoint de validação do Google para confirmar o ID token, o público e a expiração.
4. O token e os dados mínimos da conta ficam no armazenamento seguro local do Android.
5. Enquanto a sessão estiver válida, **JOGAR** abre o Among Us. Quando expirar, o botão abre o login novamente, indica a conta Google anterior por `login_hint` e, após a confirmação, retoma a abertura do jogo.

O login não solicita a senha Google dentro do UserMods. O app não recebe a senha.

## Limite da integração atual

Esta implementação cobre o fluxo do site, o retorno ao app, a validação da sessão e a renovação antes de abrir o jogo. Ela ainda não injeta o ID token no processo do Among Us: o repositório atual não contém o bootstrap/runtime Android nem um plugin equivalente ao `CriCriConta.dll` que entrega a credencial ao jogo. Portanto, não se deve considerar o login Google dentro do jogo concluído apenas porque o site confirmou a conta.

O Friend Code também ainda não é lido automaticamente pelo jogo nem enviado ao Supabase. No código de referência do CriCri Mods, ele é lido dentro do processo do jogo por `DestroyableSingleton<EOSManager>.Instance.FriendCode` (veja [AmigosCricriBr.cs](https://github.com/Cricri124/CriCri-Mods/blob/main/embutidos/CriCriServidor/src/AmigosCricriBr.cs)). O UserMods ainda não carrega um runtime/plugin equivalente; a tela atual abre o Among Us original. Por isso essa leitura automática é a próxima integração necessária. O app não pede que o usuário digite esse código.

## Supabase

O login Google do Among Us não é uma conta UserMods nem substitui a autenticação do backend. O cliente Supabase continua desconectado nesta versão; nenhuma chave `service_role` é colocada no APK. Preservei a tabela existente e adicionei o índice único `eouser_site_identities_friend_code_normalized_uidx`, que impede códigos duplicados após remover espaços externos e ignorar diferenças entre maiúsculas/minúsculas. Os três registros existentes foram preservados. Depois que o runtime fornecer o Friend Code, a vinculação poderá ser feita por uma operação protegida no backend.

As migrações e Edge Functions em `supabase/` permanecem versionadas no repositório. Não são apagadas por esta implementação.

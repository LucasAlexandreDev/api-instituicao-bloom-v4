# Patch obrigatório — API de Autenticação

## Por que este patch existe

A auditoria identificou que `POST /cadastro/adm/funcionario` na API de Autenticação valida somente JWT e perfil `Administrador`. Sem uma validação adicional, uma conta Administrador ainda sem instituição poderia chamar diretamente essa rota e cadastrar Funcionários fora do onboarding institucional.

## Aplicação

1. Abra o projeto `api-autenticacao-bloom-v2`.
2. Faça backup do arquivo `controller/cadastro/cadastroFuncionarioController.js`.
3. Substitua esse arquivo pelo arquivo de mesmo nome nesta pasta.
4. Confirme que a API de Autenticação está conectada ao mesmo banco `db_senai_bloom` e que `tbl_administrador_instituicao` existe.
5. Reinicie e teste a API de Autenticação.

## Comportamento

- Administrador sem vínculo em `tbl_administrador_instituicao`: a API responde `403 NAO_AUTORIZADO`.
- Administrador com vínculo: o fluxo original de cadastro/convite permanece igual.
- Funcionário/Aluno: continuam bloqueados pelo middleware `exigirPerfil('Administrador')` da rota.

Este arquivo altera somente o controller de cadastro de Funcionários. Não copie `.env`, `node_modules` ou outros arquivos da Autenticação para este pacote.

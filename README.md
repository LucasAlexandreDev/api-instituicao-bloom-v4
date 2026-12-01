# Bloom — API de Instituição V4 (base V3.2)

API responsável pela gestão institucional do Bloom, pelo painel de indicadores coletivos e pelo gateway HTTP consumido pela API de Estudante.

**Versão:** 4.0.0  
**Porta local padrão:** `8082`  
**Prefixo:** `/v1/bloom/instituicao`  
**Documentação:** `/docs`  
**Runtime:** Node.js `>=18.18.0`  
**Banco:** MySQL 8 / Knex Query Builder  
**Padrão:** CommonJS, Express 5, controllers, services e DAOs separados.

A API não implementa o chatbot da capivara. Esse recurso ficará em uma API própria e será integrado posteriormente.

## 1. Responsabilidades da API

- Cadastro da instituição e gestão do perfil Administrador.
- Cadastro e gestão de Funcionários e seus vínculos institucionais.
- CRUD de cursos, matérias, turmas, salas, grade horária, eventos e comunicados.
- Códigos de acesso de turma armazenados somente como HMAC-SHA256 no banco.
- Redes de apoio institucionais, pesquisa externa pelo OpenStreetMap/Overpass e avaliações.
- Locais institucionais usados no formulário de denúncia.
- Feed institucional: publicação, comentários, perguntas, curtidas e respostas da equipe.
- Denúncias, triagem, histórico de status, evidências e chat de acolhimento em tempo real via Socket.IO.
- Home institucional e indicadores coletivos de bem-estar.
- Gateway privado consumido pela API de Estudante.

## 2. Arquitetura de integração

```text
Aplicativo / Front-end
       |
       +---- Bearer JWT ----> API de Autenticação (8080)
       |
       +---- Bearer JWT ----> API de Estudante (8081)
                                  |
                                  | HTTP interno
                                  | X-Bloom-Integration-Key
                                  | X-Estudante-Id
                                  v
                         API de Instituição (8082)
                                  ^
                                  | Socket.IO autenticado por Bearer JWT
                                  | Chat de denúncias em tempo real
                                  |
                                  +---- MySQL Bloom
                                  +---- Azure Blob
                                  +---- IBGE / Overpass

API de Instituição (8082)
       |
       | HTTP interno: somente indicadores agregados
       | X-Bloom-Integration-Key
       v
API de Estudante (8081)
```

A API de Estudante é a única responsável por receber e processar avaliações individuais, humor e outros registros emocionais. A API de Instituição **não consulta diretamente essas tabelas**. Para os painéis, ela solicita à API de Estudante apenas resultados agregados por turma e período.

### Chaves entre serviços

As duas integrações usam segredos diferentes:

| Variável na API de Instituição | Deve ser igual a | Uso |
|---|---|---|
| `INTEGRACAO_ESTUDANTE_SERVICE_KEY` | Estudante: `INSTITUICAO_API_SERVICE_KEY` | Autoriza chamadas Estudante → Instituição. |
| `ESTUDANTE_API_INTEGRATION_TOKEN` | Estudante: `INTEGRACAO_INSTITUICAO_TOKEN` | Autoriza chamadas Instituição → Estudante para indicadores agregados. |
| `INTEGRACAO_INSTITUICAO_SERVICE_KEY` | Autenticação: chave esperada em `X-Bloom-Service-Key` | Autoriza Instituição → Autenticação no cadastro/gestão de contas institucionais. |
| `CODIGO_ACESSO_TURMA_SECRET` | Segredo exclusivo | HMAC-SHA256 dos códigos de acesso de turma. |
| `FUNCIONARIO_VINCULO_SECRET` | Segredo exclusivo | Reconciliação segura de vínculo funcional. |

Use segredos aleatórios diferentes, com pelo menos 32 caracteres. Nunca coloque essas chaves no aplicativo ou no front-end.

## 3. Configuração local

1. Instale Node.js `18.18` ou superior.
2. Copie `.env.example` para `.env` e preencha MySQL, URLs das APIs, segredos e Azure/Azurite.
3. Instale as dependências declaradas no `package.json` e inicie a aplicação:

```bash
npm install
npm run check
npm test
npm start
```

Modo de desenvolvimento:

```bash
npm run dev
```

### URLs locais

| Serviço | URL base |
|---|---|
| API de Autenticação | `http://localhost:8080/v1/bloom/autenticacao` |
| API de Estudante | `http://localhost:8081/v1/bloom/estudante` |
| API de Instituição | `http://localhost:8082/v1/bloom/instituicao` |

### Azure Blob / Azurite

Para desenvolvimento local, `AZURE_STORAGE_CONNECTION_STRING=UseDevelopmentStorage=true` pode ser usado com Azurite em execução. A API cria o container configurado em `AZURE_STORAGE_CONTAINER` quando necessário. Em produção, use uma conta Azure e o container `bloom-midias-instituicao`. As imagens de curso, matéria, turma e sala podem ser enviadas no próprio POST/PATCH em `multipart/form-data`, campo `file`; a API grava os metadados em `tbl_midia` e associa `id_midia_icone`. Consulte `docs/IMAGENS_CRUD_V4.md` para o contrato completo e `docs/REVISAO_COMPATIBILIDADE_DB_V4.md` para o relatório da revisão do código e do banco. A resposta inclui `url_midia_icone`.

### Serviços externos

- **IBGE:** estados e municípios. Configurado por `IBGE_API_BASE_URL`.
- **OpenStreetMap / Overpass:** pesquisa temporária de redes de apoio. Não exige chave Google nem habilitação de faturamento. Configure `OVERPASS_API_URL`, fallbacks, timeout e limites de concorrência.
- **Azure Blob:** arquivos institucionais e evidências de denúncias.
- **API de Autenticação:** valida Bearer JWT e participa do cadastro de funcionário.
- **API de Estudante:** recebe solicitações internas do aluno e fornece agregados protegidos.

## 4. Banco de dados

A API foi alinhada ao conjunto final de scripts Bloom que já foi executado. O pacote inclui cópias de referência em `database/`:

1. `reference/db_Bloom_Creates.sql`
2. `inserts/db_Bloom_Inserts.sql`
3. `functions/db_Bloom_Functions.sql`
4. `indexes/db_Bloom_Indexes.sql`
5. `procedures/db_Bloom_Procedures.sql`
6. `views/db_Bloom_Views.sql`
7. `triggers/db_Bloom_Triggers.sql`

Os scripts estão sincronizados com os arquivos consolidados V4 e, para uma base vazia, devem ser executados nesta ordem: CREATE, INSERTS, FUNCTIONS, INDEXES, PROCEDURES, VIEWS e TRIGGERS. **Não execute novamente CREATE/INSERTS sobre uma base já populada sem avaliar o impacto.** A API não executa scripts SQL automaticamente ao iniciar. A migração incremental citada acima é alternativa para uma base legada, não uma etapa adicional do fluxo completo.

### Ajuste de turmas existentes para a V3.1

A V3.1 exige `id_turno` em toda turma que receber novos vínculos por código. Antes de liberar os códigos, verifique se há turmas legadas sem turno:

```sql
SELECT id, nome, id_curso
FROM tbl_turma
WHERE id_turno IS NULL;
```

Consulte `GET /catalogos/turnos` e atualize cada turma com `PATCH /turmas/:id`, enviando o `id_turno` correto. A atualização também sincroniza o turno das matrículas ativas daquela turma. Não atribua um turno automaticamente sem confirmar os horários reais da turma. A pré-validação do código e a renovação não aceitam turmas sem turno.

### Compatibilidades revisadas

- `tbl_turma_codigo_acesso` usa `codigo_hash`, não armazena código puro. O segredo `CODIGO_ACESSO_TURMA_SECRET` é obrigatório; o código puro só é devolvido no momento de criação/renovação.
- O cadastro do Administrador inicial precisa de um cargo administrativo válido (`coordenador`) em `tbl_cargo`.
- O status inicial de denúncia é `enviada`; os estados seguintes são `lida_pela_equipe`, `em_andamento` e `encerrada`.
- Os relacionamentos de denúncia usam as tabelas de associação `tbl_denuncia_tipo` e `tbl_denuncia_envolvido`.
- Os indicadores institucionais usam `tbl_indicador_instituicao_snapshot` e as Views do pacote final.

## 5. Organização do projeto

```text
api-instituicao-bloom-v3/
├── app.js
├── config/                 # Envelope e mensagens padronizadas
├── controller/             # Controllers por módulo
├── database/               # Scripts SQL finais de referência
├── docs/                   # OpenAPI, Postman e contratos
├── integracoes/            # Compatibilidade auxiliar com Autenticação
├── middleware/             # Autenticação, contexto, perfis e uploads
├── model/
│   ├── DAO/                # Consultas e persistência via Knex
│   └── database_config/    # Conexão MySQL
├── routes/                 # Rotas institucionais e gateway do Estudante
├── service/                # Azure, IBGE, Overpass e integração de indicadores
├── tests/                  # Testes automatizados
└── utils/                  # Validação e paginação
```

O código utiliza `require/module.exports`, funções e objetos simples. Não há camada DTO. As consultas SQL são construídas com Knex Query Builder; expressões SQL pontuais são usadas somente quando necessárias para agregações ou comparações.

## 6. Endpoints administrativos

Todas as rotas abaixo usam o prefixo `/v1/bloom/instituicao`.

### Saúde e documentação

- `GET /` — identificação da API.
- `GET /health/live` — processo HTTP ativo.
- `GET /health/ready` — MySQL e configurações obrigatórias.
- `GET /docs` — Swagger UI.
- `GET /docs/openapi.yaml` — documento OpenAPI.

### Cadastro e contexto

Rotas públicas (sem JWT):
- `GET /catalogos/ibge/estados`
- `GET /catalogos/ibge/estados/:codigoEstado/municipios`
- `GET /catalogos/segmentos`
- `POST /cadastro-conta` — cria o usuário Administrador e a Instituição em uma operação.

Rotas autenticadas:
- `GET /cadastro/status`
- `GET /instituicoes/vinculadas`
- `GET /contexto`
- `GET /instituicao`
- `PATCH /instituicao`

### Gestão de funcionários

- `GET /funcionarios`
- `POST /funcionarios` (Administrador)
- `POST /funcionarios/vinculos/reconciliar` (Administrador)
- `PATCH /funcionarios/:idFuncionario/status` (Administrador)
- `POST /funcionarios/:idFuncionario/redefinir-senha` (Administrador)
- `DELETE /funcionarios/:idFuncionario/vinculo` (Administrador)

### Catálogos e CRUDs

- `GET /catalogos/:nome`
- `GET /catalogos/tipos_comunicado`
- `GET /catalogos/tipos_evento`
- CRUD `/cursos`
- CRUD `/materias`
- CRUD `/turmas`
- CRUD `/salas`
- CRUD `/eventos`
- CRUD `/comunicados`
- CRUD `/grade-horaria`
- `PATCH /salas/:id/status`
- `POST /turmas/:id/codigo-acesso/renovar`

CRUD padrão: `GET`, `POST`, `GET /:id`, `PATCH /:id` e `DELETE /:id`, respeitando o controlador do recurso.

### Painel e bem-estar coletivo

- `GET /painel/home`
- `GET /bem-estar/panorama`
- `GET /bem-estar/turmas`

Os três endpoints apresentam objetos separados por módulo (`usuario`, `indicadores`, `visao_geral`, `eventos`, `dados_recentes`, `cobertura_indicadores`, `filtros_panorama`, `distribuicao_bem_estar`, `indicadores_detalhados`, `painel_filtros`, `detalhe_metrica` etc.). Não recebem nem expõem respostas individuais de estudantes.

Regra inicial configurável para sinalizar turma em atenção:
- alerta igual ou acima de `TURMA_ATENCAO_ALERTA_PERCENTUAL` (padrão 20%); ou
- soma de atenção + alerta igual ou acima de `TURMA_ATENCAO_COMBINADO_PERCENTUAL` (padrão 50%).

Essa é uma regra de produto configurável do Bloom, não um corte determinado pela LGPD ou por norma clínica.

### Acolhimento e feed

- `GET /denuncias`
- `GET /denuncias/:id`
- `PATCH /denuncias/:id/status`
- `GET /denuncias/:id/mensagens`
- `POST /denuncias/:id/mensagens`
- `GET /feed/comunicados/:id/interacoes`
- `POST /feed/comunicados/:id/interacoes/:idComentario/respostas`
- `GET /locais`
- `POST /locais` (Administrador)
- `PATCH /locais/:id` (Administrador)
- `DELETE /locais/:id` (Administrador)

### Redes de apoio e códigos de turma

- `POST /redes-apoio/proximas`
- CRUD `/redes-apoio`
- `POST /turmas/:id/codigo-acesso/renovar`: gera novo código por 15 minutos, reutilizável por vários estudantes.
- `POST /integracao/estudante/vinculos`: recebe somente `{ "codigo": "ABC234" }`; backend resolve automaticamente instituição, curso, turma e turno.

Os endpoints genéricos `/convites` foram removidos da API porque não consumiam o código nem criavam a matrícula. As tabelas `tbl_convite` e `tbl_status_convite` permanecem no schema apenas por compatibilidade com a coluna legada `tbl_matricula.id_convite`; não são usadas no novo vínculo do estudante.

## 7. Gateway privado da API de Estudante

Prefixo: `/v1/bloom/instituicao/integracao/estudante`

O gateway é montado **antes** da autenticação de usuário institucional. Cada chamada deve trazer:

- `X-Bloom-Integration-Key`: chave interna compartilhada.
- `X-Estudante-Id`: ID do estudante validado pela API de Autenticação e encaminhado pela API de Estudante.

O middleware valida o segredo em tempo constante e confirma que o estudante existe. Cada DAO limita a operação ao aluno do cabeçalho e às matrículas ativas.

### Rotas disponíveis

- Instituições e vínculo: `GET /instituicoes`, `GET /instituicoes/codigo/:codigo`, `POST /vinculos`, `DELETE /vinculos/:id`, `GET /instituicoes/:id/contexto`, `PATCH /instituicoes/:id/preferencias`.
- Acadêmico: `GET /cursos`, `GET /turmas`, `GET /grade-horaria`, `GET /aulas`, `GET /aulas/:id`.
- Eventos: `GET /eventos`, `GET /eventos/:id`, `POST /eventos/:id/participacao`, `DELETE /eventos/:id/participacao`.
- Feed: `GET /feed`, `GET /feed/publicacoes/:id`, `POST /feed/publicacoes/:id/visualizacao`, `GET /feed/publicacoes/:id/interacoes`, `POST/DELETE /feed/publicacoes/:id/curtida`, `POST /feed/publicacoes/:id/comentarios`, `POST /feed/publicacoes/:id/perguntas`, `GET /feed/publicacoes/:id/minhas-perguntas`, `POST/DELETE /feed/comentarios/:id/curtida`, `POST /feed/comentarios/:id/respostas`, `DELETE /feed/comentarios/:id`.
- Redes de apoio: `GET /redes-apoio`, `GET /redes-apoio/:id`, `POST /redes-apoio/:id/avaliacoes`, `GET /redes-apoio/:id/minha-avaliacao`.
- Denúncias: `GET /denuncias/catalogos`, `POST /denuncias` (multipart), `GET /denuncias`, `GET /denuncias/:id`, `PATCH /denuncias/:id/identificar`, `PATCH /denuncias/:id/encerrar`, `GET/POST /denuncias/:id/mensagens`.

O identificador do estudante nunca é aceito pelo body ou query para escolher outra pessoa. O middleware extrai a identidade do cabeçalho confiável de serviço e os DAOs validam cada matrícula.

## 8. Indicadores coletivos e privacidade

A API de Instituição consulta exclusivamente:

`GET /v1/bloom/estudante/integracao-instituicao/indicadores/turmas/:idTurma?inicio=AAAA-MM-DD&fim=AAAA-MM-DD`

A API de Estudante suprime os indicadores quando a amostra ou a turma não alcança o mínimo configurado (padrão 10). Nesse caso, a Instituição recebe apenas o estado de supressão, sem valores ou identificadores de estudantes. A API armazena snapshots somente quando a API de Estudante informa amostra suficiente.

A métrica `qualidade_sono` apresentada no painel é comportamental: acessos ao aplicativo entre 22h e antes das 6h. O fator autorrelatado “Qualidade do sono” recebido em avaliação não é confundido com essa métrica; o endpoint de Estudante o identifica separadamente como `qualidade_sono_autorrelatada`.

Para redes de apoio, os campos `foto_thumb_url` e `banner_url` permanecem `null` quando a base contém apenas referências `id_midia_thumb`/`id_midia_banner` sem URL pública. O gateway retorna também os IDs das mídias; não expõe mídia privada do Azure sem autorização. As imagens do feed podem ser exibidas quando o comunicado possui `url_banner` ou `url_imagem` acessível ao estudante.

A API de Instituição não acessa diário, humor, texto de avaliação ou histórico individual de uso. Indicadores são coletivos, contextualizados por turma e período, e não devem ser interpretados como diagnóstico de saúde mental.

## 9. Formato dos retornos JSON

Todas as respostas utilizam o envelope Bloom:

```json
{
  "api_description": "API para gerenciar os recursos institucionais do Bloom",
  "development": "Equipe Bloom - SENAI",
  "version": "4.0.0",
  "status": true,
  "status_code": 200,
  "data_hora_requisicao": "2026-11-19T12:00:00.000Z",
  "message": "Requisicao realizada com sucesso.",
  "response": {
    "usuario": {
      "id_usuario": 7,
      "nome": "Administrador Bloom",
      "email": "administrador@exemplo.com",
      "tipo_perfil": "Administrador",
      "id_cargo": 1,
      "cargo": "Coordenador",
      "administrador_principal": true
    },
    "instituicao": {
      "id_instituicao": 3,
      "nome": "Instituto Bloom",
      "segmentos": []
    },
    "permissoes": {
      "podeGerenciarRecursos": true,
      "podeCadastrarFuncionario": true
    },
    "eventos": [],
    "turmas": []
  }
}
```

Os módulos ficam separados dentro de `response`. Uma tela que precisa de instituição, eventos e turma recebe `instituicao`, `eventos` e `turmas` como propriedades independentes; não existe um único array achatado com todos os dados.

## 10. Contrato de respostas

Toda resposta JSON bem-sucedida de rota privada inclui o objeto seguro `usuario` (com cargo real do vínculo), os dados completos da `instituicao` selecionada, as `permissoes` efetivas do contexto e o recurso/resultado específico da operação. A estrutura, as exceções públicas/integração e exemplos estão descritos em `docs/CONTRATO_RESPOSTAS_V3_2.md`.

## 11. Testes e validação

Consulte `docs/RELATORIO_AUDITORIA_V3_2.md` para o relatório consolidado das rotas, integrações, respostas cadastrais e verificações.

- `npm run check` verifica a sintaxe dos arquivos JavaScript.
- `npm test` executa a suíte automatizada.
- `docs/RELATORIO_REVISAO_V3_1.md` é um relatório histórico da revisão anterior; os testes atuais estão na suíte `tests/`.
- A especificação OpenAPI atualizada está em `docs/openapi.yaml`; os contratos das mudanças V4 e a migração estão em `docs/IMPLEMENTACAO_V4.md`. O teste de integração real depende do MySQL final, da API de Autenticação, da API de Estudante e do Azure/Azurite configurados no `.env`.

A V4 adiciona a dependência `qrcode`. O ZIP inclui `package.json` e não inclui `node_modules` ou lockfile desatualizado; execute `npm install` após extrair para resolver as dependências e gerar um novo `package-lock.json` compatível.

## 12. Observações de implantação

- Use HTTPS entre serviços em produção e restrinja a rede que pode acessar os gateways privados.
- Armazene segredos em variável segura/secret manager.
- Configure `CORS_ORIGINS` com domínios explícitos; não use `*` em produção.
- Garanta backup e política de retenção do banco e do container de evidências.
- Monitore `/health/ready`; o endpoint valida MySQL e configurações obrigatórias, não substitui um teste funcional completo de todas as dependências externas.
- Revise o tratamento de dados pessoais/sensíveis e a política institucional antes de operar com estudantes reais.
"# bloom-api-institution" 


---

# Versão 4.0.0 — novas funcionalidades

A V4 preserva as rotas e os módulos existentes da V3.2 e adiciona: gerenciamento institucional de interações do feed (reporte à moderação e exclusão lógica), vínculo opcional de comunicado a um evento da mesma instituição, custo gratuito/pago dos eventos, integração Pix do Mercado Pago, confirmação por webhook, fila persistente de reembolsos e QR Code dos códigos de acesso das turmas.

Consulte [`docs/IMPLEMENTACAO_V4.md`](docs/IMPLEMENTACAO_V4.md) para a migração obrigatória, contratos das rotas novas, variáveis de ambiente e integração com a API de Estudante. O arquivo `.env.example` contém somente nomes de variáveis e placeholders; nunca compartilhe credenciais reais.

A migração `database/migrations/20261126_v4_instituicao.sql` é mantida para atualização incremental de uma base V3.2 anterior. **Não execute essa migração depois de aplicar os sete scripts consolidados V4**, pois as tabelas e triggers correspondentes já estão incluídas neles.

Para instalar as dependências V4, execute `npm install`; a V4 adiciona `qrcode` para gerar as imagens dos códigos de turma. Em seguida, execute `npm run check` e `npm test`.

**Atenção ao Mercado Pago:** a conta vendedora associada ao Access Token recebe os pagamentos de todos os eventos pagos. Não ative credenciais de produção sem autorização formal e definição de quem é o titular e responsável pelos valores.
"# api-estudante-bloom-v4" 
"# api-instituicao-bloom-v4" 

-- ============================================================================
-- BLOOM | VIEWS CONSOLIDADAS - AUTENTICACAO + ESTUDANTE + INSTITUICAO + CHATBOT
-- Banco: db_senai_bloom | Compatibilidade pretendida: MySQL 8.0.16+
-- ============================================================================

USE db_senai_bloom;

CREATE OR REPLACE VIEW vw_autenticacao_login AS
SELECT
    credencial.id AS id_credencial,
    usuario.id AS id_usuario,
    usuario.email,
    usuario.status_conta,
    usuario.id_tipo_perfil,
    perfil.nome AS nome_perfil,
    credencial.senha_hash,
    credencial.id_provedor_externo,
    credencial.id_tipo_login,
    tipo_login.tipo AS tipo_login,
    credencial.criado_em
FROM tbl_credencial AS credencial
INNER JOIN tbl_usuario AS usuario
    ON usuario.id = credencial.id_usuario
INNER JOIN tbl_tipo_perfil AS perfil
    ON perfil.id = usuario.id_tipo_perfil
INNER JOIN tbl_tipo_login AS tipo_login
    ON tipo_login.id = credencial.id_tipo_login;

CREATE OR REPLACE VIEW vw_me_aluno AS
SELECT
    usuario.id AS id_usuario,
    usuario.nome AS nome_usuario,
    usuario.email,
    usuario.id_tipo_perfil,
    perfil.nome AS nome_perfil,
    aluno.id AS id_aluno,
    aluno.foto_de_perfil AS foto_aluno,
    aluno.id_midia_foto,
    aluno.apelido,
    titulo.nome AS titulo_aluno
FROM tbl_usuario AS usuario
INNER JOIN tbl_tipo_perfil AS perfil
    ON perfil.id = usuario.id_tipo_perfil
INNER JOIN tbl_aluno AS aluno
    ON aluno.id_usuario = usuario.id
LEFT JOIN tbl_titulo AS titulo
    ON titulo.id = aluno.id_titulo_atual;

CREATE OR REPLACE VIEW vw_me_funcionario AS
SELECT
    usuario.id AS id_usuario,
    usuario.nome AS nome_usuario,
    usuario.email,
    usuario.id_tipo_perfil,
    perfil.nome AS nome_perfil,
    funcionario.id AS id_funcionario,
    funcionario.url_foto AS foto_funcionario,
    funcionario.id_midia_foto,
    funcionario.id_cargo,
    cargo.nome AS cargo_funcionario
FROM tbl_usuario AS usuario
INNER JOIN tbl_tipo_perfil AS perfil
    ON perfil.id = usuario.id_tipo_perfil
INNER JOIN tbl_funcionario AS funcionario
    ON funcionario.id_usuario = usuario.id
INNER JOIN tbl_cargo AS cargo
    ON cargo.id = funcionario.id_cargo;

CREATE OR REPLACE VIEW vw_perfil_estudante AS
SELECT
    aluno.id AS id_aluno,
    usuario.id AS id_usuario,
    usuario.nome AS nome_usuario,
    usuario.email,
    usuario.data_de_cadastro,
    usuario.status_conta,
    usuario.id_tipo_perfil,
    aluno.foto_de_perfil,
    aluno.url_banner,
    aluno.id_midia_foto,
    aluno.id_midia_banner,
    aluno.apelido,
    aluno.sequencia_atual_login,
    aluno.melhor_sequencia_login,
    aluno.nome_capivara,
    aluno.telefone,
    aluno.total_de_registros,
    aluno.biografia,
    aluno.ultimo_login,
    aluno.ultimo_acesso_em,
    aluno.id_titulo_atual,
    titulo.nome AS titulo_atual,
    titulo.url_icone AS icone_titulo
FROM tbl_aluno AS aluno
INNER JOIN tbl_usuario AS usuario
    ON usuario.id = aluno.id_usuario
LEFT JOIN tbl_titulo AS titulo
    ON titulo.id = aluno.id_titulo_atual;

CREATE OR REPLACE VIEW vw_diarios_estudante AS
SELECT
    diario.id AS id_diario,
    diario.id_aluno,
    diario.data_hora_registro,
    diario.relato_do_dia,
    diario.audio_url,
    diario.id_midia_audio,
    diario.id_humor,
    humor.nome AS humor,
    humor.codigo AS codigo_humor,
    humor.categoria_analitica,
    humor.icone_url AS icone_humor,
    diario.marca_pagina,
    diario.nome_marca_pagina,
    diario.cor_marca_pagina,
    diario.id_instituicao,
    instituicao.nome AS nome_instituicao
FROM tbl_diario AS diario
INNER JOIN tbl_humor AS humor
    ON humor.id = diario.id_humor
LEFT JOIN tbl_instituicao AS instituicao
    ON instituicao.id = diario.id_instituicao;

CREATE OR REPLACE VIEW vw_fotos_diario_estudante AS
SELECT
    diario.id_aluno,
    diario.id AS id_diario,
    foto_diario.id AS id_relacionamento_foto,
    foto.id AS id_foto,
    foto.url_foto,
    foto.id_midia
FROM tbl_foto_diario AS foto_diario
INNER JOIN tbl_diario AS diario
    ON diario.id = foto_diario.id_diario
INNER JOIN tbl_foto AS foto
    ON foto.id = foto_diario.id_foto;

CREATE OR REPLACE VIEW vw_fatores_impacto_diario_estudante AS
SELECT
    diario.id_aluno,
    diario.id AS id_diario,
    diario_fator.id AS id_relacionamento_fator,
    fator.id AS id_fator_impacto,
    fator.nome AS fator_impacto
FROM tbl_diario_fator_impacto AS diario_fator
INNER JOIN tbl_diario AS diario
    ON diario_fator.id_diario = diario.id
INNER JOIN tbl_fator_impacto AS fator
    ON diario_fator.id_fator_impacto = fator.id;

CREATE OR REPLACE VIEW vw_compromissos_estudante AS
SELECT
    compromisso.id AS id_compromisso,
    compromisso.id_aluno,
    compromisso.titulo,
    compromisso.data_e_hora,
    compromisso.descricao,
    compromisso.expectativa,
    compromisso.experiencia,
    compromisso.concluido_em,
    compromisso.icone_url,
    compromisso.id_humor_antes,
    humor_antes.nome AS humor_antes,
    compromisso.id_humor_depois,
    humor_depois.nome AS humor_depois,
    COALESCE(etapas.total_etapas, 0) AS total_etapas,
    COALESCE(etapas.etapas_concluidas, 0) AS etapas_concluidas
FROM tbl_compromisso AS compromisso
LEFT JOIN tbl_humor AS humor_antes
    ON compromisso.id_humor_antes = humor_antes.id
LEFT JOIN tbl_humor AS humor_depois
    ON compromisso.id_humor_depois = humor_depois.id
LEFT JOIN (
    SELECT
        id_compromisso,
        COUNT(*) AS total_etapas,
        SUM(CASE WHEN concluida = 1 THEN 1 ELSE 0 END) AS etapas_concluidas
    FROM tbl_etapa_tarefa
    GROUP BY id_compromisso
) AS etapas
    ON compromisso.id = etapas.id_compromisso;

CREATE OR REPLACE VIEW vw_etapas_compromisso_estudante AS
SELECT
    compromisso.id_aluno,
    compromisso.id AS id_compromisso,
    etapa.id AS id_etapa,
    etapa.concluida,
    etapa.data_conclusao
FROM tbl_etapa_tarefa AS etapa
INNER JOIN tbl_compromisso AS compromisso
    ON etapa.id_compromisso = compromisso.id;

CREATE OR REPLACE VIEW vw_tarefas_pomodoro_estudante AS
SELECT
    tarefa.id AS id_tarefa,
    tarefa.id_aluno,
    tarefa.nome,
    tarefa.ciclos_totais,
    tarefa.ciclos_concluidos,
    tarefa.id_status_tarefa,
    status_tarefa.nome AS status_tarefa
FROM tbl_tarefa AS tarefa
INNER JOIN tbl_status_tarefa AS status_tarefa
    ON tarefa.id_status_tarefa = status_tarefa.id;

CREATE OR REPLACE VIEW vw_configuracoes_pomodoro AS
SELECT
    pomodoro.id AS id_pomodoro,
    pomodoro.tempo_de_estudo,
    pomodoro.pausa_curta,
    pomodoro.pausa_longa,
    pomodoro.ciclos_totais
FROM tbl_pomodoro AS pomodoro;

CREATE OR REPLACE VIEW vw_pomodoro_tarefas_estudante AS
SELECT
    tarefa.id_aluno,
    tarefa.id AS id_tarefa,
    pomodoro_tarefa.id AS id_pomodoro_tarefa,
    pomodoro.id AS id_pomodoro,
    pomodoro.tempo_de_estudo,
    pomodoro.pausa_curta,
    pomodoro.pausa_longa,
    pomodoro.ciclos_totais AS ciclos_configurados
FROM tbl_pomodoro_tarefa AS pomodoro_tarefa
INNER JOIN tbl_tarefa AS tarefa
    ON pomodoro_tarefa.id_tarefa = tarefa.id
INNER JOIN tbl_pomodoro AS pomodoro
    ON pomodoro_tarefa.id_pomodoro = pomodoro.id;

CREATE OR REPLACE VIEW vw_anotacoes_estudante AS
SELECT
    anotacao.id AS id_anotacao,
    anotacao.id_aluno,
    anotacao.titulo,
    anotacao.url_foto_capa,
    anotacao.texto_conteudo,
    anotacao.ultima_atualizacao,
    categoria.id AS id_categoria_anotacao,
    categoria.nome AS categoria_anotacao,
    categoria.descricao AS descricao_categoria,
    categoria.url_foto_capa AS foto_capa_categoria
FROM tbl_anotacao AS anotacao
INNER JOIN tbl_categoria_anotacao AS categoria
    ON anotacao.id_categoria_anotacao = categoria.id;

CREATE OR REPLACE VIEW vw_exercicios_estudante AS
SELECT
    exercicio.id AS id_exercicio,
    exercicio.nome,
    exercicio.descricao,
    exercicio.icone_url,
    exercicio.duracao_minutos,
    exercicio.url_imagem_fundo,
    COALESCE(etapas.total_etapas, 0) AS total_etapas
FROM tbl_exercicio AS exercicio
LEFT JOIN (
    SELECT
        id_exercicio,
        COUNT(*) AS total_etapas
    FROM tbl_etapa
    GROUP BY id_exercicio
) AS etapas
    ON exercicio.id = etapas.id_exercicio;

CREATE OR REPLACE VIEW vw_etapas_exercicio AS
SELECT
    etapa.id AS id_etapa,
    etapa.id_exercicio,
    exercicio.nome AS nome_exercicio,
    etapa.ordem,
    etapa.titulo,
    etapa.instrucao,
    etapa.dica,
    etapa.midia_url
FROM tbl_etapa AS etapa
INNER JOIN tbl_exercicio AS exercicio
    ON etapa.id_exercicio = exercicio.id;

CREATE OR REPLACE VIEW vw_exercicios_realizados_estudante AS
SELECT
    aluno_exercicio.id AS id_realizacao,
    aluno_exercicio.id_aluno,
    aluno_exercicio.id_exercicio,
    aluno_exercicio.data_hora,
    exercicio.nome AS nome_exercicio,
    exercicio.duracao_minutos,
    exercicio.icone_url
FROM tbl_aluno_exercicio AS aluno_exercicio
INNER JOIN tbl_exercicio AS exercicio
    ON aluno_exercicio.id_exercicio = exercicio.id;

CREATE OR REPLACE VIEW vw_catalogo_conquistas_estudante AS
SELECT
    conquista.id AS id_conquista,
    conquista.nome,
    conquista.descricao,
    conquista.icone_url,
    conquista.id_tipo_conquista,
    tipo_conquista.nome AS tipo_conquista
FROM tbl_conquista AS conquista
INNER JOIN tbl_tipo_conquista AS tipo_conquista
    ON conquista.id_tipo_conquista = tipo_conquista.id;

CREATE OR REPLACE VIEW vw_progresso_conquistas_estudante AS
SELECT
    aluno_conquista.id AS id_aluno_conquista,
    aluno_conquista.id_aluno,
    aluno_conquista.id_conquista,
    conquista.nome AS nome_conquista,
    conquista.descricao,
    conquista.icone_url,
    tipo_conquista.nome AS tipo_conquista,
    aluno_conquista.marco_de_progresso,
    aluno_conquista.data_conclusao
FROM tbl_aluno_conquista AS aluno_conquista
INNER JOIN tbl_conquista AS conquista
    ON aluno_conquista.id_conquista = conquista.id
INNER JOIN tbl_tipo_conquista AS tipo_conquista
    ON conquista.id_tipo_conquista = tipo_conquista.id;

CREATE OR REPLACE VIEW vw_catalogo_capivara_estudante AS
SELECT
    peca.id AS id_peca_capivara,
    peca.nome AS nome_peca,
    peca.imagem_url,
    peca.id_categoria_peca,
    categoria.nome AS categoria_peca,
    peca.id_conjunto_capivara,
    conjunto.nome AS nome_conjunto,
    conjunto.imagem_url AS imagem_conjunto,
    conjunto.id_conquista,
    conquista.nome AS conquista_desbloqueio
FROM tbl_peca_capivara AS peca
INNER JOIN tbl_categoria_peca AS categoria
    ON peca.id_categoria_peca = categoria.id
LEFT JOIN tbl_conjunto_capivara AS conjunto
    ON peca.id_conjunto_capivara = conjunto.id
LEFT JOIN tbl_conquista AS conquista
    ON conjunto.id_conquista = conquista.id;

CREATE OR REPLACE VIEW vw_pecas_capivara_equipadas_estudante AS
SELECT
    equipada.id AS id_peca_equipada,
    equipada.id_aluno,
    equipada.id_peca_capivara,
    peca.nome AS nome_peca,
    peca.imagem_url,
    equipada.id_categoria_peca,
    categoria.nome AS categoria_equipada,
    peca.id_categoria_peca AS id_categoria_cadastrada
FROM tbl_aluno_peca_equipada AS equipada
INNER JOIN tbl_peca_capivara AS peca
    ON equipada.id_peca_capivara = peca.id
INNER JOIN tbl_categoria_peca AS categoria
    ON equipada.id_categoria_peca = categoria.id;

CREATE OR REPLACE VIEW vw_notificacoes_estudante AS
SELECT
    notificacao.id AS id_notificacao,
    notificacao.id_aluno,
    notificacao.id_usuario,
    notificacao.id_instituicao,
    notificacao.titulo,
    notificacao.mensagem,
    notificacao.imagem_url,
    notificacao.id_midia,
    notificacao.lida,
    notificacao.lida_em,
    notificacao.data_hora,
    notificacao.tipo,
    notificacao.referencia_tipo,
    notificacao.referencia_id,
    notificacao.id_comunicado
FROM tbl_notificacao AS notificacao;

CREATE OR REPLACE VIEW vw_preferencias_estudante AS
SELECT
    preferencia.id AS id_preferencia,
    preferencia.id_aluno,
    preferencia.receber_notificacoes,
    preferencia.som_notificacao,
    preferencia.notif_conquistas,
    preferencia.notif_titulos,
    preferencia.notif_skins,
    preferencia.notif_tarefas,
    preferencia.notif_avaliacao_dia,
    preferencia.notif_exercicios,
    preferencia.notif_pomodoro,
    preferencia.notif_comunicados,
    preferencia.notif_eventos,
    preferencia.horario_silencio_ativo,
    preferencia.horario_silencio_inicio,
    preferencia.horario_silencio_fim,
    preferencia.musica_ao_entrar,
    preferencia.efeitos_sonoros,
    preferencia.volume_musica,
    preferencia.volume_sons
FROM tbl_preferencia_aluno AS preferencia;

CREATE OR REPLACE VIEW vw_gamificacao_estudante AS
SELECT
    gamificacao.id AS id_gamificacao,
    gamificacao.id_aluno,
    gamificacao.xp_total,
    gamificacao.nivel,
    gamificacao.atualizado_em
FROM tbl_gamificacao_aluno AS gamificacao;

CREATE OR REPLACE VIEW vw_historico_xp_estudante AS
SELECT
    historico.id AS id_historico_xp,
    historico.id_aluno,
    historico.codigo_acao,
    historico.quantidade,
    historico.chave_idempotencia,
    historico.data_hora
FROM tbl_historico_xp AS historico;

CREATE OR REPLACE VIEW vw_inventario_capivara_estudante AS
SELECT
    inventario.id AS id_item_inventario,
    inventario.id_aluno,
    inventario.id_peca_capivara,
    inventario.data_desbloqueio,
    peca.nome AS nome_peca,
    peca.imagem_url,
    peca.id_categoria_peca,
    categoria.nome AS categoria_peca,
    peca.id_conjunto_capivara,
    conjunto.nome AS nome_conjunto
FROM tbl_aluno_peca_desbloqueada AS inventario
INNER JOIN tbl_peca_capivara AS peca
    ON inventario.id_peca_capivara = peca.id
INNER JOIN tbl_categoria_peca AS categoria
    ON peca.id_categoria_peca = categoria.id
LEFT JOIN tbl_conjunto_capivara AS conjunto
    ON peca.id_conjunto_capivara = conjunto.id;

CREATE OR REPLACE VIEW vw_musicas_estudante AS
SELECT
    musica.id AS id_musica,
    musica.id_aluno AS id_aluno_catalogo_legado,
    musica.provedor,
    musica.id_jamendo,
    musica.capa,
    musica.id_midia_capa,
    musica.titulo,
    musica.artista,
    musica.album,
    musica.referencia_audio,
    musica.duracao_segundos,
    musica.url_pagina_original,
    musica.licenca_url,
    musica.licencas,
    musica.download_permitido,
    musica.id_categoria_musica,
    categoria.nome AS categoria_musica,
    COALESCE(favoritos.total_favoritos, 0) AS total_favoritos
FROM tbl_musica AS musica
INNER JOIN tbl_categoria_musica AS categoria
    ON categoria.id = musica.id_categoria_musica
LEFT JOIN (
    SELECT id_musica, COUNT(*) AS total_favoritos
    FROM tbl_aluno_musica_favorita
    GROUP BY id_musica
) AS favoritos
    ON favoritos.id_musica = musica.id;

CREATE OR REPLACE VIEW vw_musicas_favoritas_estudante AS
SELECT
    favorita.id AS id_favorito,
    favorita.id_aluno,
    musica.id AS id_musica,
    musica.provedor,
    musica.id_jamendo,
    musica.capa,
    musica.id_midia_capa,
    musica.titulo,
    musica.artista,
    musica.album,
    musica.referencia_audio,
    musica.duracao_segundos,
    musica.url_pagina_original,
    musica.licenca_url,
    musica.licencas,
    musica.download_permitido,
    COALESCE(favorita.id_categoria_musica, musica.id_categoria_musica) AS id_categoria_musica,
    categoria.nome AS categoria_musica,
    favorita.criado_em,
    1 AS favorita
FROM tbl_aluno_musica_favorita AS favorita
INNER JOIN tbl_musica AS musica
    ON musica.id = favorita.id_musica
INNER JOIN tbl_categoria_musica AS categoria
    ON categoria.id = COALESCE(favorita.id_categoria_musica, musica.id_categoria_musica);


-- ============================================================================
-- BLOOM | VIEWS DA API DE INSTITUICAO
-- Banco: db_senai_bloom | MySQL 8.0+
-- Fonte estrutural: db_Bloom_Creates_Completo_V2.sql
--
-- ESCOPO:
-- - Views somente para recursos administrados pela instituicao.
-- - Nao consulta dados individuais ou agregados de estudantes.
-- - As Views de feed, perguntas e chat abaixo sao recursos condicionados a
--   vinculo institucional e devem permanecer protegidas por autorizacao.
-- - Nao inclui dados individuais de diario, humor, avaliacao ou gamificacao.
-- - Nao consulta tbl_usuario/tbl_credencial: identidade e autenticacao sao
--   responsabilidade exclusiva da API de Autenticacao.
-- - tbl_funcionario.id_usuario e exposto apenas como identificador de ligacao
--   para a API de Autenticacao enriquecer os dados do funcionario.
--
-- SEGURANCA:
-- As Views nao substituem autorizacao multi-instituicao. A API/DAO deve sempre
-- filtrar cada consulta pelo id_instituicao obtido do funcionario autenticado
-- e validado pela associacao tbl_funcionario_instituicao.
-- Nao aceitar id_instituicao enviado pelo Front-end como fonte de autorizacao.
--
-- LOCALIDADES:
-- tbl_estado e tbl_cidade permanecem como espelho local dos codigos oficiais
-- do IBGE para satisfazer as FKs de tbl_endereco. A lista de estados e cidades
-- exibida nos dropdowns sera consultada na API do IBGE, nao mantida por CRUD.
-- ============================================================================

-- ============================================================================
-- 1. INSTITUICAO E ENDERECO
-- Uma linha por instituicao. Segmentos ficam em View separada (1:N).
-- ============================================================================
CREATE OR REPLACE VIEW vw_instituicao_detalhe AS
SELECT
    instituicao.id AS id_instituicao,
    instituicao.nome,
    instituicao.email,
    instituicao.telefone,
    instituicao.descricao,
    instituicao.logo,
    instituicao.foto_da_unidade,
    instituicao.site,
    endereco.id AS id_endereco,
    endereco.id_estado,
    estado.codigo_ibge AS codigo_ibge_estado,
    estado.nome AS estado,
    estado.sigla AS sigla_estado,
    endereco.id_cidade,
    cidade.codigo_ibge AS codigo_ibge_cidade,
    cidade.nome AS cidade
FROM tbl_instituicao AS instituicao
INNER JOIN tbl_endereco AS endereco
    ON endereco.id = instituicao.id_endereco
LEFT JOIN tbl_estado AS estado
    ON estado.id = endereco.id_estado
LEFT JOIN tbl_cidade AS cidade
    ON cidade.id = endereco.id_cidade;

-- Segmentos associados a cada instituicao.
CREATE OR REPLACE VIEW vw_instituicao_segmentos AS
SELECT
    instituicao_segmento.id AS id_instituicao_segmento,
    instituicao_segmento.id_instituicao,
    segmento.id AS id_segmento_educacional,
    segmento.segmento
FROM tbl_instituicao_segmento AS instituicao_segmento
INNER JOIN tbl_segmento_educacional AS segmento
    ON segmento.id = instituicao_segmento.id_segmento_educacional;

-- ============================================================================
-- 2. FUNCIONARIOS
-- Nao faz JOIN com tbl_usuario. Nome/e-mail e demais dados de identidade
-- devem ser obtidos pela integracao com a API de Autenticacao.
-- ============================================================================
CREATE OR REPLACE VIEW vw_funcionarios_instituicao AS
SELECT
    vinculo.id AS id_vinculo_funcionario,
    vinculo.id_instituicao,
    vinculo.ativo,
    vinculo.criado_em,
    vinculo.desativado_em,
    funcionario.id AS id_funcionario,
    funcionario.id_usuario,
    COALESCE(vinculo.id_cargo, funcionario.id_cargo) AS id_cargo,
    cargo.nome AS cargo,
    cargo.codigo AS codigo_cargo,
    funcionario.url_foto,
    funcionario.id_midia_foto
FROM tbl_funcionario_instituicao AS vinculo
INNER JOIN tbl_funcionario AS funcionario
    ON funcionario.id = vinculo.id_funcionario
LEFT JOIN tbl_cargo AS cargo
    ON cargo.id = COALESCE(vinculo.id_cargo, funcionario.id_cargo);

-- ============================================================================
-- 3. CURSOS, MATERIAS E TURMAS
-- ============================================================================
CREATE OR REPLACE VIEW vw_cursos_instituicao AS
SELECT
    curso.id AS id_curso,
    curso.id_instituicao,
    curso.nome AS curso,
    curso.descricao,
    curso.ativo,
    curso.id_tipo_curso,
    curso.id_midia_icone,
    tipo_curso.nome AS tipo_curso,
    tipo_curso.codigo AS codigo_tipo_curso
FROM tbl_curso AS curso
INNER JOIN tbl_tipo_curso AS tipo_curso
    ON tipo_curso.id = curso.id_tipo_curso;

CREATE OR REPLACE VIEW vw_materias_instituicao AS
SELECT
    materia.id AS id_materia,
    materia.sigla,
    materia.nome AS materia,
    materia.descricao,
    materia.ativa,
    materia.id_instituicao,
    materia.id_midia_icone,
    COALESCE(materia_curso.id_curso, materia.id_curso) AS id_curso,
    curso.nome AS curso,
    materia_curso.id AS id_materia_curso
FROM tbl_materia AS materia
LEFT JOIN tbl_materia_curso AS materia_curso
    ON materia_curso.id_materia = materia.id
LEFT JOIN tbl_curso AS curso
    ON curso.id = COALESCE(materia_curso.id_curso, materia.id_curso)
   AND curso.id_instituicao = materia.id_instituicao;

CREATE OR REPLACE VIEW vw_turmas_instituicao AS
SELECT
    turma.id AS id_turma,
    turma.nome AS turma,
    turma.descricao,
    turma.ativa,
    turma.horario_inicio_aulas,
    turma.horario_fim_aulas,
    turma.id_turno,
    turma.id_midia_icone,
    turno.nome AS turno,
    curso.id AS id_curso,
    curso.nome AS curso,
    curso.id_instituicao
FROM tbl_turma AS turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso
LEFT JOIN tbl_turno AS turno
    ON turno.id = turma.id_turno;

-- Intervalos vinculados a cada turma. Uma turma pode possuir varios intervalos.
CREATE OR REPLACE VIEW vw_intervalos_turma_instituicao AS
SELECT
    turma_intervalo.id AS id_turma_intervalo,
    turma.id AS id_turma,
    turma.nome AS turma,
    curso.id_instituicao,
    turma_intervalo.id_intervalo,
    COALESCE(turma_intervalo.horario_inicio, intervalo.horario_inicio) AS horario_inicio,
    COALESCE(turma_intervalo.horario_fim, intervalo.horario_fim) AS horario_fim,
    turma_intervalo.ordem
FROM tbl_turma_intervalo AS turma_intervalo
INNER JOIN tbl_turma AS turma
    ON turma.id = turma_intervalo.id_turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso
LEFT JOIN tbl_intervalo AS intervalo
    ON intervalo.id = turma_intervalo.id_intervalo;

-- ============================================================================
-- 4. SALAS E GRADE HORARIA
-- ============================================================================
CREATE OR REPLACE VIEW vw_salas_instituicao AS
SELECT
    sala.id AS id_sala,
    sala.id_instituicao,
    sala.nome AS sala,
    sala.capacidade,
    sala.descricao,
    sala.id_tipo_sala,
    tipo_sala.tipo AS tipo_sala,
    sala.url_imagem_icone,
    sala.id_midia_icone,
    midia_icone.nome_original AS nome_icone,
    midia_icone.mime_type AS mime_type_icone,
    midia_icone.tamanho_bytes AS tamanho_icone_bytes,
    midia_icone.visibilidade AS visibilidade_icone,
    midia_icone.estado AS estado_midia_icone,
    sala.ativa
FROM tbl_sala AS sala
INNER JOIN tbl_tipo_sala AS tipo_sala
    ON tipo_sala.id = sala.id_tipo_sala
LEFT JOIN tbl_midia AS midia_icone
    ON midia_icone.id = sala.id_midia_icone;

-- Uma linha por materia alocada em turma/sala e faixa de horario.
CREATE OR REPLACE VIEW vw_grade_horaria_turmas AS
SELECT
    materia_turma.id AS id_materia_turma,
    curso.id_instituicao,
    turma.id AS id_turma,
    turma.nome AS turma,
    curso.id AS id_curso,
    curso.nome AS curso,
    materia.id AS id_materia,
    materia.sigla AS sigla_materia,
    materia.nome AS materia,
    materia_turma.horario_inicio,
    materia_turma.horario_fim,
    materia_turma.ativo,
    sala.id AS id_sala,
    sala.nome AS sala
FROM tbl_materia_turma AS materia_turma
INNER JOIN tbl_materia AS materia
    ON materia.id = materia_turma.id_materia
INNER JOIN tbl_turma AS turma
    ON turma.id = materia_turma.id_turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso
   AND curso.id_instituicao = materia.id_instituicao
INNER JOIN tbl_sala AS sala
    ON sala.id = materia_turma.id_sala;

-- Dias da semana associados a cada item da grade. View separada evita
-- multiplicar as linhas da View principal da grade.
CREATE OR REPLACE VIEW vw_dias_grade_horaria_turmas AS
SELECT
    dia_materia.id AS id_dia_materia,
    curso.id_instituicao,
    turma.id AS id_turma,
    materia_turma.id AS id_materia_turma,
    dia_semana.id AS id_dia_semana,
    dia_semana.nome AS dia_semana
FROM tbl_dia_materia AS dia_materia
INNER JOIN tbl_dia_semana AS dia_semana
    ON dia_semana.id = dia_materia.id_dia_semana
INNER JOIN tbl_materia_turma AS materia_turma
    ON materia_turma.id = dia_materia.id_materia_turma
INNER JOIN tbl_turma AS turma
    ON turma.id = materia_turma.id_turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso;

-- ============================================================================
-- 5. TAREFAS INSTITUCIONAIS
-- Esta View expõe somente o catalogo de tarefas criado pela instituicao.
-- Nao inclui conclusoes ou historico dos estudantes.
-- ============================================================================
CREATE OR REPLACE VIEW vw_tarefas_diarias_instituicao AS
SELECT
    tarefa.id AS id_tarefa_diaria,
    tarefa.id_instituicao,
    tarefa.nome,
    tarefa.xp_recompensa
FROM tbl_tarefa_diaria AS tarefa;

-- ============================================================================
-- 6. EVENTOS E COMUNICADOS
-- ============================================================================
CREATE OR REPLACE VIEW vw_eventos_instituicao AS
SELECT
    evento.id AS id_evento,
    evento.id_instituicao,
    evento.nome,
    evento.descricao,
    evento.observacoes,
    evento.custo,
    evento.data_evento,
    evento.horario_inicio,
    evento.horario_fim,
    evento.local_do_evento,
    evento.recorrencia,
    evento.url_imagem,
    evento.id_midia_imagem,
    evento.status,
    evento.publicado_em,
    evento.criado_em,
    evento.id_usuario_autor,
    evento.id_tipo_evento,
    tipo_evento.nome AS tipo_evento,
    evento.id_sala,
    sala.nome AS sala,
    COALESCE(participacoes.total_participantes, 0) AS total_participantes,
    COALESCE(turmas.total_turmas, 0) AS total_turmas_destino
FROM tbl_evento AS evento
INNER JOIN tbl_tipo_evento AS tipo_evento
    ON tipo_evento.id = evento.id_tipo_evento
LEFT JOIN tbl_sala AS sala
    ON sala.id = evento.id_sala
LEFT JOIN (
    SELECT id_evento, COUNT(*) AS total_participantes
    FROM tbl_evento_participacao
    WHERE status IN ('inscrito', 'confirmado', 'presente')
    GROUP BY id_evento
) AS participacoes
    ON participacoes.id_evento = evento.id
LEFT JOIN (
    SELECT id_evento, COUNT(*) AS total_turmas
    FROM tbl_evento_turma
    GROUP BY id_evento
) AS turmas
    ON turmas.id_evento = evento.id;

-- Tags dos eventos em linhas separadas para evitar multiplicacao na View
-- principal de eventos.
CREATE OR REPLACE VIEW vw_tags_eventos_instituicao AS
SELECT
    tag_evento.id AS id_tag_evento,
    evento.id AS id_evento,
    evento.id_instituicao,
    tag.id AS id_tag,
    tag.nome AS tag
FROM tbl_tag_evento AS tag_evento
INNER JOIN tbl_evento AS evento
    ON evento.id = tag_evento.id_evento
INNER JOIN tbl_tag AS tag
    ON tag.id = tag_evento.id_tag;

-- Comunicado e dados institucionais do funcionario autor.
-- Nome/e-mail do funcionario devem ser complementados pela API de Autenticacao.
CREATE OR REPLACE VIEW vw_comunicados_instituicao AS
SELECT
    comunicado.id AS id_comunicado,
    comunicado.id_instituicao,
    comunicado.nome,
    comunicado.titulo,
    comunicado.subtitulo,
    comunicado.descricao,
    comunicado.observacoes,
    comunicado.url_banner,
    comunicado.tipo,
    comunicado.id_tipo_comunicado,
    tipo_comunicado.nome AS tipo_comunicado,
    comunicado.data_comunicado,
    comunicado.horario_inicio,
    comunicado.horario_fim,
    comunicado.recorrencia,
    comunicado.url_imagem,
    comunicado.id_midia_imagem,
    comunicado.conteudo,
    comunicado.status,
    comunicado.publicado_em,
    comunicado.criado_em,
    comunicado.permitir_perguntas_anonimas,
    comunicado.id_evento,
    evento.nome AS evento,
    comunicado.id_funcionario,
    funcionario.id_usuario AS id_usuario_funcionario,
    comunicado.id_usuario_autor,
    usuario.nome AS nome_autor,
    funcionario.url_foto AS foto_funcionario,
    COALESCE(leituras.total_leituras, 0) AS total_leituras
FROM tbl_comunicado AS comunicado
INNER JOIN tbl_tipo_comunicado AS tipo_comunicado
    ON tipo_comunicado.id = comunicado.id_tipo_comunicado
LEFT JOIN tbl_funcionario AS funcionario
    ON funcionario.id = comunicado.id_funcionario
LEFT JOIN tbl_usuario AS usuario
    ON usuario.id = COALESCE(comunicado.id_usuario_autor, funcionario.id_usuario)
LEFT JOIN tbl_evento AS evento
    ON evento.id = comunicado.id_evento
LEFT JOIN (
    SELECT id_comunicado, COUNT(*) AS total_leituras
    FROM tbl_comunicado_leitura
    GROUP BY id_comunicado
) AS leituras
    ON leituras.id_comunicado = comunicado.id;

-- ============================================================================
-- 7. REDES DE APOIO
-- A associacao tbl_instituicao_rede_apoio e a proprietaria da rede.
-- Uma rede possui apenas uma instituicao responsavel.
-- ============================================================================
CREATE OR REPLACE VIEW vw_catalogo_redes_apoio AS
SELECT
    rede.id AS id_rede_de_apoio,
    vinculo.id_instituicao,
    vinculo.id AS id_vinculo_instituicao,
    vinculo.ativa,
    rede.nome,
    rede.descricao,
    rede.telefone,
    rede.email,
    rede.latitude,
    rede.longitude,
    rede.osm_tipo,
    rede.osm_id,
    rede.fonte_dados,
    rede.url_site_ou_rede_social,
    rede.whatsapp_numero,
    rede.especialidade,
    rede.verificada,
    rede.verificada_em,
    rede.id_midia_thumb,
    rede.id_midia_banner,
    rede.endereco,
    rede.cep,
    rede.id_categoria_rede_apoio,
    categoria.nome AS categoria,
    COALESCE(avaliacoes.avaliacao_media, 0) AS avaliacao_media,
    COALESCE(avaliacoes.total_avaliacoes, 0) AS total_avaliacoes
FROM tbl_instituicao_rede_apoio AS vinculo
INNER JOIN tbl_rede_de_apoio AS rede
    ON rede.id = vinculo.id_rede_de_apoio
INNER JOIN tbl_categoria_rede_apoio AS categoria
    ON categoria.id = rede.id_categoria_rede_apoio
LEFT JOIN (
    SELECT
        id_rede_de_apoio,
        AVG(nota) AS avaliacao_media,
        COUNT(*) AS total_avaliacoes
    FROM tbl_avaliacao_rede_apoio
    WHERE status = 'publicada'
    GROUP BY id_rede_de_apoio
) AS avaliacoes
    ON avaliacoes.id_rede_de_apoio = rede.id;

CREATE OR REPLACE VIEW vw_redes_apoio_instituicao AS
SELECT
    vinculo.id AS id_instituicao_rede_apoio,
    vinculo.id_instituicao,
    vinculo.ativa,
    vinculo.criado_em,
    vinculo.criado_por,
    rede.id AS id_rede_de_apoio,
    rede.nome,
    rede.descricao,
    rede.telefone,
    rede.email,
    rede.latitude,
    rede.longitude,
    rede.osm_tipo,
    rede.osm_id,
    rede.fonte_dados,
    rede.url_site_ou_rede_social,
    rede.whatsapp_numero,
    rede.especialidade,
    rede.verificada,
    rede.verificada_em,
    rede.id_midia_thumb,
    rede.id_midia_banner,
    rede.endereco,
    rede.cep,
    rede.id_categoria_rede_apoio,
    categoria.nome AS categoria,
    COALESCE(avaliacoes.avaliacao_media, 0) AS avaliacao_media,
    COALESCE(avaliacoes.total_avaliacoes, 0) AS total_avaliacoes
FROM tbl_instituicao_rede_apoio AS vinculo
INNER JOIN tbl_rede_de_apoio AS rede
    ON rede.id = vinculo.id_rede_de_apoio
INNER JOIN tbl_categoria_rede_apoio AS categoria
    ON categoria.id = rede.id_categoria_rede_apoio
LEFT JOIN (
    SELECT
        id_rede_de_apoio,
        AVG(nota) AS avaliacao_media,
        COUNT(*) AS total_avaliacoes
    FROM tbl_avaliacao_rede_apoio
    WHERE status = 'publicada'
    GROUP BY id_rede_de_apoio
) AS avaliacoes
    ON avaliacoes.id_rede_de_apoio = rede.id;

-- ============================================================================
-- 8. RESUMO OPERACIONAL DA INSTITUICAO
-- Contadores exclusivamente institucionais. Nenhum dado de aluno/matricula.
-- Cada contador e calculado em subconsulta separada para evitar duplicidades
-- causadas por JOINs entre relacionamentos 1:N.
-- ============================================================================
CREATE OR REPLACE VIEW vw_resumo_operacional_instituicao AS
SELECT
    instituicao.id AS id_instituicao,
    instituicao.nome AS instituicao,
    (
        SELECT COUNT(*)
        FROM tbl_funcionario_instituicao AS vinculo
        WHERE vinculo.id_instituicao = instituicao.id
          AND vinculo.ativo = 1
    ) AS total_funcionarios,
    (
        SELECT COUNT(*)
        FROM tbl_curso AS curso
        WHERE curso.id_instituicao = instituicao.id
          AND curso.ativo = 1
    ) AS total_cursos,
    (
        SELECT COUNT(*)
        FROM tbl_materia AS materia
        WHERE materia.id_instituicao = instituicao.id
          AND materia.ativa = 1
    ) AS total_materias,
    (
        SELECT COUNT(*)
        FROM tbl_turma AS turma
        INNER JOIN tbl_curso AS curso
            ON curso.id = turma.id_curso
        WHERE curso.id_instituicao = instituicao.id
          AND turma.ativa = 1
    ) AS total_turmas,
    (
        SELECT COUNT(*)
        FROM tbl_sala AS sala
        WHERE sala.id_instituicao = instituicao.id
          AND sala.ativa = 1
    ) AS total_salas,
    (
        SELECT COUNT(*)
        FROM tbl_evento AS evento
        WHERE evento.id_instituicao = instituicao.id
          AND evento.status IN ('publicado', 'concluido')
    ) AS total_eventos,
    (
        SELECT COUNT(*)
        FROM tbl_comunicado AS comunicado
        WHERE comunicado.id_instituicao = instituicao.id
          AND comunicado.status = 'publicado'
    ) AS total_comunicados,
    (
        SELECT COUNT(*)
        FROM tbl_tarefa_diaria AS tarefa
        WHERE tarefa.id_instituicao = instituicao.id
    ) AS total_tarefas_diarias,
    (
        SELECT COUNT(*)
        FROM tbl_instituicao_rede_apoio AS vinculo_rede
        WHERE vinculo_rede.id_instituicao = instituicao.id
          AND vinculo_rede.ativa = 1
    ) AS total_redes_apoio,
    (
        SELECT COUNT(DISTINCT matricula.id_aluno)
        FROM tbl_matricula AS matricula
        WHERE matricula.id_instituicao = instituicao.id
          AND matricula.ativa = 1
    ) AS total_alunos,
    (
        SELECT COUNT(*)
        FROM tbl_avaliacao_materia AS avaliacao
        INNER JOIN tbl_materia_aluno AS materia_aluno
            ON materia_aluno.id = avaliacao.id_materia_aluno
        WHERE EXISTS (
            SELECT 1
            FROM tbl_matricula AS matricula
            WHERE matricula.id_instituicao = instituicao.id
              AND matricula.id_aluno = materia_aluno.id_aluno
              AND matricula.ativa = 1
              AND (avaliacao.id_matricula IS NULL OR avaliacao.id_matricula = matricula.id)
        )
    ) AS avaliacoes_realizadas,
    (
        SELECT COUNT(*)
        FROM tbl_evento AS evento
        WHERE evento.id_instituicao = instituicao.id
          AND evento.status IN ('publicado', 'concluido')
          AND evento.data_evento >= DATE_FORMAT(CURRENT_DATE(), '%Y-%m-01')
          AND evento.data_evento < DATE_ADD(DATE_FORMAT(CURRENT_DATE(), '%Y-%m-01'), INTERVAL 1 MONTH)
    ) AS eventos_mes_atual,
    (
        SELECT COUNT(*)
        FROM tbl_chat_anonimo AS chat
        INNER JOIN tbl_denuncia AS denuncia
            ON denuncia.id = chat.id_denuncia
        INNER JOIN tbl_mensagem_chat AS mensagem
            ON mensagem.id_chat_anonimo = chat.id
        WHERE denuncia.id_instituicao = instituicao.id
          AND chat.status_sala = 'aberta'
          AND COALESCE(mensagem.remetente_tipo,
              CASE WHEN mensagem.enviada_pela_instituicao = 1 THEN 'instituicao' ELSE 'estudante' END
          ) = 'estudante'
          AND NOT EXISTS (
              SELECT 1
              FROM tbl_mensagem_chat AS mensagem_nova
              WHERE mensagem_nova.id_chat_anonimo = mensagem.id_chat_anonimo
                AND (
                    mensagem_nova.data_hora > mensagem.data_hora
                    OR (mensagem_nova.data_hora = mensagem.data_hora AND mensagem_nova.id > mensagem.id)
                )
          )
    ) AS mensagens_pendentes
FROM tbl_instituicao AS instituicao;


-- ============================================================================
-- 4. LOCALIDADES IBGE
-- As listas do dropdown sao consultadas no IBGE. Estas Views expõem somente
-- localidades sincronizadas no espelho local para relacionamentos de FK.
-- ============================================================================
CREATE OR REPLACE VIEW vw_estados_ibge AS
SELECT id AS id_estado, codigo_ibge, nome, sigla
FROM tbl_estado;

CREATE OR REPLACE VIEW vw_cidades_ibge AS
SELECT
    cidade.id AS id_cidade,
    cidade.codigo_ibge,
    cidade.nome AS cidade,
    cidade.id_estado,
    estado.codigo_ibge AS codigo_ibge_estado,
    estado.nome AS estado,
    estado.sigla AS sigla_estado
FROM tbl_cidade AS cidade
INNER JOIN tbl_estado AS estado
    ON estado.id = cidade.id_estado;

-- ============================================================================
-- 5. FEED, COMENTARIOS, RESPOSTAS E PERGUNTAS ANONIMAS
-- Recursos dependentes de vinculo institucional. Nao expor id_usuario em
-- perguntas anonimas. A API deve verificar matricula ativa para interacoes.
-- ============================================================================
CREATE OR REPLACE VIEW vw_metricas_feed_comunicados AS
SELECT
    comunicado.id AS id_comunicado,
    comunicado.id_instituicao,
    comunicado.permitir_perguntas_anonimas,
    COALESCE(curtidas.total_curtidas, 0) AS total_curtidas,
    COALESCE(comentarios.total_comentarios, 0) AS total_comentarios,
    COALESCE(perguntas.total_perguntas_anonimas, 0) AS total_perguntas_anonimas,
    COALESCE(leituras.total_leituras, 0) AS total_leituras
FROM tbl_comunicado AS comunicado
LEFT JOIN (
    SELECT id_comunicado, COUNT(*) AS total_curtidas
    FROM tbl_comunicado_curtida
    GROUP BY id_comunicado
) AS curtidas
    ON curtidas.id_comunicado = comunicado.id
LEFT JOIN (
    SELECT id_comunicado, COUNT(*) AS total_comentarios
    FROM tbl_comentario
    WHERE removido_em IS NULL AND status <> 'removida'
    GROUP BY id_comunicado
) AS comentarios
    ON comentarios.id_comunicado = comunicado.id
LEFT JOIN (
    SELECT id_comunicado, COUNT(*) AS total_perguntas_anonimas
    FROM tbl_comentario
    WHERE tipo_interacao = 'PERGUNTA'
      AND anonimo = 1
      AND id_comentario_pai IS NULL
      AND removido_em IS NULL
      AND status <> 'removida'
    GROUP BY id_comunicado
) AS perguntas
    ON perguntas.id_comunicado = comunicado.id
LEFT JOIN (
    SELECT id_comunicado, COUNT(*) AS total_leituras
    FROM tbl_comunicado_leitura
    GROUP BY id_comunicado
) AS leituras
    ON leituras.id_comunicado = comunicado.id;

CREATE OR REPLACE VIEW vw_comentarios_feed AS
SELECT
    comentario.id AS id_comentario,
    comunicado.id_instituicao,
    comentario.id_comunicado,
    comentario.id_comentario_pai,
    comentario.texto,
    comentario.data_hora,
    comentario.tipo_interacao,
    comentario.anonimo,
    comentario.status,
    comentario.editado_em,
    comentario.removido_em,
    CASE
        WHEN comentario.anonimo = 1 THEN 'Estudante anonimo'
        WHEN funcionario.id IS NOT NULL THEN 'Instituicao'
        ELSE usuario.nome
    END AS nome_autor_exibido,
    CASE
        WHEN comentario.anonimo = 1 THEN 'ANONIMO'
        WHEN funcionario.id IS NOT NULL THEN 'INSTITUICAO'
        ELSE 'USUARIO'
    END AS tipo_autor_exibido,
    COALESCE(respostas.total_respostas, 0) AS total_respostas
FROM tbl_comentario AS comentario
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id = comentario.id_comunicado
INNER JOIN tbl_usuario AS usuario
    ON usuario.id = comentario.id_usuario
LEFT JOIN tbl_funcionario AS funcionario
    ON funcionario.id_usuario = comentario.id_usuario
LEFT JOIN (
    SELECT id_comentario_pai, COUNT(*) AS total_respostas
    FROM tbl_comentario
    WHERE id_comentario_pai IS NOT NULL
      AND removido_em IS NULL
      AND status <> 'removida'
    GROUP BY id_comentario_pai
) AS respostas
    ON respostas.id_comentario_pai = comentario.id;

CREATE OR REPLACE VIEW vw_perguntas_anonimas_comunicado AS
SELECT
    comentario.id AS id_pergunta,
    comentario.id_comunicado,
    comunicado.id_instituicao,
    comunicado.nome AS nome_comunicado,
    comunicado.titulo,
    comentario.texto AS pergunta,
    comentario.data_hora,
    comentario.status,
    'Estudante anonimo' AS autor_exibido,
    COALESCE(respostas.total_respostas, 0) AS total_respostas
FROM tbl_comentario AS comentario
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id = comentario.id_comunicado
LEFT JOIN (
    SELECT id_comentario_pai, COUNT(*) AS total_respostas
    FROM tbl_comentario
    WHERE id_comentario_pai IS NOT NULL
      AND removido_em IS NULL
      AND status <> 'removida'
    GROUP BY id_comentario_pai
) AS respostas
    ON respostas.id_comentario_pai = comentario.id
WHERE comentario.tipo_interacao = 'PERGUNTA'
  AND comentario.anonimo = 1
  AND comentario.id_comentario_pai IS NULL
  AND comentario.removido_em IS NULL
  AND comentario.status <> 'removida'
  AND comunicado.permitir_perguntas_anonimas = 1;

CREATE OR REPLACE VIEW vw_respostas_institucionais_comunicado AS
SELECT
    resposta.id AS id_resposta,
    resposta.id_comunicado,
    resposta.id_comentario_pai AS id_interacao_pai,
    comunicado.id_instituicao,
    resposta.texto,
    resposta.data_hora,
    resposta.status,
    funcionario.id AS id_funcionario,
    funcionario.id_usuario
FROM tbl_comentario AS resposta
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id = resposta.id_comunicado
INNER JOIN tbl_funcionario AS funcionario
    ON funcionario.id_usuario = resposta.id_usuario
WHERE resposta.id_comentario_pai IS NOT NULL
  AND resposta.removido_em IS NULL
  AND EXISTS (
      SELECT 1
      FROM tbl_funcionario_instituicao AS vinculo
      WHERE vinculo.id_funcionario = funcionario.id
        AND vinculo.id_instituicao = comunicado.id_instituicao
        AND vinculo.ativo = 1
  );

-- ============================================================================
-- 6. DENUNCIAS E CHAT DE ACOLHIMENTO
-- Views mascaram a identidade do estudante. id_aluno nao e retornado.
-- O acesso deve ser limitado aos funcionarios autorizados da instituicao.
-- ============================================================================
CREATE OR REPLACE VIEW vw_denuncias_instituicao AS
SELECT
    denuncia.id AS id_denuncia,
    denuncia.protocolo,
    denuncia.id_instituicao,
    denuncia.descricao_do_relato,
    denuncia.data_hora,
    denuncia.data_ocorrencia,
    denuncia.horario_aproximado,
    COALESCE(local_instituicao.nome, denuncia.local, locais.nome_locais) AS local,
    denuncia.anonima,
    denuncia.identificada_em,
    CASE WHEN denuncia.anonima = 0 THEN denuncia.id_aluno ELSE NULL END AS id_aluno_identificado,
    CASE WHEN denuncia.anonima = 0 THEN denuncia.id_usuario_identificacao ELSE NULL END AS id_usuario_identificacao,
    denuncia.id_local_instituicao,
    COALESCE(status_denuncia.id, historico_ultimo.id_status_denuncia) AS id_status_denuncia,
    COALESCE(status_denuncia.codigo, historico_ultimo.codigo) AS codigo_status,
    COALESCE(status_denuncia.nome, historico_ultimo.nome) AS status_atual,
    status_denuncia.ordem AS ordem_status,
    status_denuncia.terminal AS status_terminal,
    COALESCE(tipos.tipos_denuncia, tipo_legado.nome) AS tipos_denuncia,
    COALESCE(envolvidos.tipos_envolvidos, envolvido_legado.tipo) AS tipos_envolvidos,
    chat.id AS id_chat_anonimo,
    chat.status_sala AS status_chat,
    chat.ultima_atualizacao AS ultima_atualizacao_chat,
    chat.encerrado_em
FROM tbl_denuncia AS denuncia
LEFT JOIN tbl_local_instituicao AS local_instituicao
    ON local_instituicao.id = denuncia.id_local_instituicao
LEFT JOIN tbl_status_denuncia AS status_denuncia
    ON status_denuncia.id = denuncia.id_status_denuncia
LEFT JOIN tbl_tipo_denuncia AS tipo_legado
    ON tipo_legado.id = denuncia.id_tipo_denuncia
LEFT JOIN tbl_tipo_envolvido AS envolvido_legado
    ON envolvido_legado.id = denuncia.id_tipo_envolvido
LEFT JOIN (
    SELECT
        denuncia_tipo.id_denuncia,
        GROUP_CONCAT(DISTINCT tipo.nome ORDER BY tipo.nome SEPARATOR ' / ') AS tipos_denuncia
    FROM tbl_denuncia_tipo AS denuncia_tipo
    INNER JOIN tbl_tipo_denuncia AS tipo
        ON tipo.id = denuncia_tipo.id_tipo_denuncia
    GROUP BY denuncia_tipo.id_denuncia
) AS tipos
    ON tipos.id_denuncia = denuncia.id
LEFT JOIN (
    SELECT
        denuncia_envolvido.id_denuncia,
        GROUP_CONCAT(DISTINCT tipo.tipo ORDER BY tipo.tipo SEPARATOR ' / ') AS tipos_envolvidos
    FROM tbl_denuncia_envolvido AS denuncia_envolvido
    INNER JOIN tbl_tipo_envolvido AS tipo
        ON tipo.id = denuncia_envolvido.id_tipo_envolvido
    GROUP BY denuncia_envolvido.id_denuncia
) AS envolvidos
    ON envolvidos.id_denuncia = denuncia.id
LEFT JOIN (
    SELECT
        local_ocorrencia.id_denuncia,
        GROUP_CONCAT(DISTINCT local_ocorrencia.nome ORDER BY local_ocorrencia.nome SEPARATOR ' / ') AS nome_locais
    FROM tbl_local_ocorrencia AS local_ocorrencia
    GROUP BY local_ocorrencia.id_denuncia
) AS locais
    ON locais.id_denuncia = denuncia.id
LEFT JOIN (
    SELECT historico.id_denuncia, historico.id_status_denuncia, historico.codigo, historico.nome
    FROM tbl_historico_status_denuncia AS historico
    INNER JOIN (
        SELECT id_denuncia, MAX(id) AS id_ultimo
        FROM tbl_historico_status_denuncia
        GROUP BY id_denuncia
    ) AS ultimo
        ON ultimo.id_ultimo = historico.id
) AS historico_ultimo
    ON historico_ultimo.id_denuncia = denuncia.id
LEFT JOIN tbl_chat_anonimo AS chat
    ON chat.id_denuncia = denuncia.id;

CREATE OR REPLACE VIEW vw_mensagens_chat_denuncia AS
SELECT
    mensagem.id AS id_mensagem,
    chat.id AS id_chat_anonimo,
    chat.id_denuncia,
    denuncia.id_instituicao,
    mensagem.texto,
    mensagem.data_hora,
    COALESCE(mensagem.remetente_tipo,
        CASE WHEN mensagem.enviada_pela_instituicao = 1 THEN 'instituicao' ELSE 'estudante' END
    ) AS remetente_tipo,
    mensagem.enviada_pela_instituicao,
    mensagem.id_funcionario_remetente,
    mensagem.entregue_em,
    mensagem.lida_em,
    mensagem.editada_em,
    mensagem.client_message_id,
    CASE
        WHEN COALESCE(mensagem.remetente_tipo,
            CASE WHEN mensagem.enviada_pela_instituicao = 1 THEN 'instituicao' ELSE 'estudante' END
        ) = 'instituicao' THEN 'Instituicao'
        ELSE 'Estudante'
    END AS remetente_exibido,
    chat.status_sala
FROM tbl_mensagem_chat AS mensagem
INNER JOIN tbl_chat_anonimo AS chat
    ON chat.id = mensagem.id_chat_anonimo
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = chat.id_denuncia;

CREATE OR REPLACE VIEW vw_historico_denuncia_instituicao AS
SELECT
    historico.id AS id_historico_status,
    historico.id_denuncia,
    denuncia.id_instituicao,
    historico.data_hora,
    historico.nome AS status,
    historico.codigo,
    historico.id_status_denuncia,
    status_denuncia.ordem AS ordem_status,
    historico.observacao,
    historico.id_usuario_responsavel
FROM tbl_historico_status_denuncia AS historico
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = historico.id_denuncia
LEFT JOIN tbl_status_denuncia AS status_denuncia
    ON status_denuncia.id = historico.id_status_denuncia;

CREATE OR REPLACE VIEW vw_evidencias_denuncia_instituicao AS
SELECT
    denuncia_evidencia.id AS id_denuncia_evidencia,
    denuncia_evidencia.id_denuncia,
    denuncia.id_instituicao,
    evidencia.id AS id_evidencia,
    evidencia.url_arquivo,
    CAST(NULL AS UNSIGNED) AS id_midia,
    CAST(NULL AS CHAR(255)) AS nome_original,
    CAST(NULL AS CHAR(120)) AS mime_type,
    CAST(NULL AS UNSIGNED) AS tamanho_bytes,
    CAST(NULL AS CHAR(20)) AS visibilidade,
    CAST(NULL AS CHAR(30)) AS estado_midia
FROM tbl_denuncia_evidencia AS denuncia_evidencia
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = denuncia_evidencia.id_denuncia
INNER JOIN tbl_evidencia AS evidencia
    ON evidencia.id = denuncia_evidencia.id_evidencia;

-- ============================================================================
-- 7. VINCULO DO ADMINISTRADOR COM A INSTITUICAO
-- A view retorna somente usuarios que possuem o perfil Administrador e
-- associacao registrada em tbl_administrador_instituicao.
-- A API deve filtrar pelo id_usuario da sessao autenticada.
-- ============================================================================
CREATE OR REPLACE VIEW vw_administrador_instituicao AS
SELECT
    vinculo.id AS id_vinculo,
    vinculo.ativo AS administrador_ativo,
    vinculo.administrador_principal,
    vinculo.criado_em AS vinculado_em,
    usuario.id AS id_usuario,
    usuario.nome AS nome_administrador,
    usuario.email AS email_administrador,
    usuario.data_de_cadastro,
    usuario.status_conta,
    perfil.id AS id_tipo_perfil,
    perfil.nome AS nome_perfil,
    vinculo.id_cargo,
    cargo.nome AS cargo_administrador,
    instituicao.id AS id_instituicao,
    instituicao.nome AS nome_instituicao,
    instituicao.email AS email_instituicao,
    instituicao.telefone AS telefone_instituicao,
    instituicao.descricao AS descricao_instituicao,
    instituicao.logo,
    instituicao.foto_da_unidade,
    instituicao.id_midia_logo,
    instituicao.id_midia_banner,
    instituicao.site,
    endereco.id AS id_endereco,
    endereco.id_estado,
    estado.codigo_ibge AS codigo_ibge_estado,
    estado.nome AS nome_estado,
    estado.sigla AS sigla_estado,
    endereco.id_cidade,
    cidade.codigo_ibge AS codigo_ibge_cidade,
    cidade.nome AS nome_cidade
FROM tbl_administrador_instituicao AS vinculo
INNER JOIN tbl_usuario AS usuario
    ON usuario.id = vinculo.id_usuario
INNER JOIN tbl_tipo_perfil AS perfil
    ON perfil.id = usuario.id_tipo_perfil
INNER JOIN tbl_cargo AS cargo
    ON cargo.id = vinculo.id_cargo
INNER JOIN tbl_instituicao AS instituicao
    ON instituicao.id = vinculo.id_instituicao
LEFT JOIN tbl_endereco AS endereco
    ON endereco.id = instituicao.id_endereco
LEFT JOIN tbl_estado AS estado
    ON estado.id = endereco.id_estado
LEFT JOIN tbl_cidade AS cidade
    ON cidade.id = endereco.id_cidade
WHERE perfil.nome = 'Administrador'
  AND vinculo.ativo = 1;

-- ============================================================================
-- NOVAS VIEWS | MATRICULAS, GRADE, AULAS E AVALIACOES DO ESTUDANTE
-- Estas Views podem conter informacoes individuais e devem ser filtradas pelo
-- id_aluno autenticado. Nunca devem ser consultadas pela API institucional.
-- ============================================================================

CREATE OR REPLACE VIEW vw_matriculas_estudante AS
SELECT
    matricula.id AS id_matricula,
    matricula.id_aluno,
    matricula.id_instituicao,
    instituicao.nome AS instituicao,
    matricula.id_turma,
    turma.nome AS turma,
    turma.ativa AS turma_ativa,
    matricula.id_turno,
    turno.nome AS turno,
    curso.id AS id_curso,
    curso.nome AS curso,
    matricula.data_de_entrada,
    matricula.data_de_saida,
    matricula.ativa,
    matricula.nivel,
    matricula.xp_atual,
    matricula.id_convite
FROM tbl_matricula AS matricula
INNER JOIN tbl_instituicao AS instituicao
    ON instituicao.id = matricula.id_instituicao
INNER JOIN tbl_turma AS turma
    ON turma.id = matricula.id_turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso
LEFT JOIN tbl_turno AS turno
    ON turno.id = matricula.id_turno;

CREATE OR REPLACE VIEW vw_grade_horaria_estudante AS
SELECT DISTINCT
    matricula.id_aluno,
    matricula.id AS id_matricula,
    matricula.id_instituicao,
    materia_turma.id AS id_materia_turma,
    turma.id AS id_turma,
    turma.nome AS turma,
    curso.id AS id_curso,
    curso.nome AS curso,
    materia.id AS id_materia,
    materia.sigla AS sigla_materia,
    materia.nome AS materia,
    materia_turma.horario_inicio,
    materia_turma.horario_fim,
    materia_turma.ativo,
    sala.id AS id_sala,
    sala.nome AS sala
FROM tbl_matricula AS matricula
INNER JOIN tbl_turma AS turma
    ON turma.id = matricula.id_turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso
INNER JOIN tbl_materia_turma AS materia_turma
    ON materia_turma.id_turma = turma.id
INNER JOIN tbl_materia AS materia
    ON materia.id = materia_turma.id_materia
   AND materia.id_instituicao = matricula.id_instituicao
INNER JOIN tbl_sala AS sala
    ON sala.id = materia_turma.id_sala
WHERE matricula.ativa = 1
  AND materia_turma.ativo = 1;

CREATE OR REPLACE VIEW vw_dias_grade_horaria_estudante AS
SELECT DISTINCT
    matricula.id_aluno,
    matricula.id AS id_matricula,
    materia_turma.id AS id_materia_turma,
    dia_materia.id AS id_dia_materia,
    dia_semana.id AS id_dia_semana,
    dia_semana.nome AS dia_semana
FROM tbl_matricula AS matricula
INNER JOIN tbl_materia_turma AS materia_turma
    ON materia_turma.id_turma = matricula.id_turma
INNER JOIN tbl_dia_materia AS dia_materia
    ON dia_materia.id_materia_turma = materia_turma.id
INNER JOIN tbl_dia_semana AS dia_semana
    ON dia_semana.id = dia_materia.id_dia_semana
WHERE matricula.ativa = 1
  AND materia_turma.ativo = 1;

CREATE OR REPLACE VIEW vw_aula_ocorrencias_estudante AS
SELECT DISTINCT
    matricula.id_aluno,
    matricula.id AS id_matricula,
    matricula.id_instituicao,
    ocorrencia.id AS id_aula_ocorrencia,
    ocorrencia.data_aula,
    ocorrencia.horario_inicio,
    ocorrencia.horario_fim,
    ocorrencia.status,
    ocorrencia.criada_em,
    ocorrencia.atualizada_em,
    materia_turma.id AS id_materia_turma,
    materia.id AS id_materia,
    materia.nome AS materia,
    materia.sigla AS sigla_materia,
    turma.id AS id_turma,
    turma.nome AS turma,
    sala.id AS id_sala,
    sala.nome AS sala
FROM tbl_aula_ocorrencia AS ocorrencia
INNER JOIN tbl_materia_turma AS materia_turma
    ON materia_turma.id = ocorrencia.id_materia_turma
INNER JOIN tbl_materia AS materia
    ON materia.id = materia_turma.id_materia
INNER JOIN tbl_turma AS turma
    ON turma.id = materia_turma.id_turma
INNER JOIN tbl_sala AS sala
    ON sala.id = COALESCE(ocorrencia.id_sala, materia_turma.id_sala)
INNER JOIN tbl_matricula AS matricula
    ON matricula.id_turma = turma.id
   AND matricula.id_instituicao = materia.id_instituicao
WHERE matricula.ativa = 1;

CREATE OR REPLACE VIEW vw_avaliacoes_materia_estudante AS
SELECT
    avaliacao.id AS id_avaliacao_materia,
    materia_aluno.id_aluno,
    avaliacao.id_matricula,
    avaliacao.id_materia_turma,
    avaliacao.id_aula_ocorrencia,
    avaliacao.data_avaliacao,
    avaliacao.data_aula,
    avaliacao.data_hora_registro,
    avaliacao.descricao,
    avaliacao.id_humor,
    humor.nome AS humor,
    humor.codigo AS codigo_humor,
    humor.categoria_analitica,
    humor.icone_url AS icone_humor,
    avaliacao.anonima,
    avaliacao.nivel_estresse,
    avaliacao.foto_url,
    avaliacao.imagem_url,
    avaliacao.audio_url,
    avaliacao.id_midia_audio,
    avaliacao.marca_pagina,
    avaliacao.cor_marca_pagina,
    avaliacao.atualizado_em,
    materia.id AS id_materia,
    materia.nome AS materia,
    materia.sigla AS sigla_materia,
    materia.id_instituicao,
    turma.id AS id_turma,
    turma.nome AS turma,
    sala.id AS id_sala,
    sala.nome AS sala
FROM tbl_avaliacao_materia AS avaliacao
INNER JOIN tbl_materia_aluno AS materia_aluno
    ON materia_aluno.id = avaliacao.id_materia_aluno
INNER JOIN tbl_materia AS materia
    ON materia.id = materia_aluno.id_materia
INNER JOIN tbl_humor AS humor
    ON humor.id = avaliacao.id_humor
LEFT JOIN tbl_materia_turma AS materia_turma
    ON materia_turma.id = avaliacao.id_materia_turma
LEFT JOIN tbl_turma AS turma
    ON turma.id = materia_turma.id_turma
LEFT JOIN tbl_aula_ocorrencia AS ocorrencia
    ON ocorrencia.id = avaliacao.id_aula_ocorrencia
LEFT JOIN tbl_sala AS sala
    ON sala.id = COALESCE(ocorrencia.id_sala, materia_turma.id_sala);

CREATE OR REPLACE VIEW vw_fotos_avaliacao_estudante AS
SELECT
    materia_aluno.id_aluno,
    avaliacao.id AS id_avaliacao_materia,
    foto_avaliacao.id AS id_relacionamento_foto,
    foto.id AS id_foto,
    foto.url_foto,
    foto.id_midia
FROM tbl_foto_avaliacao AS foto_avaliacao
INNER JOIN tbl_avaliacao_materia AS avaliacao
    ON avaliacao.id = foto_avaliacao.id_avaliacao_materia
INNER JOIN tbl_materia_aluno AS materia_aluno
    ON materia_aluno.id = avaliacao.id_materia_aluno
INNER JOIN tbl_foto AS foto
    ON foto.id = foto_avaliacao.id_foto;

CREATE OR REPLACE VIEW vw_fatores_impacto_avaliacao_estudante AS
SELECT
    materia_aluno.id_aluno,
    avaliacao.id AS id_avaliacao_materia,
    fator_relacao.id AS id_relacionamento_fator,
    fator.id AS id_fator_impacto,
    fator.nome AS fator_impacto,
    fator.codigo AS codigo_fator_impacto
FROM tbl_avaliacao_fator_impacto AS fator_relacao
INNER JOIN tbl_avaliacao_materia AS avaliacao
    ON avaliacao.id = fator_relacao.id_avaliacao_materia
INNER JOIN tbl_materia_aluno AS materia_aluno
    ON materia_aluno.id = avaliacao.id_materia_aluno
INNER JOIN tbl_fator_impacto AS fator
    ON fator.id = fator_relacao.id_fator_impacto;

CREATE OR REPLACE VIEW vw_fatores_influencia_avaliacao_estudante AS
SELECT
    materia_aluno.id_aluno,
    avaliacao.id AS id_avaliacao_materia,
    influencia_relacao.id AS id_relacionamento_influencia,
    fator.id AS id_fator_influencia,
    fator.nome AS fator_influencia,
    fator.codigo AS codigo_fator_influencia
FROM tbl_avaliacao AS influencia_relacao
INNER JOIN tbl_avaliacao_materia AS avaliacao
    ON avaliacao.id = influencia_relacao.id_avaliacao_materia
INNER JOIN tbl_materia_aluno AS materia_aluno
    ON materia_aluno.id = avaliacao.id_materia_aluno
INNER JOIN tbl_fator_influencia AS fator
    ON fator.id = influencia_relacao.id_fator_influencia;

-- ============================================================================
-- NOVAS VIEWS | EVENTOS E COMUNICADOS VISIVEIS AO ESTUDANTE
-- As Views respeitam o vinculo ativo e o direcionamento por turma/sala.
-- ============================================================================

CREATE OR REPLACE VIEW vw_eventos_estudante AS
SELECT DISTINCT
    matricula.id_aluno,
    evento.id AS id_evento,
    evento.id_instituicao,
    evento.nome,
    evento.descricao,
    evento.observacoes,
    evento.custo,
    evento.data_evento,
    evento.horario_inicio,
    evento.horario_fim,
    evento.local_do_evento,
    evento.recorrencia,
    evento.url_imagem,
    evento.id_midia_imagem,
    evento.status,
    evento.id_tipo_evento,
    tipo_evento.nome AS tipo_evento,
    sala.nome AS sala,
    participacao.status AS status_participacao,
    participacao.inscrito_em,
    participacao.atualizado_em
FROM tbl_matricula AS matricula
INNER JOIN tbl_evento AS evento
    ON evento.id_instituicao = matricula.id_instituicao
INNER JOIN tbl_tipo_evento AS tipo_evento
    ON tipo_evento.id = evento.id_tipo_evento
LEFT JOIN tbl_sala AS sala
    ON sala.id = evento.id_sala
LEFT JOIN tbl_evento_participacao AS participacao
    ON participacao.id_evento = evento.id
   AND participacao.id_aluno = matricula.id_aluno
WHERE matricula.ativa = 1
  AND evento.status = 'publicado'
  AND (
      NOT EXISTS (
          SELECT 1 FROM tbl_evento_turma AS evento_turma
          WHERE evento_turma.id_evento = evento.id
      )
      OR EXISTS (
          SELECT 1
          FROM tbl_evento_turma AS evento_turma
          WHERE evento_turma.id_evento = evento.id
            AND evento_turma.id_turma = matricula.id_turma
      )
  );

CREATE OR REPLACE VIEW vw_participacao_eventos_estudante AS
SELECT
    participacao.id AS id_participacao,
    participacao.id_aluno,
    participacao.id_evento,
    evento.id_instituicao,
    evento.nome AS evento,
    evento.data_evento,
    evento.horario_inicio,
    evento.horario_fim,
    participacao.status,
    participacao.inscrito_em,
    participacao.atualizado_em
FROM tbl_evento_participacao AS participacao
INNER JOIN tbl_evento AS evento
    ON evento.id = participacao.id_evento;

CREATE OR REPLACE VIEW vw_comunicados_estudante AS
SELECT DISTINCT
    matricula.id_aluno,
    comunicado.id AS id_comunicado,
    comunicado.id_instituicao,
    comunicado.nome,
    comunicado.titulo,
    comunicado.subtitulo,
    comunicado.descricao,
    comunicado.observacoes,
    comunicado.url_banner,
    comunicado.url_imagem,
    comunicado.id_midia_imagem,
    comunicado.tipo,
    comunicado.id_tipo_comunicado,
    tipo_comunicado.nome AS tipo_comunicado,
    comunicado.data_comunicado,
    comunicado.horario_inicio,
    comunicado.horario_fim,
    comunicado.recorrencia,
    comunicado.conteudo,
    comunicado.status,
    comunicado.publicado_em,
    comunicado.permitir_perguntas_anonimas,
    comunicado.id_evento,
    COALESCE(leitura.visualizado_em, NULL) AS visualizado_em,
    CASE WHEN leitura.id IS NULL THEN 0 ELSE 1 END AS lido
FROM tbl_matricula AS matricula
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id_instituicao = matricula.id_instituicao
INNER JOIN tbl_tipo_comunicado AS tipo_comunicado
    ON tipo_comunicado.id = comunicado.id_tipo_comunicado
LEFT JOIN tbl_comunicado_leitura AS leitura
    ON leitura.id_comunicado = comunicado.id
   AND leitura.id_aluno = matricula.id_aluno
WHERE matricula.ativa = 1
  AND comunicado.status = 'publicado'
  AND (
      NOT EXISTS (
          SELECT 1 FROM tbl_comunicado_sala AS comunicado_sala
          WHERE comunicado_sala.id_comunicado = comunicado.id
      )
      OR EXISTS (
          SELECT 1
          FROM tbl_comunicado_sala AS comunicado_sala
          INNER JOIN tbl_materia_turma AS materia_turma
              ON materia_turma.id_sala = comunicado_sala.id_sala
             AND materia_turma.id_turma = matricula.id_turma
             AND materia_turma.ativo = 1
          WHERE comunicado_sala.id_comunicado = comunicado.id
      )
  );

CREATE OR REPLACE VIEW vw_leituras_comunicados_estudante AS
SELECT
    leitura.id AS id_leitura,
    leitura.id_aluno,
    leitura.id_comunicado,
    comunicado.id_instituicao,
    leitura.visualizado_em,
    comunicado.titulo,
    comunicado.status
FROM tbl_comunicado_leitura AS leitura
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id = leitura.id_comunicado;

-- ============================================================================
-- NOVAS VIEWS | DENUNCIAS E CHAT DE ACOLHIMENTO DO ESTUDANTE
-- A API deve filtrar pelo id_aluno da sessao antes de devolver os registros.
-- ============================================================================

CREATE OR REPLACE VIEW vw_denuncias_estudante AS
SELECT
    denuncia.id AS id_denuncia,
    denuncia.id_aluno,
    denuncia.id_instituicao,
    denuncia.protocolo,
    denuncia.descricao_do_relato,
    denuncia.data_hora,
    denuncia.data_ocorrencia,
    denuncia.horario_aproximado,
    COALESCE(local_instituicao.nome, denuncia.local, locais.nome_locais) AS local,
    denuncia.anonima,
    denuncia.identificada_em,
    COALESCE(status_denuncia.codigo, historico_ultimo.codigo) AS codigo_status,
    COALESCE(status_denuncia.nome, historico_ultimo.nome) AS status_atual,
    tipos.tipos_denuncia,
    envolvidos.tipos_envolvidos,
    chat.id AS id_chat_anonimo,
    chat.status_sala,
    chat.ultima_atualizacao,
    chat.encerrado_em,
    COALESCE(mensagens.total_mensagens_nao_lidas, 0) AS novas_mensagens_count
FROM tbl_denuncia AS denuncia
LEFT JOIN tbl_local_instituicao AS local_instituicao
    ON local_instituicao.id = denuncia.id_local_instituicao
LEFT JOIN tbl_status_denuncia AS status_denuncia
    ON status_denuncia.id = denuncia.id_status_denuncia
LEFT JOIN (
    SELECT
        denuncia_tipo.id_denuncia,
        GROUP_CONCAT(DISTINCT tipo.nome ORDER BY tipo.nome SEPARATOR ' / ') AS tipos_denuncia
    FROM tbl_denuncia_tipo AS denuncia_tipo
    INNER JOIN tbl_tipo_denuncia AS tipo
        ON tipo.id = denuncia_tipo.id_tipo_denuncia
    GROUP BY denuncia_tipo.id_denuncia
) AS tipos
    ON tipos.id_denuncia = denuncia.id
LEFT JOIN (
    SELECT
        denuncia_envolvido.id_denuncia,
        GROUP_CONCAT(DISTINCT tipo.tipo ORDER BY tipo.tipo SEPARATOR ' / ') AS tipos_envolvidos
    FROM tbl_denuncia_envolvido AS denuncia_envolvido
    INNER JOIN tbl_tipo_envolvido AS tipo
        ON tipo.id = denuncia_envolvido.id_tipo_envolvido
    GROUP BY denuncia_envolvido.id_denuncia
) AS envolvidos
    ON envolvidos.id_denuncia = denuncia.id
LEFT JOIN (
    SELECT
        local_ocorrencia.id_denuncia,
        GROUP_CONCAT(DISTINCT local_ocorrencia.nome ORDER BY local_ocorrencia.nome SEPARATOR ' / ') AS nome_locais
    FROM tbl_local_ocorrencia AS local_ocorrencia
    GROUP BY local_ocorrencia.id_denuncia
) AS locais
    ON locais.id_denuncia = denuncia.id
LEFT JOIN (
    SELECT historico.id_denuncia, historico.codigo, historico.nome
    FROM tbl_historico_status_denuncia AS historico
    INNER JOIN (
        SELECT id_denuncia, MAX(id) AS id_ultimo
        FROM tbl_historico_status_denuncia
        GROUP BY id_denuncia
    ) AS ultimo
        ON ultimo.id_ultimo = historico.id
) AS historico_ultimo
    ON historico_ultimo.id_denuncia = denuncia.id
LEFT JOIN tbl_chat_anonimo AS chat
    ON chat.id_denuncia = denuncia.id
LEFT JOIN (
    SELECT
        chat.id_denuncia,
        COUNT(*) AS total_mensagens_nao_lidas
    FROM tbl_chat_anonimo AS chat
    INNER JOIN tbl_mensagem_chat AS mensagem
        ON mensagem.id_chat_anonimo = chat.id
    WHERE COALESCE(mensagem.remetente_tipo,
        CASE WHEN mensagem.enviada_pela_instituicao = 1 THEN 'instituicao' ELSE 'estudante' END
    ) = 'instituicao'
      AND mensagem.lida_em IS NULL
    GROUP BY chat.id_denuncia
) AS mensagens
    ON mensagens.id_denuncia = denuncia.id;

CREATE OR REPLACE VIEW vw_denuncia_tipos_estudante AS
SELECT
    denuncia.id_aluno,
    denuncia_tipo.id_denuncia,
    denuncia_tipo.id AS id_relacionamento_tipo,
    tipo.id AS id_tipo_denuncia,
    tipo.nome AS tipo_denuncia,
    tipo.codigo AS codigo_tipo_denuncia
FROM tbl_denuncia_tipo AS denuncia_tipo
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = denuncia_tipo.id_denuncia
INNER JOIN tbl_tipo_denuncia AS tipo
    ON tipo.id = denuncia_tipo.id_tipo_denuncia;

CREATE OR REPLACE VIEW vw_denuncia_envolvidos_estudante AS
SELECT
    denuncia.id_aluno,
    denuncia_envolvido.id_denuncia,
    denuncia_envolvido.id AS id_relacionamento_envolvido,
    tipo.id AS id_tipo_envolvido,
    tipo.tipo AS tipo_envolvido,
    tipo.codigo AS codigo_tipo_envolvido,
    denuncia_envolvido.descricao_outro
FROM tbl_denuncia_envolvido AS denuncia_envolvido
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = denuncia_envolvido.id_denuncia
INNER JOIN tbl_tipo_envolvido AS tipo
    ON tipo.id = denuncia_envolvido.id_tipo_envolvido;

CREATE OR REPLACE VIEW vw_mensagens_chat_denuncia_estudante AS
SELECT
    denuncia.id_aluno,
    denuncia.id_instituicao,
    denuncia.id AS id_denuncia,
    chat.id AS id_chat_anonimo,
    mensagem.id AS id_mensagem,
    mensagem.texto,
    mensagem.data_hora,
    COALESCE(mensagem.remetente_tipo,
        CASE WHEN mensagem.enviada_pela_instituicao = 1 THEN 'instituicao' ELSE 'estudante' END
    ) AS remetente_tipo,
    mensagem.entregue_em,
    mensagem.lida_em,
    mensagem.editada_em,
    mensagem.client_message_id,
    chat.status_sala
FROM tbl_mensagem_chat AS mensagem
INNER JOIN tbl_chat_anonimo AS chat
    ON chat.id = mensagem.id_chat_anonimo
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = chat.id_denuncia;

CREATE OR REPLACE VIEW vw_historico_denuncia_estudante AS
SELECT
    denuncia.id_aluno,
    historico.id AS id_historico_status,
    historico.id_denuncia,
    historico.data_hora,
    historico.nome AS status,
    historico.codigo,
    status_denuncia.ordem AS ordem_status,
    historico.observacao
FROM tbl_historico_status_denuncia AS historico
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = historico.id_denuncia
LEFT JOIN tbl_status_denuncia AS status_denuncia
    ON status_denuncia.id = historico.id_status_denuncia;

CREATE OR REPLACE VIEW vw_evidencias_denuncia_estudante AS
SELECT
    denuncia.id_aluno,
    denuncia_evidencia.id_denuncia,
    denuncia_evidencia.id AS id_denuncia_evidencia,
    evidencia.id AS id_evidencia,
    evidencia.url_arquivo,
    CAST(NULL AS UNSIGNED) AS id_midia,
    CAST(NULL AS CHAR(255)) AS nome_original,
    CAST(NULL AS CHAR(120)) AS mime_type,
    CAST(NULL AS UNSIGNED) AS tamanho_bytes,
    CAST(NULL AS CHAR(20)) AS visibilidade,
    CAST(NULL AS CHAR(30)) AS estado_midia
FROM tbl_denuncia_evidencia AS denuncia_evidencia
INNER JOIN tbl_denuncia AS denuncia
    ON denuncia.id = denuncia_evidencia.id_denuncia
INNER JOIN tbl_evidencia AS evidencia
    ON evidencia.id = denuncia_evidencia.id_evidencia;

-- ============================================================================
-- VIEWS | CHATBOT MANOELZINHO V2
--
-- Os modos de conversa sao definidos em config/modosConversa.js e servidos
-- pela rota GET /modos-conversa. Portanto, nao dependem de tbl_preview_conversa
-- nem de uma View de preview.
--
-- A API Chatbot V2 consulta e persiste os dados por meio dos DAOs (Knex).
-- O conteudo de tbl_mensagem_chatbot e criptografado pela API com AES-256-GCM.
-- A descriptografia acontece na camada Node.js; uma View SQL nao deve expor
-- mensagem.texto como se fosse texto legivel.
--
-- Por isso, permanecemos somente com a View de metadados das conversas.
-- O consumidor deve filtrar pelo id_aluno autenticado. Conversas excluidas
-- logicamente nao aparecem nesta View.
-- ============================================================================

-- Remove Views da versao anterior que nao sao mais utilizadas pelo V2.
DROP VIEW IF EXISTS vw_preview_conversa_chatbot;
DROP VIEW IF EXISTS vw_mensagens_chatbot_estudante;

CREATE OR REPLACE VIEW vw_conversas_chatbot_estudante AS
SELECT
    conversa.id AS id_conversa_chatbot,
    conversa.id_aluno,
    conversa.data_inicio,
    conversa.titulo,
    conversa.modo_selecionado,
    conversa.status_conversa,
    conversa.bloqueada,
    conversa.bloqueada_em,
    conversa.motivo_bloqueio,
    conversa.provedor_ia,
    conversa.modelo_ia,
    conversa.atualizado_em,
    COALESCE(mensagens.total_mensagens, 0) AS total_mensagens,
    mensagens.ultima_mensagem_em
FROM tbl_conversa_chatbot AS conversa
LEFT JOIN (
    SELECT
        id_conversa_chatbot,
        COUNT(*) AS total_mensagens,
        MAX(data_hora) AS ultima_mensagem_em
    FROM tbl_mensagem_chatbot
    GROUP BY id_conversa_chatbot
) AS mensagens
    ON mensagens.id_conversa_chatbot = conversa.id
WHERE conversa.status_conversa <> 'excluida';

-- ============================================================================
-- NOVAS VIEWS | EVENTOS E RELACOES INSTITUCIONAIS
-- ============================================================================

CREATE OR REPLACE VIEW vw_eventos_turmas_instituicao AS
SELECT
    relacao.id AS id_evento_turma,
    evento.id AS id_evento,
    evento.id_instituicao,
    turma.id AS id_turma,
    turma.nome AS turma
FROM tbl_evento_turma AS relacao
INNER JOIN tbl_evento AS evento
    ON evento.id = relacao.id_evento
INNER JOIN tbl_turma AS turma
    ON turma.id = relacao.id_turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso
   AND curso.id_instituicao = evento.id_instituicao;

CREATE OR REPLACE VIEW vw_comunicados_salas_instituicao AS
SELECT
    relacao.id AS id_comunicado_sala,
    comunicado.id AS id_comunicado,
    comunicado.id_instituicao,
    sala.id AS id_sala,
    sala.nome AS sala
FROM tbl_comunicado_sala AS relacao
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id = relacao.id_comunicado
INNER JOIN tbl_sala AS sala
    ON sala.id = relacao.id_sala
   AND sala.id_instituicao = comunicado.id_instituicao;

CREATE OR REPLACE VIEW vw_materias_cursos_instituicao AS
SELECT
    relacao.id AS id_materia_curso,
    materia.id AS id_materia,
    materia.nome AS materia,
    materia.id_midia_icone,
    curso.id AS id_curso,
    curso.nome AS curso,
    curso.id_midia_icone AS id_midia_icone_curso,
    materia.id_instituicao AS id_instituicao
FROM tbl_materia_curso AS relacao
INNER JOIN tbl_materia AS materia
    ON materia.id = relacao.id_materia
INNER JOIN tbl_curso AS curso
    ON curso.id = relacao.id_curso
   AND curso.id_instituicao = materia.id_instituicao;

CREATE OR REPLACE VIEW vw_comunicados_tags_instituicao AS
SELECT
    relacao.id AS id_comunicado_tag,
    comunicado.id AS id_comunicado,
    comunicado.id_instituicao,
    tag.id AS id_tag,
    tag.nome AS tag
FROM tbl_comunicado_tag AS relacao
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id = relacao.id_comunicado
INNER JOIN tbl_tag AS tag
    ON tag.id = relacao.id_tag;

CREATE OR REPLACE VIEW vw_eventos_recorrencia_instituicao AS
SELECT
    recorrencia.id AS id_evento_recorrencia,
    evento.id AS id_evento,
    evento.id_instituicao,
    recorrencia.frequencia,
    recorrencia.intervalo_repeticao,
    recorrencia.dias_semana,
    recorrencia.dia_mes,
    recorrencia.data_inicio,
    recorrencia.data_fim,
    recorrencia.quantidade_ocorrencias,
    recorrencia.fuso_horario,
    recorrencia.criado_em
FROM tbl_evento_recorrencia AS recorrencia
INNER JOIN tbl_evento AS evento
    ON evento.id = recorrencia.id_evento;

CREATE OR REPLACE VIEW vw_comunicados_recorrencia_instituicao AS
SELECT
    recorrencia.id AS id_comunicado_recorrencia,
    comunicado.id AS id_comunicado,
    comunicado.id_instituicao,
    recorrencia.frequencia,
    recorrencia.intervalo_repeticao,
    recorrencia.dias_semana,
    recorrencia.dia_mes,
    recorrencia.data_inicio,
    recorrencia.data_fim,
    recorrencia.quantidade_ocorrencias,
    recorrencia.fuso_horario,
    recorrencia.criado_em
FROM tbl_comunicado_recorrencia AS recorrencia
INNER JOIN tbl_comunicado AS comunicado
    ON comunicado.id = recorrencia.id_comunicado;

CREATE OR REPLACE VIEW vw_codigos_acesso_turma_instituicao AS
SELECT
    codigo.id AS id_codigo_acesso,
    codigo.id_instituicao,
    codigo.id_turma,
    turma.nome AS turma,
    codigo.criado_em,
    codigo.expira_em,
    codigo.utilizado_em,
    codigo.total_usos,
    codigo.max_usos,
    codigo.revogado_em,
    codigo.ativo,
    codigo.criado_por,
    CASE
        WHEN codigo.ativo = 0 OR codigo.revogado_em IS NOT NULL THEN 'revogado'
        WHEN codigo.expira_em IS NOT NULL AND codigo.expira_em <= CURRENT_TIMESTAMP() THEN 'expirado'
        WHEN codigo.max_usos IS NOT NULL AND codigo.total_usos >= codigo.max_usos THEN 'esgotado'
        ELSE 'disponivel'
    END AS situacao
FROM tbl_turma_codigo_acesso AS codigo
INNER JOIN tbl_turma AS turma
    ON turma.id = codigo.id_turma;

CREATE OR REPLACE VIEW vw_resumo_usos_codigos_turma_instituicao AS
SELECT
    codigo.id AS id_codigo_acesso,
    codigo.id_instituicao,
    codigo.id_turma,
    COUNT(uso.id) AS total_utilizacoes,
    COUNT(DISTINCT uso.id_aluno) AS total_alunos_vinculados,
    COUNT(DISTINCT uso.id_matricula) AS total_matriculas_geradas
FROM tbl_turma_codigo_acesso AS codigo
LEFT JOIN tbl_turma_codigo_acesso_uso AS uso
    ON uso.id_codigo_acesso = codigo.id
GROUP BY codigo.id, codigo.id_instituicao, codigo.id_turma;

-- ============================================================================
-- NOVAS VIEWS | INDICADORES INSTITUCIONAIS AGREGADOS
-- Nao incluir joins com diario, humor ou identificadores individuais de aluno.
-- Os dados abaixo sao os snapshots previamente calculados pelo servico analitico.
-- ============================================================================

CREATE OR REPLACE VIEW vw_indicadores_instituicao AS
SELECT
    snapshot.id AS id_snapshot,
    snapshot.id_instituicao,
    indicador.id AS id_indicador,
    indicador.codigo AS codigo_indicador,
    indicador.nome AS indicador,
    indicador.descricao,
    indicador.polaridade_positiva,
    snapshot.id_curso,
    curso.nome AS curso,
    snapshot.id_turma,
    turma.nome AS turma,
    snapshot.periodo_tipo,
    snapshot.periodo_inicio,
    snapshot.periodo_fim,
    snapshot.valor,
    snapshot.numerador,
    snapshot.denominador,
    snapshot.tamanho_amostra,
    snapshot.gerado_em
FROM tbl_indicador_instituicao_snapshot AS snapshot
INNER JOIN tbl_indicador_tipo AS indicador
    ON indicador.id = snapshot.id_indicador
LEFT JOIN tbl_curso AS curso
    ON curso.id = snapshot.id_curso
LEFT JOIN tbl_turma AS turma
    ON turma.id = snapshot.id_turma;

CREATE OR REPLACE VIEW vw_historico_indicadores_instituicao AS
SELECT
    indicador.id_instituicao,
    indicador.id_indicador,
    indicador.codigo_indicador,
    indicador.indicador,
    indicador.polaridade_positiva,
    indicador.id_curso,
    indicador.curso,
    indicador.id_turma,
    indicador.turma,
    indicador.periodo_tipo,
    indicador.periodo_inicio,
    indicador.periodo_fim,
    indicador.valor,
    indicador.numerador,
    indicador.denominador,
    indicador.tamanho_amostra,
    indicador.gerado_em
FROM vw_indicadores_instituicao AS indicador;

CREATE OR REPLACE VIEW vw_distribuicao_bem_estar_instituicao AS
SELECT
    snapshot.id_instituicao,
    snapshot.id_curso,
    curso.nome AS curso,
    snapshot.id_turma,
    turma.nome AS turma,
    snapshot.periodo_tipo,
    snapshot.periodo_inicio,
    snapshot.periodo_fim,
    MAX(CASE WHEN indicador.codigo = 'bem' THEN snapshot.valor END) AS bem,
    MAX(CASE WHEN indicador.codigo = 'atencao' THEN snapshot.valor END) AS atencao,
    MAX(CASE WHEN indicador.codigo = 'regular' THEN snapshot.valor END) AS regular,
    MAX(CASE WHEN indicador.codigo = 'alerta' THEN snapshot.valor END) AS alerta,
    MAX(snapshot.tamanho_amostra) AS tamanho_amostra,
    MAX(snapshot.gerado_em) AS gerado_em
FROM tbl_indicador_instituicao_snapshot AS snapshot
INNER JOIN tbl_indicador_tipo AS indicador
    ON indicador.id = snapshot.id_indicador
LEFT JOIN tbl_curso AS curso
    ON curso.id = snapshot.id_curso
LEFT JOIN tbl_turma AS turma
    ON turma.id = snapshot.id_turma
WHERE indicador.codigo IN ('bem', 'atencao', 'regular', 'alerta')
GROUP BY
    snapshot.id_instituicao,
    snapshot.id_curso,
    curso.nome,
    snapshot.id_turma,
    turma.nome,
    snapshot.periodo_tipo,
    snapshot.periodo_inicio,
    snapshot.periodo_fim;

CREATE OR REPLACE VIEW vw_resumo_alunos_turmas_instituicao AS
SELECT
    matricula.id_instituicao,
    curso.id AS id_curso,
    curso.nome AS curso,
    turma.id AS id_turma,
    turma.nome AS turma,
    COUNT(DISTINCT CASE WHEN matricula.ativa = 1 THEN matricula.id_aluno END) AS total_alunos_ativos,
    COUNT(DISTINCT matricula.id) AS total_matriculas
FROM tbl_matricula AS matricula
INNER JOIN tbl_turma AS turma
    ON turma.id = matricula.id_turma
INNER JOIN tbl_curso AS curso
    ON curso.id = turma.id_curso
GROUP BY
    matricula.id_instituicao,
    curso.id,
    curso.nome,
    turma.id,
    turma.nome;

CREATE OR REPLACE VIEW vw_acessos_noturnos_agregados_instituicao AS
SELECT
    acesso_instituicao.id_instituicao,
    DATE(acesso_instituicao.data_hora_acesso) AS data_acesso,
    HOUR(acesso_instituicao.data_hora_acesso) AS hora_acesso,
    COUNT(*) AS total_acessos,
    COUNT(DISTINCT acesso_instituicao.id_aluno) AS total_alunos
FROM (
    SELECT DISTINCT
        matricula.id_instituicao,
        acesso.id AS id_acesso,
        acesso.id_aluno,
        acesso.data_hora_acesso
    FROM tbl_historico_acesso_aluno AS acesso
    INNER JOIN tbl_matricula AS matricula
        ON matricula.id_aluno = acesso.id_aluno
       AND matricula.ativa = 1
) AS acesso_instituicao
WHERE HOUR(acesso_instituicao.data_hora_acesso) >= 22
GROUP BY
    acesso_instituicao.id_instituicao,
    DATE(acesso_instituicao.data_hora_acesso),
    HOUR(acesso_instituicao.data_hora_acesso);

CREATE OR REPLACE VIEW vw_resumo_avaliacoes_rede_apoio AS
SELECT
    avaliacao.id_rede_de_apoio,
    COUNT(*) AS total_avaliacoes,
    ROUND(AVG(avaliacao.nota), 2) AS avaliacao_media,
    MIN(avaliacao.nota) AS menor_nota,
    MAX(avaliacao.nota) AS maior_nota
FROM tbl_avaliacao_rede_apoio AS avaliacao
WHERE avaliacao.status = 'publicada'
GROUP BY avaliacao.id_rede_de_apoio;

-- ============================================================================
-- NOVAS VIEWS | CADASTROS DE APOIO DA INSTITUICAO
-- ============================================================================

CREATE OR REPLACE VIEW vw_status_denuncia_catalogo AS
SELECT
    status.id AS id_status_denuncia,
    status.codigo,
    status.nome,
    status.ordem,
    status.terminal,
    status.ativo
FROM tbl_status_denuncia AS status
WHERE status.ativo = 1;

CREATE OR REPLACE VIEW vw_locais_ocorrencia_instituicao AS
SELECT
    local.id AS id_local_instituicao,
    local.id_instituicao,
    local.nome,
    local.descricao,
    local.ativo,
    local.criado_em
FROM tbl_local_instituicao AS local
WHERE local.ativo = 1;

-- ============================================================================
-- CONFERENCIA FINAL
-- ============================================================================
SELECT COUNT(*) AS total_views_bloom
FROM information_schema.VIEWS
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME LIKE 'vw\_%';


-- Conferencia especifica das Views do Chatbot V2.
SELECT
    'vw_conversas_chatbot_estudante' AS nome_view,
    CASE WHEN EXISTS (
        SELECT 1 FROM information_schema.VIEWS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'vw_conversas_chatbot_estudante'
    ) THEN 'OK' ELSE 'AUSENTE' END AS status;

SELECT
    view_antiga.nome_view,
    CASE WHEN EXISTS (
        SELECT 1 FROM information_schema.VIEWS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = view_antiga.nome_view
    ) THEN 'AINDA EXISTE' ELSE 'REMOVIDA' END AS status
FROM (
    SELECT 'vw_preview_conversa_chatbot' AS nome_view
    UNION ALL
    SELECT 'vw_mensagens_chatbot_estudante'
) AS view_antiga;

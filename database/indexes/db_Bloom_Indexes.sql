-- ============================================================================
-- BLOOM | INDEXES CONSOLIDADOS - AUTENTICACAO + ESTUDANTE + INSTITUICAO
-- Banco: db_senai_bloom
-- Compatibilidade: CREATE_CONSOLIDADO_BLOOM_V4.sql | MySQL 8.0+
--
-- Este arquivo e idempotente:
--   * nao duplica indice com as mesmas colunas e ordem;
--   * valida tabela e colunas antes de criar;
--   * informa explicitamente se o CREATE nao estiver sincronizado.
--
-- Os indices definidos diretamente no CREATE (PK, UNIQUE e indices
-- especificos de biometria, pagamentos, outbox, chatbot e snapshots) sao
-- preservados. Nao sao recriados aqui.
-- ============================================================================

USE db_senai_bloom;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_criar_indice_se_ausente$$

CREATE PROCEDURE sp_criar_indice_se_ausente(
    IN p_nome_indice VARCHAR(64),
    IN p_nome_tabela VARCHAR(64),
    IN p_colunas VARCHAR(500)
)
BEGIN
    DECLARE v_tabela_existe INT DEFAULT 0;
    DECLARE v_coluna_existe INT DEFAULT 0;
    DECLARE v_indice_nome_existe INT DEFAULT 0;
    DECLARE v_indice_equivalente INT DEFAULT 0;
    DECLARE v_colunas_existentes VARCHAR(500) DEFAULT NULL;
    DECLARE v_colunas_normalizadas VARCHAR(500) DEFAULT '';
    DECLARE v_colunas_restantes VARCHAR(500) DEFAULT '';
    DECLARE v_coluna_atual VARCHAR(64) DEFAULT '';
    DECLARE v_colunas_sql VARCHAR(1000) DEFAULT '';
    DECLARE v_mensagem VARCHAR(128) DEFAULT '';

    IF DATABASE() IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Selecione o banco db_senai_bloom antes de criar os indices.';
    END IF;

    IF p_nome_indice IS NULL OR p_nome_indice = ''
       OR p_nome_indice NOT REGEXP '^[A-Za-z0-9_]+$'
       OR p_nome_tabela IS NULL OR p_nome_tabela = ''
       OR p_nome_tabela NOT REGEXP '^[A-Za-z0-9_]+$' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nome de indice ou tabela invalido.';
    END IF;

    SET v_colunas_normalizadas = REPLACE(p_colunas, ' ', '');
    SET v_colunas_restantes = v_colunas_normalizadas;

    IF v_colunas_normalizadas IS NULL OR v_colunas_normalizadas = ''
       OR v_colunas_normalizadas NOT REGEXP '^[A-Za-z0-9_,]+$' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lista de colunas do indice invalida.';
    END IF;

    SELECT COUNT(*)
      INTO v_tabela_existe
      FROM information_schema.tables
     WHERE table_schema = DATABASE()
       AND table_name = p_nome_tabela;

    IF v_tabela_existe = 0 THEN
        SET v_mensagem = CONCAT('Tabela ausente: ', p_nome_tabela);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_mensagem;
    END IF;

    -- Confere individualmente cada coluna que sera usada no indice.
    WHILE v_colunas_restantes <> '' DO
        SET v_coluna_atual = SUBSTRING_INDEX(v_colunas_restantes, ',', 1);

        IF v_coluna_atual = '' OR v_coluna_atual NOT REGEXP '^[A-Za-z0-9_]+$' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Lista de colunas contem item vazio.';
        END IF;

        SELECT COUNT(*)
          INTO v_coluna_existe
          FROM information_schema.columns
         WHERE table_schema = DATABASE()
           AND table_name = p_nome_tabela
           AND column_name = v_coluna_atual;

        IF v_coluna_existe = 0 THEN
            SET v_mensagem = CONCAT('Coluna ausente: ', p_nome_tabela, '.', v_coluna_atual);
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_mensagem;
        END IF;

        SET v_colunas_sql = CONCAT(
            v_colunas_sql,
            IF(v_colunas_sql = '', '', ','),
            '`', v_coluna_atual, '`'
        );

        IF LOCATE(',', v_colunas_restantes) > 0 THEN
            SET v_colunas_restantes = SUBSTRING(
                v_colunas_restantes,
                LOCATE(',', v_colunas_restantes) + 1
            );
        ELSE
            SET v_colunas_restantes = '';
        END IF;
    END WHILE;

    SELECT COUNT(*)
      INTO v_indice_nome_existe
      FROM information_schema.statistics
     WHERE table_schema = DATABASE()
       AND table_name = p_nome_tabela
       AND index_name = p_nome_indice;

    IF v_indice_nome_existe > 0 THEN
        SELECT GROUP_CONCAT(column_name ORDER BY seq_in_index SEPARATOR ',')
          INTO v_colunas_existentes
          FROM information_schema.statistics
         WHERE table_schema = DATABASE()
           AND table_name = p_nome_tabela
           AND index_name = p_nome_indice;

        IF v_colunas_existentes <> v_colunas_normalizadas THEN
            SET v_mensagem = CONCAT('Indice existente com definicao diferente: ', p_nome_indice);
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_mensagem;
        END IF;
    ELSE
        -- Evita duplicar PK, UNIQUE ou indice criado diretamente no CREATE,
        -- mesmo quando o nome do indice existente e diferente.
        SELECT COUNT(*)
          INTO v_indice_equivalente
          FROM (
                SELECT index_name,
                       GROUP_CONCAT(column_name ORDER BY seq_in_index SEPARATOR ',') AS colunas
                  FROM information_schema.statistics
                 WHERE table_schema = DATABASE()
                   AND table_name = p_nome_tabela
                 GROUP BY index_name
          ) AS indices_existentes
         WHERE indices_existentes.colunas = v_colunas_normalizadas;

        IF v_indice_equivalente = 0 THEN
            SET @sql_indice = CONCAT(
                'CREATE INDEX `', p_nome_indice,
                '` ON `', p_nome_tabela,
                '` (', v_colunas_sql, ')'
            );

            PREPARE stmt_indice FROM @sql_indice;
            EXECUTE stmt_indice;
            DEALLOCATE PREPARE stmt_indice;
        END IF;
    END IF;
END$$

-- ============================================================================
-- 1. GAMIFICACAO E HISTORICOS DO ESTUDANTE
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_historico_xp_aluno_data',
    'tbl_historico_xp',
    'id_aluno, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_historico_acao_aluno_codigo_data',
    'tbl_historico_acao_aluno',
    'id_aluno, codigo_acao, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_regra_conquista_acao_ativa',
    'tbl_regra_conquista',
    'codigo_acao, ativa'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_historico_pomodoro_aluno_tarefa_data',
    'tbl_historico_pomodoro',
    'id_aluno, id_tarefa, data_hora'
)$$

-- ============================================================================
-- 2. ROTINA DO ESTUDANTE: COMPROMISSOS, TAREFAS E DIARIO
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_est_compromisso_aluno_data',
    'tbl_compromisso',
    'id_aluno, data_e_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_etapa_compromisso_concluida',
    'tbl_etapa_tarefa',
    'id_compromisso, concluida'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_tarefa_aluno_status',
    'tbl_tarefa',
    'id_aluno, id_status_tarefa'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_pomodoro_tarefa_config',
    'tbl_pomodoro_tarefa',
    'id_tarefa, id_pomodoro'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_diario_aluno_data',
    'tbl_diario',
    'id_aluno, data_hora_registro'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_foto_diario_diario_foto',
    'tbl_foto_diario',
    'id_diario, id_foto'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_favorita_aluno_musica',
    'tbl_aluno_musica_favorita',
    'id_aluno, id_musica'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_anotacao_aluno_atualizacao',
    'tbl_anotacao',
    'id_aluno, ultima_atualizacao'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_aluno_exercicio_aluno_data',
    'tbl_aluno_exercicio',
    'id_aluno, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_peca_capivara_conjunto_categoria',
    'tbl_peca_capivara',
    'id_conjunto_capivara, id_categoria_peca'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_notificacao_aluno_data',
    'tbl_notificacao',
    'id_aluno, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_est_notificacao_aluno_lida_data',
    'tbl_notificacao',
    'id_aluno, lida, data_hora'
)$$

-- ============================================================================
-- 3. CADASTROS E ESTRUTURA DA INSTITUICAO
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_cidade_estado_nome',
    'tbl_cidade',
    'id_estado, nome'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_funcionario_instituicao_ativo',
    'tbl_funcionario_instituicao',
    'id_instituicao, ativo, id_funcionario'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_curso_instituicao_tipo',
    'tbl_curso',
    'id_instituicao, id_tipo_curso'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_materia_instituicao_nome_ativa',
    'tbl_materia',
    'id_instituicao, nome, ativa'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_materia_curso_curso_materia',
    'tbl_materia_curso',
    'id_curso, id_materia'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_turma_curso_nome_ativa',
    'tbl_turma',
    'id_curso, nome, ativa'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_sala_instituicao_nome_ativa',
    'tbl_sala',
    'id_instituicao, nome, ativa'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_materia_turma_turma_horario',
    'tbl_materia_turma',
    'id_turma, horario_inicio, horario_fim'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_dia_materia_grade',
    'tbl_dia_materia',
    'id_materia_turma, id_dia_semana'
)$$

-- ============================================================================
-- 4. EVENTOS, COMUNICADOS E INTERACOES
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_evento_instituicao_data_hora',
    'tbl_evento',
    'id_instituicao, data_evento, horario_inicio'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_comunicado_instituicao_data_hora',
    'tbl_comunicado',
    'id_instituicao, data_comunicado, horario_inicio'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_rede_apoio_categoria_nome',
    'tbl_rede_de_apoio',
    'id_categoria_rede_apoio, nome'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_instituicao_rede_apoio_ativa',
    'tbl_instituicao_rede_apoio',
    'id_instituicao, ativa, id_rede_de_apoio'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_comentario_comunicado_data',
    'tbl_comentario',
    'id_comunicado, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_comentario_pai_data',
    'tbl_comentario',
    'id_comentario_pai, data_hora'
)$$

-- ============================================================================
-- 5. DENUNCIAS E CHAT DE ACOLHIMENTO
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_denuncia_instituicao_data',
    'tbl_denuncia',
    'id_instituicao, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_historico_denuncia_data',
    'tbl_historico_status_denuncia',
    'id_denuncia, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_chat_mensagem_data',
    'tbl_mensagem_chat',
    'id_chat_anonimo, data_hora'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_auditoria_denuncia_data',
    'tbl_auditoria_denuncia',
    'id_denuncia, criado_em'
)$$

-- ============================================================================
-- 6. VINCULOS, PARTICIPACOES E LEITURAS
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_turma_codigo_ativo_expira',
    'tbl_turma_codigo_acesso',
    'id_turma, ativo, expira_em, criado_em'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_evento_participacao_aluno_status',
    'tbl_evento_participacao',
    'id_aluno, status, id_evento'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_evento_turma_turma_evento',
    'tbl_evento_turma',
    'id_turma, id_evento'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_comunicado_leitura_aluno',
    'tbl_comunicado_leitura',
    'id_aluno, id_comunicado'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_comunicado_sala_sala',
    'tbl_comunicado_sala',
    'id_sala, id_comunicado'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_matricula_tarefa_matricula_data',
    'tbl_matricula_tarefa',
    'id_matricula, data_referencia'
)$$

-- ============================================================================
-- 7. DIARIO V4.1: FILTROS, INSTITUICAO E MARCA-PAGINAS
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_diario_aluno_instituicao_data',
    'tbl_diario',
    'id_aluno, id_instituicao, data_hora_registro'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_diario_aluno_humor_data',
    'tbl_diario',
    'id_aluno, id_humor, data_hora_registro'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_diario_aluno_marcado_data',
    'tbl_diario',
    'id_aluno, marca_pagina, data_hora_registro'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_diario_aluno_marcado_cor_data',
    'tbl_diario',
    'id_aluno, marca_pagina, cor_marca_pagina, data_hora_registro'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_diario_aluno_marcado_nome_cor_data',
    'tbl_diario',
    'id_aluno, marca_pagina, nome_marca_pagina, cor_marca_pagina, data_hora_registro'
)$$

-- ============================================================================
-- 8. MERCADO PAGO: PAGAMENTOS E WEBHOOKS
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_evento_pagamento_mp_id',
    'tbl_evento_pagamento',
    'id_pagamento_mercado_pago'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_evento_pagamento_aluno_status_data',
    'tbl_evento_pagamento',
    'id_aluno, status, criado_em'
)$$

CALL sp_criar_indice_se_ausente(
    'idx_evento_pagamento_webhook_status_data',
    'tbl_evento_pagamento_webhook',
    'status_processamento, recebido_em'
)$$

-- ============================================================================
-- 9. MODERACAO INSTITUCIONAL
-- ============================================================================
CALL sp_criar_indice_se_ausente(
    'idx_reporte_comentario_instituicao_fila',
    'tbl_reporte_comentario_instituicao',
    'id_instituicao, status_moderacao, criado_em'
)$$

-- ============================================================================
-- FIM | 50 DEFINICOES SOLICITADAS
-- A procedure ignora indices equivalentes ja criados pelo CREATE.
-- ============================================================================

DROP PROCEDURE sp_criar_indice_se_ausente$$

DELIMITER ;

-- ============================================================================
-- BLOOM | FUNCTIONS CONSOLIDADAS - AUTENTICACAO + ESTUDANTE + INSTITUICAO
-- Banco: db_senai_bloom
-- Compatibilidade: MySQL 8.0.16 ou superior
--
-- OBJETIVO
-- 1. Calcular nivel e progresso da gamificacao do estudante.
-- 2. Consultar conquistas e pecas desbloqueadas da Capivara.
-- 3. Validar preferencias e horario de silencio das notificacoes.
-- 4. Calcular o percentual de conclusao das tarefas Pomodoro.
-- 5. Verificar se um funcionario possui vinculo ativo com uma instituicao.
--
-- ORDEM DE EXECUCAO
-- 1. db_Bloom_Creates.sql
-- 2. db_Bloom_Inserts.sql
-- 3. db_Bloom_Functions.sql (este arquivo)
--
-- OBSERVACOES
-- - O arquivo pode ser executado novamente: cada funcao e removida e recriada.
-- - As funcoes de gamificacao respeitam o limite de 100 niveis e 495.000 XP.
-- - As consultas usam somente tabelas e colunas presentes no CREATE consolidado.
-- - A API de autenticacao nao depende de funcoes SQL neste conjunto.
-- ============================================================================

USE db_senai_bloom;
DELIMITER $$

-- ============================================================================
-- 1. GAMIFICACAO | NIVEL A PARTIR DO XP ACUMULADO
-- Nivel 2: 100 XP | Nivel 3: 300 XP | Nivel 4: 600 XP | Nivel 100: 495.000 XP
-- ============================================================================
DROP FUNCTION IF EXISTS fn_nivel_por_xp$$
CREATE FUNCTION fn_nivel_por_xp(
    p_xp BIGINT
)
RETURNS INT
DETERMINISTIC
NO SQL
BEGIN
    DECLARE v_xp BIGINT DEFAULT 0;
    DECLARE v_nivel INT DEFAULT 1;

    SET v_xp = GREATEST(COALESCE(p_xp, 0), 0);

    IF v_xp >= 495000 THEN
        RETURN 100;
    END IF;

    SET v_nivel = FLOOR(
        (1 + SQRT(1 + (8 * v_xp / 100))) / 2
    );

    RETURN GREATEST(1, LEAST(v_nivel, 100));
END$$

-- ============================================================================
-- 2. GAMIFICACAO | XP RESTANTE PARA O PROXIMO NIVEL
-- Retorna zero quando o estudante ja alcancou o nivel maximo.
-- ============================================================================
DROP FUNCTION IF EXISTS fn_xp_para_proximo_nivel$$
CREATE FUNCTION fn_xp_para_proximo_nivel(
    p_xp BIGINT
)
RETURNS BIGINT
DETERMINISTIC
NO SQL
BEGIN
    DECLARE v_xp BIGINT DEFAULT 0;
    DECLARE v_nivel INT DEFAULT 1;
    DECLARE v_xp_proximo_nivel BIGINT DEFAULT 0;

    SET v_xp = GREATEST(COALESCE(p_xp, 0), 0);

    IF v_xp >= 495000 THEN
        RETURN 0;
    END IF;

    SET v_nivel = fn_nivel_por_xp(v_xp);
    SET v_xp_proximo_nivel = (100 * (v_nivel + 1) * v_nivel) / 2;

    RETURN GREATEST(v_xp_proximo_nivel - v_xp, 0);
END$$

-- ============================================================================
-- 3. GAMIFICACAO | PERCENTUAL DE PROGRESSO DENTRO DO NIVEL ATUAL
-- ============================================================================
DROP FUNCTION IF EXISTS fn_percentual_proximo_nivel$$
CREATE FUNCTION fn_percentual_proximo_nivel(
    p_xp BIGINT
)
RETURNS DECIMAL(5,2)
DETERMINISTIC
NO SQL
BEGIN
    DECLARE v_xp BIGINT DEFAULT 0;
    DECLARE v_nivel INT DEFAULT 1;
    DECLARE v_xp_inicio_nivel BIGINT DEFAULT 0;
    DECLARE v_xp_proximo_nivel BIGINT DEFAULT 0;
    DECLARE v_percentual DECIMAL(5,2) DEFAULT 0.00;

    SET v_xp = GREATEST(COALESCE(p_xp, 0), 0);

    IF v_xp >= 495000 THEN
        RETURN 100.00;
    END IF;

    SET v_nivel = fn_nivel_por_xp(v_xp);
    SET v_xp_inicio_nivel = (100 * v_nivel * (v_nivel - 1)) / 2;
    SET v_xp_proximo_nivel = (100 * (v_nivel + 1) * v_nivel) / 2;

    SET v_percentual = (
        (v_xp - v_xp_inicio_nivel) /
        (v_xp_proximo_nivel - v_xp_inicio_nivel)
    ) * 100;

    RETURN LEAST(100.00, GREATEST(0.00, ROUND(v_percentual, 2)));
END$$

-- ============================================================================
-- 4. CONQUISTAS | VERIFICA SE O ALUNO JA CONCLUIU UMA CONQUISTA
-- Retorna 1 quando data_conclusao esta preenchida; caso contrario, 0.
-- ============================================================================
DROP FUNCTION IF EXISTS fn_aluno_tem_conquista$$
CREATE FUNCTION fn_aluno_tem_conquista(
    p_id_aluno INT,
    p_id_conquista INT
)
RETURNS TINYINT
READS SQL DATA
BEGIN
    DECLARE v_concluida TINYINT DEFAULT 0;

    SELECT EXISTS (
        SELECT 1
        FROM tbl_aluno_conquista
        WHERE id_aluno = p_id_aluno
          AND id_conquista = p_id_conquista
          AND data_conclusao IS NOT NULL
    )
    INTO v_concluida;

    RETURN v_concluida;
END$$

-- ============================================================================
-- 5. CAPIVARA | VERIFICA SE UMA PECA FOI DESBLOQUEADA PELO ALUNO
-- ============================================================================
DROP FUNCTION IF EXISTS fn_peca_capivara_desbloqueada$$
CREATE FUNCTION fn_peca_capivara_desbloqueada(
    p_id_aluno INT,
    p_id_peca_capivara INT
)
RETURNS TINYINT
READS SQL DATA
BEGIN
    DECLARE v_disponivel TINYINT DEFAULT 0;

    SELECT EXISTS (
        SELECT 1
        FROM tbl_aluno_peca_desbloqueada
        WHERE id_aluno = p_id_aluno
          AND id_peca_capivara = p_id_peca_capivara
    )
    INTO v_disponivel;

    RETURN v_disponivel;
END$$

-- ============================================================================
-- 6. NOTIFICACOES | VERIFICA SE O HORARIO DE SILENCIO ESTA ATIVO
-- Tambem trata intervalos que atravessam a meia-noite (ex.: 22:00 ate 07:00).
-- ============================================================================
DROP FUNCTION IF EXISTS fn_horario_silencio_ativo$$
CREATE FUNCTION fn_horario_silencio_ativo(
    p_id_aluno INT,
    p_hora TIME
)
RETURNS TINYINT
READS SQL DATA
BEGIN
    DECLARE v_horario_ativo TINYINT DEFAULT 0;
    DECLARE v_horario_inicio TIME DEFAULT NULL;
    DECLARE v_horario_fim TIME DEFAULT NULL;
    DECLARE v_registro_encontrado TINYINT DEFAULT 1;
    DECLARE v_silencio TINYINT DEFAULT 0;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_registro_encontrado = 0;

    IF p_id_aluno IS NULL OR p_hora IS NULL THEN
        RETURN 0;
    END IF;

    SELECT
        horario_silencio_ativo,
        horario_silencio_inicio,
        horario_silencio_fim
    INTO
        v_horario_ativo,
        v_horario_inicio,
        v_horario_fim
    FROM tbl_preferencia_aluno
    WHERE id_aluno = p_id_aluno
    LIMIT 1;

    IF v_registro_encontrado = 0
       OR v_horario_ativo <> 1
       OR v_horario_inicio IS NULL
       OR v_horario_fim IS NULL
       OR v_horario_inicio = v_horario_fim
    THEN
        RETURN 0;
    END IF;

    IF v_horario_inicio < v_horario_fim THEN
        IF p_hora >= v_horario_inicio
           AND p_hora < v_horario_fim
        THEN
            SET v_silencio = 1;
        END IF;
    ELSE
        IF p_hora >= v_horario_inicio
           OR p_hora < v_horario_fim
        THEN
            SET v_silencio = 1;
        END IF;
    END IF;

    RETURN v_silencio;
END$$

-- ============================================================================
-- 7. NOTIFICACOES | VERIFICA AS PREFERENCIAS E O HORARIO DE SILENCIO
-- Categorias aceitas: CONQUISTAS, TITULOS, SKINS, TAREFAS, AVALIACAO_DIA,
-- EXERCICIOS, POMODORO, COMUNICADOS e EVENTOS.
-- Se ainda nao existir preferencia cadastrada, aplica os padroes habilitados.
-- ============================================================================
DROP FUNCTION IF EXISTS fn_notificacao_permitida$$
CREATE FUNCTION fn_notificacao_permitida(
    p_id_aluno INT,
    p_tipo_notificacao VARCHAR(30),
    p_hora TIME
)
RETURNS TINYINT
READS SQL DATA
BEGIN
    DECLARE v_receber_notificacoes TINYINT DEFAULT 1;
    DECLARE v_notif_conquistas TINYINT DEFAULT 1;
    DECLARE v_notif_titulos TINYINT DEFAULT 1;
    DECLARE v_notif_skins TINYINT DEFAULT 1;
    DECLARE v_notif_tarefas TINYINT DEFAULT 1;
    DECLARE v_notif_avaliacao_dia TINYINT DEFAULT 1;
    DECLARE v_notif_exercicios TINYINT DEFAULT 1;
    DECLARE v_notif_pomodoro TINYINT DEFAULT 1;
    DECLARE v_notif_comunicados TINYINT DEFAULT 1;
    DECLARE v_notif_eventos TINYINT DEFAULT 1;
    DECLARE v_notificacao_categoria TINYINT DEFAULT 0;
    DECLARE v_registro_encontrado TINYINT DEFAULT 1;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_registro_encontrado = 0;

    IF p_id_aluno IS NULL
       OR p_tipo_notificacao IS NULL
       OR p_hora IS NULL
    THEN
        RETURN 0;
    END IF;

    SELECT
        receber_notificacoes,
        notif_conquistas,
        notif_titulos,
        notif_skins,
        notif_tarefas,
        notif_avaliacao_dia,
        notif_exercicios,
        notif_pomodoro,
        notif_comunicados,
        notif_eventos
    INTO
        v_receber_notificacoes,
        v_notif_conquistas,
        v_notif_titulos,
        v_notif_skins,
        v_notif_tarefas,
        v_notif_avaliacao_dia,
        v_notif_exercicios,
        v_notif_pomodoro,
        v_notif_comunicados,
        v_notif_eventos
    FROM tbl_preferencia_aluno
    WHERE id_aluno = p_id_aluno
    LIMIT 1;

    IF v_registro_encontrado = 0 THEN
        SET v_receber_notificacoes = 1;
        SET v_notif_conquistas = 1;
        SET v_notif_titulos = 1;
        SET v_notif_skins = 1;
        SET v_notif_tarefas = 1;
        SET v_notif_avaliacao_dia = 1;
        SET v_notif_exercicios = 1;
        SET v_notif_pomodoro = 1;
        SET v_notif_comunicados = 1;
        SET v_notif_eventos = 1;
    END IF;

    SET v_notificacao_categoria = CASE UPPER(TRIM(p_tipo_notificacao))
        WHEN 'CONQUISTAS' THEN v_notif_conquistas
        WHEN 'TITULOS' THEN v_notif_titulos
        WHEN 'SKINS' THEN v_notif_skins
        WHEN 'TAREFAS' THEN v_notif_tarefas
        WHEN 'AVALIACAO_DIA' THEN v_notif_avaliacao_dia
        WHEN 'EXERCICIOS' THEN v_notif_exercicios
        WHEN 'POMODORO' THEN v_notif_pomodoro
        WHEN 'COMUNICADOS' THEN v_notif_comunicados
        WHEN 'EVENTOS' THEN v_notif_eventos
        ELSE 0
    END;

    IF v_receber_notificacoes <> 1
       OR v_notificacao_categoria <> 1
    THEN
        RETURN 0;
    END IF;

    IF fn_horario_silencio_ativo(p_id_aluno, p_hora) = 1 THEN
        RETURN 0;
    END IF;

    RETURN 1;
END$$

-- ============================================================================
-- 8. POMODORO | PERCENTUAL DOS CICLOS CONCLUIDOS DA TAREFA
-- Retorna NULL quando a tarefa nao existe ou nao pertence ao aluno informado.
-- ============================================================================
DROP FUNCTION IF EXISTS fn_percentual_pomodoro$$
CREATE FUNCTION fn_percentual_pomodoro(
    p_id_tarefa INT,
    p_id_aluno INT
)
RETURNS DECIMAL(5,2)
READS SQL DATA
BEGIN
    DECLARE v_ciclos_totais INT DEFAULT 0;
    DECLARE v_ciclos_concluidos INT DEFAULT 0;
    DECLARE v_registro_encontrado TINYINT DEFAULT 1;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_registro_encontrado = 0;

    IF p_id_tarefa IS NULL OR p_id_aluno IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT
        ciclos_totais,
        ciclos_concluidos
    INTO
        v_ciclos_totais,
        v_ciclos_concluidos
    FROM tbl_tarefa
    WHERE id = p_id_tarefa
      AND id_aluno = p_id_aluno
    LIMIT 1;

    IF v_registro_encontrado = 0 THEN
        RETURN NULL;
    END IF;

    IF v_ciclos_totais <= 0 THEN
        RETURN 0.00;
    END IF;

    RETURN LEAST(
        100.00,
        GREATEST(
            0.00,
            ROUND((GREATEST(v_ciclos_concluidos, 0) * 100.0) / v_ciclos_totais, 2)
        )
    );
END$$

-- ============================================================================
-- 9. INSTITUICAO | VERIFICA SE O FUNCIONARIO POSSUI VINCULO ATIVO
-- Vínculos desativados nao sao considerados validos.
-- ============================================================================
DROP FUNCTION IF EXISTS fn_funcionario_vinculado_instituicao$$
CREATE FUNCTION fn_funcionario_vinculado_instituicao(
    p_id_funcionario INT,
    p_id_instituicao INT
)
RETURNS TINYINT
READS SQL DATA
BEGIN
    RETURN EXISTS (
        SELECT 1
        FROM tbl_funcionario_instituicao AS vinculo
        WHERE vinculo.id_funcionario = p_id_funcionario
          AND vinculo.id_instituicao = p_id_instituicao
          AND vinculo.ativo = 1
    );
END$$

DELIMITER ;

-- ============================================================================
-- FIM DO ARQUIVO | TOTAL: 9 FUNCTIONS
-- ============================================================================

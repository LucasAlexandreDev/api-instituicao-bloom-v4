-- ============================================================================
-- BLOOM | PROCEDURES CONSOLIDADAS - AUTENTICACAO + ESTUDANTE + INSTITUICAO + CHATBOT
-- Banco: db_senai_bloom
-- Compatibilidade: MySQL 8.0.16 ou superior
--
-- ORDEM DE EXECUCAO
-- 1. db_Bloom_Creates.sql
-- 2. db_Bloom_Inserts.sql
-- 3. db_Bloom_Functions.sql
-- 4. db_Bloom_Indexes.sql
-- 5. db_Bloom_Procedures.sql (este arquivo)
--
-- PRINCIPIOS
-- - O arquivo pode ser reaplicado: cada procedure e removida antes de recriada.
-- - Operacoes com varias tabelas usam transacao e rollback em caso de erro.
-- - Rotinas institucionais verificam a instituicao vinculada ao usuario.
-- - A API deve validar identidade e permissao antes de executar as rotinas.
-- - Codigos de acesso sao recebidos como HMAC-SHA256; nunca guardar codigo puro.
-- - O chatbot chama o provedor externo na API; o banco apenas persiste mensagens,
--   execucoes e registros de moderacao.
-- - Os snapshots institucionais recebem valores agregados; nao armazenam dados
--   individuais de bem-estar dos estudantes.
-- - As rotinas de diario mantem os parametros usados pela API Estudante atual.
-- - Os arquivos enviados devem ser armazenados no Blob antes de persistir os IDs
--   de tbl_midia ou as referencias internas de evidencias.
-- ============================================================================

-- Compatibilidade: CREATE_CONSOLIDADO_BLOOM_V4.sql e FUNCTIONS_CONSOLIDADAS_BLOOM_V4.sql.
-- MySQL 8.0.16 ou superior.
-- As rotinas de biometria e Mercado Pago usam DAOs transacionais nas APIs V4;
-- este arquivo nao armazena chaves privadas, credenciais do provedor nem chama servicos externos.
-- Eventos pagos nao podem ser inscritos/cancelados pelas rotinas genericas: o fluxo
-- deve passar pela API de Instituicao V4, que valida o pagamento e a politica de reembolso.

USE db_senai_bloom;
DELIMITER $$

-- ============================================================================
-- 1. AUTENTICACAO
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_cadastrar_aluno$$
CREATE PROCEDURE sp_cadastrar_aluno(
    IN param_nome VARCHAR(150),
    IN param_email VARCHAR(254),
    IN param_senha_hash VARCHAR(255)
)
BEGIN
    DECLARE id_novo_usuario INT;
    DECLARE id_perfil_aluno INT DEFAULT NULL;
    DECLARE id_login_padrao INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT id
      INTO id_perfil_aluno
      FROM tbl_tipo_perfil
     WHERE LOWER(TRIM(nome)) = 'aluno'
     LIMIT 1;

    SELECT id
      INTO id_login_padrao
      FROM tbl_tipo_login
     WHERE LOWER(TRIM(tipo)) = 'padrao'
     LIMIT 1;

    IF id_perfil_aluno IS NULL OR id_login_padrao IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Perfil Aluno ou tipo de login Padrao nao cadastrado.';
    END IF;

    IF param_nome IS NULL OR TRIM(param_nome) = '' OR
       param_email IS NULL OR TRIM(param_email) = '' OR
       param_senha_hash IS NULL OR param_senha_hash = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nome, e-mail e hash da senha sao obrigatorios.';
    END IF;

    INSERT INTO tbl_usuario (
        nome,
        email,
        data_de_cadastro,
        status_conta,
        id_tipo_perfil
    ) VALUES (
        TRIM(param_nome),
        LOWER(TRIM(param_email)),
        CURDATE(),
        1,
        id_perfil_aluno
    );

    SET id_novo_usuario = LAST_INSERT_ID();

    INSERT INTO tbl_credencial (
        id_usuario,
        id_tipo_login,
        senha_hash,
        id_provedor_externo,
        criado_em
    ) VALUES (
        id_novo_usuario,
        id_login_padrao,
        param_senha_hash,
        NULL,
        NOW()
    );

    INSERT INTO tbl_aluno (
        id_usuario,
        sequencia_atual_login,
        melhor_sequencia_login,
        total_de_registros
    ) VALUES (
        id_novo_usuario,
        0,
        0,
        0
    );

    COMMIT;

    SELECT id_novo_usuario AS id_usuario;
END$$

DROP PROCEDURE IF EXISTS sp_primeiro_acesso_funcionario$$
CREATE PROCEDURE sp_primeiro_acesso_funcionario(
    IN param_id_usuario INT,
    IN param_senha_hash VARCHAR(255),
    IN param_id_cargo INT,
    IN param_url_foto VARCHAR(255)
)
BEGIN
    DECLARE id_login_padrao INT DEFAULT NULL;
    DECLARE id_perfil_funcionario INT DEFAULT NULL;
    DECLARE id_perfil_usuario INT DEFAULT NULL;
    DECLARE status_conta_usuario TINYINT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF param_id_usuario IS NULL OR param_id_usuario <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ID de usuario invalido para primeiro acesso.';
    END IF;

    IF param_id_cargo IS NULL OR param_id_cargo <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ID de cargo invalido para primeiro acesso.';
    END IF;

    IF param_url_foto IS NULL OR TRIM(param_url_foto) = '' OR CHAR_LENGTH(param_url_foto) > 255 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A URL da foto do funcionario e obrigatoria e deve possuir ate 255 caracteres.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM tbl_cargo WHERE id = param_id_cargo AND ativo = 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cargo informado nao cadastrado ou inativo.';
    END IF;

    START TRANSACTION;

    SELECT id
      INTO id_login_padrao
      FROM tbl_tipo_login
     WHERE LOWER(TRIM(tipo)) = 'padrao'
     LIMIT 1;

    SELECT id
      INTO id_perfil_funcionario
      FROM tbl_tipo_perfil
     WHERE LOWER(TRIM(nome)) = 'funcionario'
     LIMIT 1;

    SELECT id_tipo_perfil, status_conta
      INTO id_perfil_usuario, status_conta_usuario
      FROM tbl_usuario
     WHERE id = param_id_usuario
     FOR UPDATE;

    IF id_login_padrao IS NULL OR id_perfil_funcionario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Perfil Funcionario ou tipo de login Padrao nao cadastrado.';
    END IF;

    IF id_perfil_usuario IS NULL OR id_perfil_usuario <> id_perfil_funcionario THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Usuario inexistente ou sem perfil Funcionario.';
    END IF;

    IF status_conta_usuario <> 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A conta do funcionario nao esta pendente de primeiro acesso.';
    END IF;

    IF param_senha_hash IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A senha deve ser definida pelo fluxo de primeiro acesso.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM tbl_credencial
         WHERE id_usuario = param_id_usuario
           AND id_tipo_login = id_login_padrao
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Credencial convencional ja provisionada para o funcionario.';
    END IF;

    IF EXISTS (SELECT 1 FROM tbl_funcionario WHERE id_usuario = param_id_usuario) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Perfil de funcionario ja provisionado.';
    END IF;

    INSERT INTO tbl_credencial (
        id_usuario, id_tipo_login, senha_hash, id_provedor_externo, criado_em
    ) VALUES (
        param_id_usuario, id_login_padrao, NULL, NULL, NOW()
    );

    INSERT INTO tbl_funcionario (
        id_usuario, id_cargo, url_foto
    ) VALUES (
        param_id_usuario, param_id_cargo, TRIM(param_url_foto)
    );

    COMMIT;

    SELECT param_id_usuario AS id_usuario;
END$$

DROP PROCEDURE IF EXISTS sp_redefinir_senha_segura$$
CREATE PROCEDURE sp_redefinir_senha_segura(
    IN param_id_usuario INT,
    IN param_nova_senha_hash VARCHAR(255),
    IN param_codigo_recuperacao VARCHAR(255)
)
BEGIN
    DECLARE id_login_padrao INT DEFAULT NULL;
    DECLARE id_perfil_funcionario INT DEFAULT NULL;
    DECLARE id_perfil_usuario INT DEFAULT NULL;
    DECLARE status_conta_usuario TINYINT DEFAULT NULL;
    DECLARE quantidade_atualizada INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT id
      INTO id_login_padrao
      FROM tbl_tipo_login
     WHERE LOWER(TRIM(tipo)) = 'padrao'
     LIMIT 1;

    SELECT id
      INTO id_perfil_funcionario
      FROM tbl_tipo_perfil
     WHERE LOWER(TRIM(nome)) = 'funcionario'
     LIMIT 1;

    SELECT id_tipo_perfil, status_conta
      INTO id_perfil_usuario, status_conta_usuario
      FROM tbl_usuario
     WHERE id = param_id_usuario
     FOR UPDATE;

    IF id_login_padrao IS NULL OR id_perfil_funcionario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Tipo de login Padrao ou perfil Funcionario nao cadastrado.';
    END IF;

    IF id_perfil_usuario IS NULL OR status_conta_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Usuario nao encontrado.';
    END IF;

    IF status_conta_usuario NOT IN (0, 1) OR
       (status_conta_usuario = 0 AND id_perfil_usuario <> id_perfil_funcionario) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Conta nao elegivel para redefinicao de senha.';
    END IF;

    IF param_nova_senha_hash IS NULL OR param_nova_senha_hash = '' OR
       param_codigo_recuperacao IS NULL OR param_codigo_recuperacao = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Novo hash de senha e token de recuperacao sao obrigatorios.';
    END IF;

    UPDATE tbl_credencial
       SET senha_hash = param_nova_senha_hash
     WHERE id_usuario = param_id_usuario
       AND id_tipo_login = id_login_padrao;

    SET quantidade_atualizada = ROW_COUNT();

    IF quantidade_atualizada = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Credencial convencional nao encontrada.';
    END IF;

    UPDATE tbl_recuperacao_senha
       SET usado_em = NOW()
     WHERE id_usuario = param_id_usuario
       AND codigo_hash = param_codigo_recuperacao
       AND usado_em IS NULL
       AND expira_em > NOW();

    SET quantidade_atualizada = ROW_COUNT();

    IF quantidade_atualizada = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Token de redefinicao invalido, expirado ou ja utilizado.';
    END IF;

    -- Ativa somente o funcionario que concluiu o primeiro acesso com token valido
    IF status_conta_usuario = 0 AND id_perfil_usuario = id_perfil_funcionario THEN
        UPDATE tbl_usuario
           SET status_conta = 1
         WHERE id = param_id_usuario
           AND status_conta = 0;
    END IF;

    -- Invalida outras solicitacoes pendentes do mesmo usuario
    UPDATE tbl_recuperacao_senha
       SET usado_em = NOW()
     WHERE id_usuario = param_id_usuario
       AND codigo_hash <> param_codigo_recuperacao
       AND usado_em IS NULL;

    COMMIT;
END$$

-- ============================================================================
-- 2. API DE ESTUDANTE: DIARIO, COMPROMISSOS, POMODORO E GAMIFICACAO
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_criar_diario$$
CREATE PROCEDURE sp_criar_diario(
    IN p_data_hora_registro DATETIME,
    IN p_relato_do_dia TEXT,
    IN p_audio_url VARCHAR(255),
    IN p_id_aluno INT,
    IN p_id_humor TINYINT,
    IN p_marca_pagina TINYINT,
    IN p_nome_marca_pagina VARCHAR(80),
    IN p_cor_marca_pagina VARCHAR(30),
    IN p_id_instituicao INT,
    IN p_fotos JSON,
    IN p_fatores JSON
)
BEGIN
    DECLARE v_id_diario INT DEFAULT NULL;
    DECLARE v_id_foto INT DEFAULT NULL;
    DECLARE v_indice INT DEFAULT 0;
    DECLARE v_total INT DEFAULT 0;
    DECLARE v_url_foto VARCHAR(255) DEFAULT NULL;
    DECLARE v_id_fator INT DEFAULT NULL;
    DECLARE v_nome_marca_pagina VARCHAR(80) DEFAULT NULL;
    DECLARE v_cor_marca_pagina VARCHAR(30) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_id_aluno IS NULL OR p_id_aluno <= 0 OR p_id_humor IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante e humor sao obrigatorios.';
    END IF;

    IF p_marca_pagina IS NULL OR p_marca_pagina NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O campo marca_pagina deve ser 0 ou 1.';
    END IF;

    IF p_marca_pagina = 1 THEN
        SET v_nome_marca_pagina = NULLIF(TRIM(p_nome_marca_pagina), '');
        SET v_cor_marca_pagina = LOWER(TRIM(p_cor_marca_pagina));

        IF v_nome_marca_pagina IS NULL OR v_cor_marca_pagina IS NULL OR v_cor_marca_pagina NOT IN
            ('verde', 'lavanda', 'terra-cota', 'lago', 'ambar', 'rosa') THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Marca-pagina exige nome e uma das seis cores permitidas.';
        END IF;
    END IF;

    IF p_id_instituicao IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM tbl_matricula
         WHERE id_aluno = p_id_aluno
           AND id_instituicao = p_id_instituicao
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O estudante nao possui matricula ativa na instituicao informada.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_humor
         WHERE id = p_id_humor
           AND ativo = 1
           AND codigo IN ('muito_bem', 'bem', 'normal', 'nao_muito_bem', 'sobrecarregado')
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Humor selecionado nao esta entre as cinco opcoes permitidas.';
    END IF;

    IF p_fotos IS NOT NULL AND JSON_TYPE(p_fotos) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A lista de fotos deve ser um array JSON.';
    END IF;

    IF p_fatores IS NOT NULL AND JSON_TYPE(p_fatores) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A lista de fatores deve ser um array JSON.';
    END IF;

    START TRANSACTION;

    INSERT INTO tbl_diario (
        data_hora_registro, relato_do_dia, audio_url, id_aluno, id_humor,
        marca_pagina, nome_marca_pagina, cor_marca_pagina, id_instituicao
    ) VALUES (
        COALESCE(p_data_hora_registro, NOW()), p_relato_do_dia, p_audio_url,
        p_id_aluno, p_id_humor, p_marca_pagina, v_nome_marca_pagina,
        v_cor_marca_pagina, p_id_instituicao
    );

    SET v_id_diario = LAST_INSERT_ID();

    IF p_fotos IS NOT NULL THEN
        SET v_total = JSON_LENGTH(p_fotos);
        SET v_indice = 0;

        WHILE v_indice < v_total DO
            SET v_url_foto = JSON_UNQUOTE(JSON_EXTRACT(p_fotos, CONCAT('$[', v_indice, ']')));

            IF v_url_foto IS NOT NULL AND TRIM(v_url_foto) <> '' THEN
                IF CHAR_LENGTH(v_url_foto) > 255 THEN
                    SIGNAL SQLSTATE '45000'
                        SET MESSAGE_TEXT = 'A URL de uma foto excede 255 caracteres.';
                END IF;

                INSERT INTO tbl_foto (url_foto) VALUES (TRIM(v_url_foto));
                SET v_id_foto = LAST_INSERT_ID();

                INSERT INTO tbl_foto_diario (id_foto, id_diario)
                VALUES (v_id_foto, v_id_diario);
            END IF;

            SET v_indice = v_indice + 1;
        END WHILE;
    END IF;

    IF p_fatores IS NOT NULL THEN
        SET v_total = JSON_LENGTH(p_fatores);
        SET v_indice = 0;

        WHILE v_indice < v_total DO
            SET v_id_fator = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_fatores, CONCAT('$[', v_indice, ']'))) AS UNSIGNED);

            IF v_id_fator IS NULL OR NOT EXISTS (
                SELECT 1 FROM tbl_fator_impacto WHERE id = v_id_fator AND ativo = 1
            ) THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'Um fator de impacto nao existe ou esta inativo.';
            END IF;

            INSERT IGNORE INTO tbl_diario_fator_impacto (id_diario, id_fator_impacto)
            VALUES (v_id_diario, v_id_fator);

            SET v_indice = v_indice + 1;
        END WHILE;
    END IF;

    COMMIT;
    SELECT v_id_diario AS id_diario;
END$$

DROP PROCEDURE IF EXISTS sp_atualizar_diario$$
CREATE PROCEDURE sp_atualizar_diario(
    IN p_id_diario INT,
    IN p_id_aluno INT,
    IN p_data_hora_registro DATETIME,
    IN p_relato_do_dia TEXT,
    IN p_audio_url VARCHAR(255),
    IN p_id_humor TINYINT,
    IN p_marca_pagina TINYINT,
    IN p_nome_marca_pagina VARCHAR(80),
    IN p_cor_marca_pagina VARCHAR(30),
    IN p_id_instituicao INT,
    IN p_fotos JSON,
    IN p_fatores JSON
)
BEGIN
    DECLARE v_id_diario INT DEFAULT NULL;
    DECLARE v_id_foto INT DEFAULT NULL;
    DECLARE v_indice INT DEFAULT 0;
    DECLARE v_total INT DEFAULT 0;
    DECLARE v_url_foto VARCHAR(255) DEFAULT NULL;
    DECLARE v_id_fator INT DEFAULT NULL;
    DECLARE v_nome_marca_pagina VARCHAR(80) DEFAULT NULL;
    DECLARE v_cor_marca_pagina VARCHAR(30) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_id_diario IS NULL OR p_id_aluno IS NULL OR p_id_humor IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Diario, estudante e humor sao obrigatorios.';
    END IF;

    IF p_marca_pagina IS NULL OR p_marca_pagina NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O campo marca_pagina deve ser 0 ou 1.';
    END IF;

    IF p_marca_pagina = 1 THEN
        SET v_nome_marca_pagina = NULLIF(TRIM(p_nome_marca_pagina), '');
        SET v_cor_marca_pagina = LOWER(TRIM(p_cor_marca_pagina));

        IF v_nome_marca_pagina IS NULL OR v_cor_marca_pagina IS NULL OR v_cor_marca_pagina NOT IN
            ('verde', 'lavanda', 'terra-cota', 'lago', 'ambar', 'rosa') THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Marca-pagina exige nome e uma das seis cores permitidas.';
        END IF;
    END IF;

    IF p_id_instituicao IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM tbl_matricula
         WHERE id_aluno = p_id_aluno
           AND id_instituicao = p_id_instituicao
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O estudante nao possui matricula ativa na instituicao informada.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_humor
         WHERE id = p_id_humor
           AND ativo = 1
           AND codigo IN ('muito_bem', 'bem', 'normal', 'nao_muito_bem', 'sobrecarregado')
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Humor selecionado nao esta entre as cinco opcoes permitidas.';
    END IF;

    IF p_fotos IS NOT NULL AND JSON_TYPE(p_fotos) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A lista de fotos deve ser um array JSON.';
    END IF;

    IF p_fatores IS NOT NULL AND JSON_TYPE(p_fatores) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A lista de fatores deve ser um array JSON.';
    END IF;

    START TRANSACTION;

    SELECT id INTO v_id_diario
      FROM tbl_diario
     WHERE id = p_id_diario
       AND id_aluno = p_id_aluno
     LIMIT 1
     FOR UPDATE;

    IF v_id_diario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Diario nao encontrado para este estudante.';
    END IF;

    UPDATE tbl_diario
       SET data_hora_registro = COALESCE(p_data_hora_registro, data_hora_registro),
           relato_do_dia = p_relato_do_dia,
           audio_url = p_audio_url,
           id_humor = p_id_humor,
           marca_pagina = p_marca_pagina,
           nome_marca_pagina = v_nome_marca_pagina,
           cor_marca_pagina = v_cor_marca_pagina,
           id_instituicao = p_id_instituicao
     WHERE id = p_id_diario
       AND id_aluno = p_id_aluno;

    DELETE FROM tbl_foto_diario WHERE id_diario = p_id_diario;
    DELETE FROM tbl_diario_fator_impacto WHERE id_diario = p_id_diario;

    IF p_fotos IS NOT NULL THEN
        SET v_total = JSON_LENGTH(p_fotos);
        SET v_indice = 0;

        WHILE v_indice < v_total DO
            SET v_url_foto = JSON_UNQUOTE(JSON_EXTRACT(p_fotos, CONCAT('$[', v_indice, ']')));

            IF v_url_foto IS NOT NULL AND TRIM(v_url_foto) <> '' THEN
                IF CHAR_LENGTH(v_url_foto) > 255 THEN
                    SIGNAL SQLSTATE '45000'
                        SET MESSAGE_TEXT = 'A URL de uma foto excede 255 caracteres.';
                END IF;

                INSERT INTO tbl_foto (url_foto) VALUES (TRIM(v_url_foto));
                SET v_id_foto = LAST_INSERT_ID();

                INSERT INTO tbl_foto_diario (id_foto, id_diario)
                VALUES (v_id_foto, p_id_diario);
            END IF;

            SET v_indice = v_indice + 1;
        END WHILE;
    END IF;

    IF p_fatores IS NOT NULL THEN
        SET v_total = JSON_LENGTH(p_fatores);
        SET v_indice = 0;

        WHILE v_indice < v_total DO
            SET v_id_fator = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_fatores, CONCAT('$[', v_indice, ']'))) AS UNSIGNED);

            IF v_id_fator IS NULL OR NOT EXISTS (
                SELECT 1 FROM tbl_fator_impacto WHERE id = v_id_fator AND ativo = 1
            ) THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'Um fator de impacto nao existe ou esta inativo.';
            END IF;

            INSERT IGNORE INTO tbl_diario_fator_impacto (id_diario, id_fator_impacto)
            VALUES (p_id_diario, v_id_fator);

            SET v_indice = v_indice + 1;
        END WHILE;
    END IF;

    COMMIT;
    SELECT p_id_diario AS id_diario;
END$$

DROP PROCEDURE IF EXISTS sp_excluir_diario$$
CREATE PROCEDURE sp_excluir_diario(
    IN p_id_diario INT,
    IN p_id_aluno INT
)
BEGIN
    DECLARE v_id_diario INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SET v_id_diario = NULL;

    SELECT id
    INTO v_id_diario
    FROM tbl_diario
    WHERE id = p_id_diario
      AND id_aluno = p_id_aluno
    LIMIT 1
    FOR UPDATE;

    IF v_id_diario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Diário não encontrado para este estudante';
    END IF;

    DELETE FROM tbl_foto_diario
    WHERE id_diario = p_id_diario;

    DELETE FROM tbl_diario_fator_impacto
    WHERE id_diario = p_id_diario;

    DELETE FROM tbl_diario
    WHERE id = p_id_diario
      AND id_aluno = p_id_aluno;

    COMMIT;
END$$

DROP PROCEDURE IF EXISTS sp_concluir_compromisso$$
CREATE PROCEDURE sp_concluir_compromisso(
    IN p_id_compromisso INT,
    IN p_id_aluno INT,
    IN p_experiencia TEXT,
    IN p_id_humor_depois TINYINT
)
BEGIN
    DECLARE v_id_compromisso INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SET v_id_compromisso = NULL;

    SELECT id
    INTO v_id_compromisso
    FROM tbl_compromisso
    WHERE id = p_id_compromisso
      AND id_aluno = p_id_aluno
    LIMIT 1
    FOR UPDATE;

    IF v_id_compromisso IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Compromisso não encontrado para este estudante';
    END IF;

    UPDATE tbl_compromisso
    SET concluido_em = COALESCE(concluido_em, NOW()),
        experiencia = COALESCE(p_experiencia, experiencia),
        id_humor_depois = COALESCE(p_id_humor_depois, id_humor_depois)
    WHERE id = p_id_compromisso
      AND id_aluno = p_id_aluno;

    COMMIT;

    SELECT p_id_compromisso AS id_compromisso;
END$$

DROP PROCEDURE IF EXISTS sp_atualizar_etapa_compromisso$$
CREATE PROCEDURE sp_atualizar_etapa_compromisso(
    IN p_id_etapa INT,
    IN p_id_aluno INT,
    IN p_concluida TINYINT
)
BEGIN
    DECLARE v_id_etapa INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_concluida IS NULL OR p_concluida NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O campo concluida deve ser 0 ou 1';
    END IF;

    START TRANSACTION;

    SET v_id_etapa = NULL;

    SELECT etapa.id
    INTO v_id_etapa
    FROM tbl_etapa_tarefa AS etapa
    INNER JOIN tbl_compromisso AS compromisso
        ON compromisso.id = etapa.id_compromisso
    WHERE etapa.id = p_id_etapa
      AND compromisso.id_aluno = p_id_aluno
    LIMIT 1
    FOR UPDATE;

    IF v_id_etapa IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Etapa não encontrada para este estudante';
    END IF;

    UPDATE tbl_etapa_tarefa
    SET concluida = p_concluida,
        data_conclusao = CASE
            WHEN p_concluida = 1 THEN COALESCE(data_conclusao, NOW())
            ELSE NULL
        END
    WHERE id = p_id_etapa;

    COMMIT;

    SELECT p_id_etapa AS id_etapa, p_concluida AS concluida;
END$$

DROP PROCEDURE IF EXISTS sp_registrar_ciclo_pomodoro$$
CREATE PROCEDURE sp_registrar_ciclo_pomodoro(
    IN p_id_tarefa INT,
    IN p_id_aluno INT,
    IN p_chave_idempotencia VARCHAR(100)
)
BEGIN
    DECLARE v_ciclos_totais INT DEFAULT 0;
    DECLARE v_ciclos_concluidos INT DEFAULT 0;
    DECLARE v_id_tarefa INT DEFAULT NULL;
    DECLARE v_repetido TINYINT DEFAULT 0;
    DECLARE v_chave_existe INT DEFAULT 0;
    DECLARE v_id_tarefa_chave INT DEFAULT NULL;
    DECLARE v_status_id INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_chave_idempotencia IS NULL
       OR CHAR_LENGTH(TRIM(p_chave_idempotencia)) < 8
       OR CHAR_LENGTH(p_chave_idempotencia) > 100 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A chave de idempotencia deve possuir de 8 a 100 caracteres';
    END IF;

    START TRANSACTION;

    SELECT id, ciclos_totais, ciclos_concluidos
    INTO v_id_tarefa, v_ciclos_totais, v_ciclos_concluidos
    FROM tbl_tarefa
    WHERE id = p_id_tarefa
      AND id_aluno = p_id_aluno
    LIMIT 1
    FOR UPDATE;

    IF v_id_tarefa IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Tarefa Pomodoro nao encontrada para este estudante';
    END IF;

    SELECT COUNT(*), MAX(id_tarefa)
    INTO v_chave_existe, v_id_tarefa_chave
    FROM tbl_historico_pomodoro
    WHERE id_aluno = p_id_aluno
      AND chave_idempotencia = TRIM(p_chave_idempotencia);

    IF v_chave_existe > 0 THEN
        IF v_id_tarefa_chave <> p_id_tarefa THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'A chave de idempotencia ja foi utilizada em outra tarefa';
        END IF;
        SET v_repetido = 1;
    ELSE
        IF v_ciclos_concluidos >= v_ciclos_totais THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'A tarefa ja atingiu todos os ciclos previstos';
        END IF;

        INSERT INTO tbl_historico_pomodoro (
            chave_idempotencia,
            id_aluno,
            id_tarefa
        ) VALUES (
            TRIM(p_chave_idempotencia),
            p_id_aluno,
            p_id_tarefa
        );

        SET v_ciclos_concluidos = v_ciclos_concluidos + 1;

        SELECT id INTO v_status_id
        FROM tbl_status_tarefa
        WHERE nome = CASE
            WHEN v_ciclos_concluidos >= v_ciclos_totais THEN 'Concluida'
            ELSE 'Em andamento'
        END
        LIMIT 1;

        UPDATE tbl_tarefa
        SET ciclos_concluidos = v_ciclos_concluidos,
            id_status_tarefa = COALESCE(v_status_id, id_status_tarefa)
        WHERE id = p_id_tarefa
          AND id_aluno = p_id_aluno;
    END IF;

    COMMIT;

    SELECT
        id,
        ciclos_totais,
        ciclos_concluidos,
        v_repetido AS repeticao_idempotente
    FROM tbl_tarefa
    WHERE id = p_id_tarefa
      AND id_aluno = p_id_aluno;
END$$

DROP PROCEDURE IF EXISTS sp_atualizar_progresso_conquista$$
CREATE PROCEDURE sp_atualizar_progresso_conquista(
    IN p_id_aluno INT,
    IN p_id_conquista INT,
    IN p_marco_de_progresso INT,
    IN p_concluida TINYINT
)
BEGIN
    IF p_marco_de_progresso < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O progresso da conquista não pode ser negativo';
    END IF;

    IF p_concluida IS NULL OR p_concluida NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O campo concluida deve ser 0 ou 1';
    END IF;

    INSERT INTO tbl_aluno_conquista (
        marco_de_progresso,
        data_conclusao,
        id_aluno,
        id_conquista
    )
    VALUES (
        p_marco_de_progresso,
        CASE WHEN p_concluida = 1 THEN NOW() ELSE NULL END,
        p_id_aluno,
        p_id_conquista
    )
    ON DUPLICATE KEY UPDATE
        marco_de_progresso = GREATEST(
            marco_de_progresso,
            p_marco_de_progresso
        ),
        data_conclusao = CASE
            WHEN p_concluida = 1 THEN COALESCE(data_conclusao, NOW())
            ELSE data_conclusao
        END;

    SELECT
        id,
        marco_de_progresso,
        data_conclusao,
        id_aluno,
        id_conquista
    FROM tbl_aluno_conquista
    WHERE id_aluno = p_id_aluno
      AND id_conquista = p_id_conquista;
END$$

DROP PROCEDURE IF EXISTS sp_equipar_peca_capivara$$
CREATE PROCEDURE sp_equipar_peca_capivara(
    IN p_id_aluno INT,
    IN p_id_peca_capivara INT,
    IN p_id_categoria_peca INT
)
BEGIN
    DECLARE v_id_categoria_peca INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT id_categoria_peca
    INTO v_id_categoria_peca
    FROM tbl_peca_capivara
    WHERE id = p_id_peca_capivara
    LIMIT 1;

    IF v_id_categoria_peca IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Peca da capivara nao encontrada';
    END IF;

    IF v_id_categoria_peca <> p_id_categoria_peca THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A categoria informada nao corresponde a peca';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM tbl_aluno_peca_desbloqueada
        WHERE id_aluno = p_id_aluno
          AND id_peca_capivara = p_id_peca_capivara
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O estudante ainda nao desbloqueou esta peca';
    END IF;

    INSERT INTO tbl_aluno_peca_equipada (
        id_aluno,
        id_peca_capivara,
        id_categoria_peca
    ) VALUES (
        p_id_aluno,
        p_id_peca_capivara,
        p_id_categoria_peca
    )
    ON DUPLICATE KEY UPDATE
        id_peca_capivara = p_id_peca_capivara;

    COMMIT;

    SELECT id, id_aluno, id_peca_capivara, id_categoria_peca
    FROM tbl_aluno_peca_equipada
    WHERE id_aluno = p_id_aluno
      AND id_categoria_peca = p_id_categoria_peca;
END$$

DROP PROCEDURE IF EXISTS sp_remover_peca_capivara$$
CREATE PROCEDURE sp_remover_peca_capivara(
    IN p_id_aluno INT,
    IN p_id_categoria_peca INT
)
BEGIN
    DELETE FROM tbl_aluno_peca_equipada
    WHERE id_aluno = p_id_aluno
      AND id_categoria_peca = p_id_categoria_peca;

    SELECT ROW_COUNT() AS registros_removidos;
END$$

DROP PROCEDURE IF EXISTS sp_favoritar_musica$$
CREATE PROCEDURE sp_favoritar_musica(
    IN p_id_aluno INT,
    IN p_id_musica INT
)
BEGIN
    DECLARE v_id_categoria_musica INT DEFAULT NULL;

    SELECT id_categoria_musica
      INTO v_id_categoria_musica
      FROM tbl_musica
     WHERE id = p_id_musica
     LIMIT 1;

    IF v_id_categoria_musica IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Musica nao encontrada no catalogo';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM tbl_aluno
         WHERE id = p_id_aluno
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado';
    END IF;

    INSERT INTO tbl_aluno_musica_favorita (
        id_musica,
        id_aluno,
        id_categoria_musica
    ) VALUES (
        p_id_musica,
        p_id_aluno,
        v_id_categoria_musica
    )
    ON DUPLICATE KEY UPDATE
        id_categoria_musica = VALUES(id_categoria_musica);

    SELECT id, id_musica, id_aluno, id_categoria_musica, criado_em
      FROM tbl_aluno_musica_favorita
     WHERE id_musica = p_id_musica
       AND id_aluno = p_id_aluno;
END$$

DROP PROCEDURE IF EXISTS sp_remover_musica_favorita$$
CREATE PROCEDURE sp_remover_musica_favorita(
    IN p_id_aluno INT,
    IN p_id_musica INT
)
BEGIN
    DELETE FROM tbl_aluno_musica_favorita
    WHERE id_aluno = p_id_aluno
      AND id_musica = p_id_musica;

    SELECT ROW_COUNT() AS registros_removidos;
END$$

DROP PROCEDURE IF EXISTS sp_marcar_notificacao_lida$$
CREATE PROCEDURE sp_marcar_notificacao_lida(
    IN p_id_notificacao INT,
    IN p_id_aluno INT
)
BEGIN
    IF NOT EXISTS (
        SELECT 1
          FROM tbl_notificacao
         WHERE id = p_id_notificacao
           AND id_aluno = p_id_aluno
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Notificacao nao encontrada para este estudante';
    END IF;

    UPDATE tbl_notificacao
       SET lida = 1,
           lida_em = COALESCE(lida_em, NOW())
     WHERE id = p_id_notificacao
       AND id_aluno = p_id_aluno;

    SELECT id, lida, lida_em, data_hora
      FROM tbl_notificacao
     WHERE id = p_id_notificacao
       AND id_aluno = p_id_aluno;
END$$

DROP PROCEDURE IF EXISTS sp_marcar_todas_notificacoes_lidas$$
CREATE PROCEDURE sp_marcar_todas_notificacoes_lidas(
    IN p_id_aluno INT
)
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tbl_aluno WHERE id = p_id_aluno) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado';
    END IF;

    UPDATE tbl_notificacao
       SET lida = 1,
           lida_em = COALESCE(lida_em, NOW())
     WHERE id_aluno = p_id_aluno
       AND lida = 0;

    SELECT ROW_COUNT() AS notificacoes_atualizadas;
END$$

DROP PROCEDURE IF EXISTS sp_registrar_acao_gamificacao$$
CREATE PROCEDURE sp_registrar_acao_gamificacao(
    IN p_id_aluno INT,
    IN p_codigo_acao VARCHAR(60),
    IN p_quantidade_xp INT,
    IN p_chave_idempotencia VARCHAR(100)
)
BEGIN
    DECLARE v_xp_atual BIGINT DEFAULT 0;
    DECLARE v_xp_novo BIGINT DEFAULT 0;
    DECLARE v_xp_concedido INT DEFAULT 0;
    DECLARE v_nivel INT DEFAULT 1;
    DECLARE v_codigo_existente VARCHAR(60) DEFAULT NULL;
    DECLARE v_repetida TINYINT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_id_aluno IS NULL OR NOT EXISTS (
        SELECT 1 FROM tbl_aluno WHERE id = p_id_aluno
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado para registrar XP';
    END IF;

    IF p_codigo_acao IS NULL OR TRIM(p_codigo_acao) = ''
       OR CHAR_LENGTH(p_codigo_acao) > 60 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Codigo de acao invalido';
    END IF;

    IF p_quantidade_xp IS NULL OR p_quantidade_xp < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A quantidade de XP nao pode ser negativa';
    END IF;

    IF p_chave_idempotencia IS NULL
       OR CHAR_LENGTH(TRIM(p_chave_idempotencia)) < 8
       OR CHAR_LENGTH(p_chave_idempotencia) > 100 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A chave de idempotencia deve possuir de 8 a 100 caracteres';
    END IF;

    START TRANSACTION;

    INSERT IGNORE INTO tbl_gamificacao_aluno (id_aluno, xp_total, nivel)
    VALUES (p_id_aluno, 0, 1);

    SELECT xp_total, nivel
      INTO v_xp_atual, v_nivel
      FROM tbl_gamificacao_aluno
     WHERE id_aluno = p_id_aluno
     LIMIT 1
     FOR UPDATE;

    SELECT MAX(codigo_acao)
      INTO v_codigo_existente
      FROM tbl_historico_acao_aluno
     WHERE id_aluno = p_id_aluno
       AND chave_idempotencia = TRIM(p_chave_idempotencia);

    IF v_codigo_existente IS NOT NULL THEN
        IF v_codigo_existente <> TRIM(p_codigo_acao) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'A chave de idempotencia ja foi usada em outra acao';
        END IF;

        SET v_repetida = 1;
        SET v_xp_novo = v_xp_atual;
        SET v_xp_concedido = 0;
    ELSE
        INSERT INTO tbl_historico_acao_aluno (
            codigo_acao,
            chave_idempotencia,
            id_aluno
        ) VALUES (
            TRIM(p_codigo_acao),
            TRIM(p_chave_idempotencia),
            p_id_aluno
        );

        SET v_xp_novo = LEAST(495000, v_xp_atual + p_quantidade_xp);
        SET v_xp_concedido = v_xp_novo - v_xp_atual;
        SET v_nivel = fn_nivel_por_xp(v_xp_novo);

        IF v_xp_concedido > 0 THEN
            INSERT INTO tbl_historico_xp (
                codigo_acao,
                quantidade,
                chave_idempotencia,
                id_aluno
            ) VALUES (
                TRIM(p_codigo_acao),
                v_xp_concedido,
                TRIM(p_chave_idempotencia),
                p_id_aluno
            );
        END IF;

        UPDATE tbl_gamificacao_aluno
           SET xp_total = v_xp_novo,
               nivel = v_nivel,
               atualizado_em = NOW()
         WHERE id_aluno = p_id_aluno;
    END IF;

    COMMIT;

    SELECT
        v_repetida AS repeticao_idempotente,
        v_xp_concedido AS xp_concedido,
        v_xp_novo AS xp_total,
        v_nivel AS nivel;
END$$

-- ============================================================================
-- 3. INSTITUICAO: SINCRONIZACAO DE LOCALIDADES IBGE
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_sincronizar_estado_ibge$$
CREATE PROCEDURE sp_sincronizar_estado_ibge(
    IN p_codigo_ibge INT UNSIGNED,
    IN p_nome VARCHAR(100),
    IN p_sigla VARCHAR(10)
)
BEGIN
    IF p_codigo_ibge IS NULL OR p_codigo_ibge <= 0
       OR p_nome IS NULL OR TRIM(p_nome) = ''
       OR p_sigla IS NULL OR TRIM(p_sigla) = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Dados do estado IBGE invalidos';
    END IF;

    INSERT INTO tbl_estado (codigo_ibge, nome, sigla)
    VALUES (p_codigo_ibge, TRIM(p_nome), UPPER(TRIM(p_sigla)))
    ON DUPLICATE KEY UPDATE
        codigo_ibge = VALUES(codigo_ibge),
        nome = VALUES(nome),
        sigla = VALUES(sigla);

    SELECT id AS id_estado, codigo_ibge, nome, sigla
    FROM tbl_estado
    WHERE codigo_ibge = p_codigo_ibge;
END$$

DROP PROCEDURE IF EXISTS sp_sincronizar_cidade_ibge$$
CREATE PROCEDURE sp_sincronizar_cidade_ibge(
    IN p_codigo_ibge INT UNSIGNED,
    IN p_nome VARCHAR(100),
    IN p_codigo_ibge_estado INT UNSIGNED
)
BEGIN
    DECLARE v_id_estado INT DEFAULT NULL;

    IF p_codigo_ibge IS NULL OR p_codigo_ibge <= 0
       OR p_nome IS NULL OR TRIM(p_nome) = ''
       OR p_codigo_ibge_estado IS NULL OR p_codigo_ibge_estado <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Dados do municipio IBGE invalidos';
    END IF;

    SELECT id
      INTO v_id_estado
      FROM tbl_estado
     WHERE codigo_ibge = p_codigo_ibge_estado
     LIMIT 1;

    IF v_id_estado IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estado IBGE deve ser sincronizado antes do municipio';
    END IF;

    INSERT INTO tbl_cidade (codigo_ibge, nome, id_estado)
    VALUES (p_codigo_ibge, TRIM(p_nome), v_id_estado)
    ON DUPLICATE KEY UPDATE
        nome = VALUES(nome),
        id_estado = VALUES(id_estado);

    SELECT
        cidade.id AS id_cidade,
        cidade.codigo_ibge,
        cidade.nome,
        cidade.id_estado
    FROM tbl_cidade AS cidade
    WHERE cidade.codigo_ibge = p_codigo_ibge;
END$$

-- ============================================================================
-- 4. INSTITUICAO: REDES DE APOIO (ADMINISTRADOR)
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_cadastrar_rede_apoio_instituicao$$
CREATE PROCEDURE sp_cadastrar_rede_apoio_instituicao(
    IN p_id_instituicao INT,
    IN p_id_usuario INT,
    IN p_nome VARCHAR(150),
    IN p_descricao TEXT,
    IN p_telefone VARCHAR(20),
    IN p_email VARCHAR(254),
    IN p_latitude DECIMAL(8,6),
    IN p_longitude DECIMAL(9,6),
    IN p_osm_tipo VARCHAR(10),
    IN p_osm_id BIGINT UNSIGNED,
    IN p_fonte_dados VARCHAR(30),
    IN p_url_site_ou_rede_social VARCHAR(255),
    IN p_whatsapp_numero VARCHAR(20),
    IN p_especialidade VARCHAR(150),
    IN p_id_midia_thumb BIGINT UNSIGNED,
    IN p_id_midia_banner BIGINT UNSIGNED,
    IN p_endereco VARCHAR(256),
    IN p_cep VARCHAR(9),
    IN p_id_categoria_rede_apoio INT
)
BEGIN
    DECLARE v_id_rede INT DEFAULT NULL;
    DECLARE v_fonte_dados VARCHAR(30) DEFAULT 'manual';

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF NOT EXISTS (
        SELECT 1
          FROM tbl_administrador_instituicao
         WHERE id_usuario = p_id_usuario
           AND id_instituicao = p_id_instituicao
           AND ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Somente um administrador ativo da instituicao pode cadastrar redes de apoio';
    END IF;

    IF p_nome IS NULL OR TRIM(p_nome) = ''
       OR p_descricao IS NULL OR TRIM(p_descricao) = ''
       OR p_telefone IS NULL OR TRIM(p_telefone) = ''
       OR p_endereco IS NULL OR TRIM(p_endereco) = ''
       OR p_cep IS NULL OR TRIM(p_cep) = ''
       OR p_id_categoria_rede_apoio IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nome, descricao, telefone, endereco, CEP e categoria sao obrigatorios';
    END IF;

    IF (p_latitude IS NULL AND p_longitude IS NOT NULL)
       OR (p_latitude IS NOT NULL AND p_longitude IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Latitude e longitude devem ser informadas juntas';
    END IF;

    IF (p_osm_tipo IS NULL AND p_osm_id IS NOT NULL)
       OR (p_osm_tipo IS NOT NULL AND p_osm_id IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Tipo e identificador OSM devem ser informados juntos';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_categoria_rede_apoio
         WHERE id = p_id_categoria_rede_apoio AND ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Categoria de rede de apoio nao encontrada ou inativa';
    END IF;

    SET v_fonte_dados = COALESCE(NULLIF(LOWER(TRIM(p_fonte_dados)), ''), 'manual');
    IF p_osm_tipo IS NOT NULL THEN
        SET v_fonte_dados = 'openstreetmap';
    END IF;

    IF v_fonte_dados NOT IN ('manual', 'openstreetmap') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Fonte de dados invalida';
    END IF;

    START TRANSACTION;

    IF p_osm_tipo IS NOT NULL THEN
        SELECT id
          INTO v_id_rede
          FROM tbl_rede_de_apoio
         WHERE osm_tipo = p_osm_tipo
           AND osm_id = p_osm_id
         LIMIT 1
         FOR UPDATE;
    END IF;

    IF v_id_rede IS NULL THEN
        INSERT INTO tbl_rede_de_apoio (
            nome, descricao, telefone, email, latitude, longitude,
            osm_tipo, osm_id, fonte_dados, url_site_ou_rede_social,
            whatsapp_numero, especialidade, id_midia_thumb,
            id_midia_banner, endereco, cep, id_categoria_rede_apoio
        ) VALUES (
            TRIM(p_nome), TRIM(p_descricao), TRIM(p_telefone), p_email,
            p_latitude, p_longitude, p_osm_tipo, p_osm_id, v_fonte_dados,
            p_url_site_ou_rede_social, p_whatsapp_numero, p_especialidade,
            p_id_midia_thumb, p_id_midia_banner, TRIM(p_endereco),
            TRIM(p_cep), p_id_categoria_rede_apoio
        );

        SET v_id_rede = LAST_INSERT_ID();
    END IF;

    INSERT INTO tbl_instituicao_rede_apoio (
        id_instituicao, id_rede_de_apoio, ativa, criado_em, criado_por
    ) VALUES (
        p_id_instituicao, v_id_rede, 1, NOW(), p_id_usuario
    )
    ON DUPLICATE KEY UPDATE
        ativa = 1,
        criado_em = NOW(),
        criado_por = p_id_usuario;

    COMMIT;

    SELECT v_id_rede AS id_rede_de_apoio,
           p_id_instituicao AS id_instituicao;
END$$

DROP PROCEDURE IF EXISTS sp_atualizar_rede_apoio_instituicao$$
CREATE PROCEDURE sp_atualizar_rede_apoio_instituicao(
    IN p_id_instituicao INT,
    IN p_id_usuario INT,
    IN p_id_rede_de_apoio INT,
    IN p_nome VARCHAR(150),
    IN p_descricao TEXT,
    IN p_telefone VARCHAR(20),
    IN p_email VARCHAR(254),
    IN p_latitude DECIMAL(8,6),
    IN p_longitude DECIMAL(9,6),
    IN p_osm_tipo VARCHAR(10),
    IN p_osm_id BIGINT UNSIGNED,
    IN p_fonte_dados VARCHAR(30),
    IN p_url_site_ou_rede_social VARCHAR(255),
    IN p_whatsapp_numero VARCHAR(20),
    IN p_especialidade VARCHAR(150),
    IN p_id_midia_thumb BIGINT UNSIGNED,
    IN p_id_midia_banner BIGINT UNSIGNED,
    IN p_endereco VARCHAR(256),
    IN p_cep VARCHAR(9),
    IN p_id_categoria_rede_apoio INT
)
BEGIN
    DECLARE v_fonte_dados VARCHAR(30) DEFAULT 'manual';

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF NOT EXISTS (
        SELECT 1
          FROM tbl_administrador_instituicao
         WHERE id_usuario = p_id_usuario
           AND id_instituicao = p_id_instituicao
           AND ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Somente um administrador ativo da instituicao pode atualizar redes de apoio';
    END IF;

    IF p_nome IS NULL OR TRIM(p_nome) = ''
       OR p_descricao IS NULL OR TRIM(p_descricao) = ''
       OR p_telefone IS NULL OR TRIM(p_telefone) = ''
       OR p_endereco IS NULL OR TRIM(p_endereco) = ''
       OR p_cep IS NULL OR TRIM(p_cep) = ''
       OR p_id_categoria_rede_apoio IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nome, descricao, telefone, endereco, CEP e categoria sao obrigatorios';
    END IF;

    IF (p_latitude IS NULL AND p_longitude IS NOT NULL)
       OR (p_latitude IS NOT NULL AND p_longitude IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Latitude e longitude devem ser informadas juntas';
    END IF;

    IF (p_osm_tipo IS NULL AND p_osm_id IS NOT NULL)
       OR (p_osm_tipo IS NOT NULL AND p_osm_id IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Tipo e identificador OSM devem ser informados juntos';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_categoria_rede_apoio
         WHERE id = p_id_categoria_rede_apoio AND ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Categoria de rede de apoio nao encontrada ou inativa';
    END IF;

    SET v_fonte_dados = COALESCE(NULLIF(LOWER(TRIM(p_fonte_dados)), ''), 'manual');
    IF p_osm_tipo IS NOT NULL THEN
        SET v_fonte_dados = 'openstreetmap';
    END IF;

    IF v_fonte_dados NOT IN ('manual', 'openstreetmap') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Fonte de dados invalida';
    END IF;

    START TRANSACTION;

    IF NOT EXISTS (
        SELECT 1
          FROM tbl_instituicao_rede_apoio
         WHERE id_instituicao = p_id_instituicao
           AND id_rede_de_apoio = p_id_rede_de_apoio
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Rede de apoio nao pertence a instituicao ou esta inativa';
    END IF;

    UPDATE tbl_rede_de_apoio
       SET nome = TRIM(p_nome),
           descricao = TRIM(p_descricao),
           telefone = TRIM(p_telefone),
           email = p_email,
           latitude = p_latitude,
           longitude = p_longitude,
           osm_tipo = p_osm_tipo,
           osm_id = p_osm_id,
           fonte_dados = v_fonte_dados,
           url_site_ou_rede_social = p_url_site_ou_rede_social,
           whatsapp_numero = p_whatsapp_numero,
           especialidade = p_especialidade,
           id_midia_thumb = p_id_midia_thumb,
           id_midia_banner = p_id_midia_banner,
           endereco = TRIM(p_endereco),
           cep = TRIM(p_cep),
           id_categoria_rede_apoio = p_id_categoria_rede_apoio
     WHERE id = p_id_rede_de_apoio;

    COMMIT;

    SELECT id AS id_rede_de_apoio, nome, osm_tipo, osm_id,
           fonte_dados, verificada, cep
      FROM tbl_rede_de_apoio
     WHERE id = p_id_rede_de_apoio;
END$$

DROP PROCEDURE IF EXISTS sp_excluir_rede_apoio_instituicao$$
CREATE PROCEDURE sp_excluir_rede_apoio_instituicao(
    IN p_id_instituicao INT,
    IN p_id_usuario INT,
    IN p_id_rede_de_apoio INT
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF NOT EXISTS (
        SELECT 1
          FROM tbl_administrador_instituicao
         WHERE id_usuario = p_id_usuario
           AND id_instituicao = p_id_instituicao
           AND ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Somente um administrador ativo da instituicao pode remover redes de apoio';
    END IF;

    START TRANSACTION;

    UPDATE tbl_instituicao_rede_apoio
       SET ativa = 0
     WHERE id_instituicao = p_id_instituicao
       AND id_rede_de_apoio = p_id_rede_de_apoio
       AND ativa = 1;

    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Rede de apoio nao encontrada ou ja removida desta instituicao';
    END IF;

    COMMIT;

    SELECT 1 AS registro_removido,
           p_id_rede_de_apoio AS id_rede_de_apoio,
           p_id_instituicao AS id_instituicao;
END$$

-- ============================================================================
-- 5. FEED INSTITUCIONAL: PERGUNTAS, COMENTARIOS E CURTIDAS
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_criar_pergunta_anonima_comunicado$$
CREATE PROCEDURE sp_criar_pergunta_anonima_comunicado(
    IN p_id_aluno INT,
    IN p_id_comunicado INT,
    IN p_texto VARCHAR(1000)
)
BEGIN
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_id_instituicao INT DEFAULT NULL;
    DECLARE v_permite_anonimas TINYINT DEFAULT 0;
    DECLARE v_id_comentario INT DEFAULT NULL;

    SELECT usuario.id, comunicado.id_instituicao, comunicado.permitir_perguntas_anonimas
      INTO v_id_usuario, v_id_instituicao, v_permite_anonimas
      FROM tbl_aluno AS aluno
      INNER JOIN tbl_usuario AS usuario ON usuario.id = aluno.id_usuario
      INNER JOIN tbl_comunicado AS comunicado ON comunicado.id = p_id_comunicado
     WHERE aluno.id = p_id_aluno
     LIMIT 1;

    IF v_id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante ou comunicado nao encontrado';
    END IF;

    IF v_permite_anonimas <> 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Este comunicado nao permite perguntas anonimas';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_matricula AS matricula
        WHERE matricula.id_aluno = p_id_aluno
          AND matricula.id_instituicao = v_id_instituicao
          AND matricula.ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui vinculo ativo com esta instituicao';
    END IF;

    IF p_texto IS NULL OR TRIM(p_texto) = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A pergunta nao pode estar vazia';
    END IF;

    INSERT INTO tbl_comentario (
        texto, data_hora, tipo_interacao, anonimo,
        id_usuario, id_comunicado, id_comentario_pai
    ) VALUES (
        TRIM(p_texto), NOW(), 'PERGUNTA', 1,
        v_id_usuario, p_id_comunicado, NULL
    );

    SET v_id_comentario = LAST_INSERT_ID();

    SELECT
        v_id_comentario AS id_pergunta,
        p_id_comunicado AS id_comunicado,
        'Estudante anonimo' AS autor_exibido;
END$$

DROP PROCEDURE IF EXISTS sp_registrar_comentario_feed_estudante$$
CREATE PROCEDURE sp_registrar_comentario_feed_estudante(
    IN p_id_aluno INT,
    IN p_id_comunicado INT,
    IN p_id_comentario_pai INT,
    IN p_texto VARCHAR(1000)
)
BEGIN
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_id_instituicao INT DEFAULT NULL;

    SELECT MAX(usuario.id), MAX(comunicado.id_instituicao)
      INTO v_id_usuario, v_id_instituicao
      FROM tbl_aluno AS aluno
      INNER JOIN tbl_usuario AS usuario
        ON usuario.id = aluno.id_usuario
      INNER JOIN tbl_comunicado AS comunicado
        ON comunicado.id = p_id_comunicado
     WHERE aluno.id = p_id_aluno;

    IF v_id_usuario IS NULL OR v_id_instituicao IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante ou comunicado nao encontrado';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM tbl_matricula AS matricula
        WHERE matricula.id_aluno = p_id_aluno
          AND matricula.id_instituicao = v_id_instituicao
          AND matricula.ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui vinculo ativo com esta instituicao';
    END IF;

    IF p_id_comentario_pai IS NOT NULL AND NOT EXISTS (
        SELECT 1
        FROM tbl_comentario AS comentario
        WHERE comentario.id = p_id_comentario_pai
          AND comentario.id_comunicado = p_id_comunicado
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Comentario original nao pertence a este comunicado';
    END IF;

    IF p_texto IS NULL OR TRIM(p_texto) = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O comentario nao pode estar vazio';
    END IF;

    INSERT INTO tbl_comentario (
        texto, data_hora, tipo_interacao, anonimo,
        id_usuario, id_comunicado, id_comentario_pai
    ) VALUES (
        TRIM(p_texto), NOW(), 'COMENTARIO', 0,
        v_id_usuario, p_id_comunicado, p_id_comentario_pai
    );

    SELECT
        LAST_INSERT_ID() AS id_comentario,
        p_id_comunicado AS id_comunicado,
        p_id_comentario_pai AS id_comentario_pai;
END$$

DROP PROCEDURE IF EXISTS sp_registrar_curtida_comunicado$$
CREATE PROCEDURE sp_registrar_curtida_comunicado(
    IN p_id_aluno INT,
    IN p_id_comunicado INT
)
BEGIN
    DECLARE v_id_instituicao INT DEFAULT NULL;

    SELECT id_instituicao INTO v_id_instituicao
    FROM tbl_comunicado
    WHERE id = p_id_comunicado
    LIMIT 1;

    IF v_id_instituicao IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Comunicado nao encontrado';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_matricula AS matricula
        WHERE matricula.id_aluno = p_id_aluno
          AND matricula.id_instituicao = v_id_instituicao
          AND matricula.ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui vinculo ativo com esta instituicao';
    END IF;

    INSERT IGNORE INTO tbl_comunicado_curtida (id_comunicado, id_aluno)
    VALUES (p_id_comunicado, p_id_aluno);

    SELECT id_comunicado, id_aluno, data_hora
    FROM tbl_comunicado_curtida
    WHERE id_comunicado = p_id_comunicado
      AND id_aluno = p_id_aluno;
END$$

DROP PROCEDURE IF EXISTS sp_remover_curtida_comunicado$$
CREATE PROCEDURE sp_remover_curtida_comunicado(
    IN p_id_aluno INT,
    IN p_id_comunicado INT
)
BEGIN
    DELETE FROM tbl_comunicado_curtida
    WHERE id_aluno = p_id_aluno
      AND id_comunicado = p_id_comunicado;

    SELECT ROW_COUNT() AS curtidas_removidas;
END$$

DROP PROCEDURE IF EXISTS sp_responder_interacao_comunicado$$
CREATE PROCEDURE sp_responder_interacao_comunicado(
    IN p_id_funcionario INT,
    IN p_id_comunicado INT,
    IN p_id_comentario_pai INT,
    IN p_texto VARCHAR(1000)
)
BEGIN
    DECLARE v_id_instituicao INT DEFAULT NULL;
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_id_comentario INT DEFAULT NULL;

    SELECT id_usuario INTO v_id_usuario
    FROM tbl_funcionario
    WHERE id = p_id_funcionario
    LIMIT 1;

    SELECT id_instituicao INTO v_id_instituicao
    FROM tbl_comunicado
    WHERE id = p_id_comunicado
    LIMIT 1;

    IF v_id_usuario IS NULL OR v_id_instituicao IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Funcionario ou comunicado nao encontrado';
    END IF;

    IF fn_funcionario_vinculado_instituicao(p_id_funcionario, v_id_instituicao) = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Funcionario nao pertence a instituicao do comunicado';
    END IF;

    IF p_id_comentario_pai IS NULL OR NOT EXISTS (
        SELECT 1 FROM tbl_comentario
        WHERE id = p_id_comentario_pai
          AND id_comunicado = p_id_comunicado
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Interacao original nao encontrada neste comunicado';
    END IF;

    IF p_texto IS NULL OR TRIM(p_texto) = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A resposta nao pode estar vazia';
    END IF;

    INSERT INTO tbl_comentario (
        texto, data_hora, tipo_interacao, anonimo,
        id_usuario, id_comunicado, id_comentario_pai
    ) VALUES (
        TRIM(p_texto), NOW(), 'COMENTARIO', 0,
        v_id_usuario, p_id_comunicado, p_id_comentario_pai
    );

    SET v_id_comentario = LAST_INSERT_ID();
    SELECT v_id_comentario AS id_resposta, p_id_comunicado AS id_comunicado;
END$$

-- ============================================================================
-- 6. DENUNCIAS: CHAT DE ACOLHIMENTO E STATUS INSTITUCIONAL
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_abrir_chat_denuncia_estudante$$
CREATE PROCEDURE sp_abrir_chat_denuncia_estudante(
    IN p_id_denuncia INT,
    IN p_id_aluno INT
)
BEGIN
    DECLARE v_id_aluno_denuncia INT DEFAULT NULL;
    DECLARE v_id_status INT DEFAULT NULL;
    DECLARE v_codigo_status VARCHAR(40) DEFAULT NULL;
    DECLARE v_nome_status VARCHAR(80) DEFAULT NULL;
    DECLARE v_terminal TINYINT DEFAULT 0;
    DECLARE v_id_historico INT DEFAULT NULL;
    DECLARE v_id_chat INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT id_aluno, id_status_denuncia
      INTO v_id_aluno_denuncia, v_id_status
      FROM tbl_denuncia
     WHERE id = p_id_denuncia
     FOR UPDATE;

    IF v_id_aluno_denuncia IS NULL OR v_id_aluno_denuncia <> p_id_aluno THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Denuncia nao encontrada para este estudante';
    END IF;

    IF v_id_status IS NOT NULL THEN
        SELECT codigo, nome, terminal
          INTO v_codigo_status, v_nome_status, v_terminal
          FROM tbl_status_denuncia
         WHERE id = v_id_status
         LIMIT 1;
    END IF;

    IF v_terminal = 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A denuncia esta encerrada e o chat nao pode ser reaberto';
    END IF;

    SELECT id
      INTO v_id_chat
      FROM tbl_chat_anonimo
     WHERE id_denuncia = p_id_denuncia
     LIMIT 1
     FOR UPDATE;

    IF v_id_chat IS NULL THEN
        IF v_id_status IS NULL THEN
            SELECT id, nome
              INTO v_id_status, v_nome_status
              FROM tbl_status_denuncia
             WHERE codigo = 'enviada' AND ativo = 1
             LIMIT 1;

            IF v_id_status IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'Status inicial de denuncia nao cadastrado';
            END IF;

            INSERT INTO tbl_historico_status_denuncia (
                data_hora, id_denuncia, nome, codigo, id_status_denuncia
            ) VALUES (
                NOW(), p_id_denuncia, v_nome_status, 'enviada', v_id_status
            );

            SET v_id_historico = LAST_INSERT_ID();
            UPDATE tbl_denuncia SET id_status_denuncia = v_id_status WHERE id = p_id_denuncia;
        ELSE
            SELECT id
              INTO v_id_historico
              FROM tbl_historico_status_denuncia
             WHERE id_denuncia = p_id_denuncia
             ORDER BY data_hora DESC, id DESC
             LIMIT 1;
        END IF;

        INSERT INTO tbl_chat_anonimo (
            data_de_abertura, ultima_atualizacao, status_sala,
            id_denuncia, id_historico_status
        ) VALUES (
            NOW(), NOW(), 'aberta', p_id_denuncia, v_id_historico
        );

        SET v_id_chat = LAST_INSERT_ID();
    END IF;

    COMMIT;

    SELECT v_id_chat AS id_chat_anonimo, p_id_denuncia AS id_denuncia;
END$$

DROP PROCEDURE IF EXISTS sp_registrar_mensagem_chat_estudante$$
CREATE PROCEDURE sp_registrar_mensagem_chat_estudante(
    IN p_id_chat_anonimo INT,
    IN p_id_aluno INT,
    IN p_texto TEXT
)
BEGIN
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_id_aluno_denuncia INT DEFAULT NULL;
    DECLARE v_status_sala VARCHAR(20) DEFAULT NULL;
    DECLARE v_terminal TINYINT DEFAULT 0;
    DECLARE v_id_mensagem INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_texto IS NULL OR TRIM(p_texto) = '' OR CHAR_LENGTH(p_texto) > 1000 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A mensagem deve possuir entre 1 e 1000 caracteres';
    END IF;

    SELECT MAX(usuario.id)
      INTO v_id_usuario
      FROM tbl_aluno AS aluno
      INNER JOIN tbl_usuario AS usuario ON usuario.id = aluno.id_usuario
     WHERE aluno.id = p_id_aluno;

    IF v_id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado';
    END IF;

    START TRANSACTION;

    SELECT denuncia.id_aluno, chat.status_sala, status_denuncia.terminal
      INTO v_id_aluno_denuncia, v_status_sala, v_terminal
      FROM tbl_chat_anonimo AS chat
      INNER JOIN tbl_denuncia AS denuncia ON denuncia.id = chat.id_denuncia
      LEFT JOIN tbl_status_denuncia AS status_denuncia ON status_denuncia.id = denuncia.id_status_denuncia
     WHERE chat.id = p_id_chat_anonimo
     FOR UPDATE;

    IF v_id_aluno_denuncia IS NULL OR v_id_aluno_denuncia <> p_id_aluno THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Conversa nao encontrada para este estudante';
    END IF;

    IF v_status_sala <> 'aberta' OR COALESCE(v_terminal, 0) = 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O chat desta denuncia esta encerrado';
    END IF;

    INSERT INTO tbl_mensagem_chat (
        texto, data_hora, enviada_pela_instituicao, remetente_tipo,
        id_usuario_remetente, id_chat_anonimo, id_funcionario_remetente
    ) VALUES (
        TRIM(p_texto), NOW(), 0, 'estudante',
        v_id_usuario, p_id_chat_anonimo, NULL
    );

    SET v_id_mensagem = LAST_INSERT_ID();

    UPDATE tbl_chat_anonimo
       SET ultima_atualizacao = NOW()
     WHERE id = p_id_chat_anonimo;

    COMMIT;

    SELECT v_id_mensagem AS id_mensagem,
           p_id_chat_anonimo AS id_chat_anonimo,
           'estudante' AS remetente_tipo;
END$$

DROP PROCEDURE IF EXISTS sp_registrar_mensagem_chat_instituicao$$
CREATE PROCEDURE sp_registrar_mensagem_chat_instituicao(
    IN p_id_chat_anonimo INT,
    IN p_id_funcionario INT,
    IN p_texto TEXT
)
BEGIN
    DECLARE v_id_denuncia INT DEFAULT NULL;
    DECLARE v_id_instituicao INT DEFAULT NULL;
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_status_sala VARCHAR(20) DEFAULT NULL;
    DECLARE v_terminal TINYINT DEFAULT 0;
    DECLARE v_id_mensagem INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_texto IS NULL OR TRIM(p_texto) = '' OR CHAR_LENGTH(p_texto) > 1000 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A mensagem deve possuir entre 1 e 1000 caracteres';
    END IF;

    SELECT funcionario.id_usuario
      INTO v_id_usuario
      FROM tbl_funcionario AS funcionario
     WHERE funcionario.id = p_id_funcionario
     LIMIT 1;

    IF v_id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Funcionario nao encontrado';
    END IF;

    START TRANSACTION;

    SELECT chat.id_denuncia, denuncia.id_instituicao,
           chat.status_sala, status_denuncia.terminal
      INTO v_id_denuncia, v_id_instituicao, v_status_sala, v_terminal
      FROM tbl_chat_anonimo AS chat
      INNER JOIN tbl_denuncia AS denuncia ON denuncia.id = chat.id_denuncia
      LEFT JOIN tbl_status_denuncia AS status_denuncia ON status_denuncia.id = denuncia.id_status_denuncia
     WHERE chat.id = p_id_chat_anonimo
     FOR UPDATE;

    IF v_id_denuncia IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Conversa de denuncia nao encontrada';
    END IF;

    IF fn_funcionario_vinculado_instituicao(p_id_funcionario, v_id_instituicao) = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Funcionario nao possui permissao para esta denuncia';
    END IF;

    IF v_status_sala <> 'aberta' OR COALESCE(v_terminal, 0) = 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O chat desta denuncia esta encerrado';
    END IF;

    INSERT INTO tbl_mensagem_chat (
        texto, data_hora, enviada_pela_instituicao, remetente_tipo,
        id_usuario_remetente, id_chat_anonimo, id_funcionario_remetente
    ) VALUES (
        TRIM(p_texto), NOW(), 1, 'instituicao',
        v_id_usuario, p_id_chat_anonimo, p_id_funcionario
    );

    SET v_id_mensagem = LAST_INSERT_ID();

    UPDATE tbl_chat_anonimo
       SET ultima_atualizacao = NOW()
     WHERE id = p_id_chat_anonimo;

    COMMIT;

    SELECT v_id_mensagem AS id_mensagem,
           p_id_chat_anonimo AS id_chat_anonimo,
           'instituicao' AS remetente_tipo;
END$$

DROP PROCEDURE IF EXISTS sp_atualizar_status_denuncia_instituicao$$
CREATE PROCEDURE sp_atualizar_status_denuncia_instituicao(
    IN p_id_denuncia INT,
    IN p_id_funcionario INT,
    IN p_status VARCHAR(60)
)
BEGIN
    DECLARE v_id_instituicao INT DEFAULT NULL;
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_id_status_atual INT DEFAULT NULL;
    DECLARE v_ordem_atual INT DEFAULT 0;
    DECLARE v_terminal_atual TINYINT DEFAULT 0;
    DECLARE v_id_status_novo INT DEFAULT NULL;
    DECLARE v_codigo_novo VARCHAR(40) DEFAULT NULL;
    DECLARE v_nome_novo VARCHAR(80) DEFAULT NULL;
    DECLARE v_ordem_nova INT DEFAULT 0;
    DECLARE v_terminal_novo TINYINT DEFAULT 0;
    DECLARE v_id_historico INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SELECT funcionario.id_usuario
      INTO v_id_usuario
      FROM tbl_funcionario AS funcionario
     WHERE funcionario.id = p_id_funcionario
     LIMIT 1;

    START TRANSACTION;

    SELECT denuncia.id_instituicao, denuncia.id_status_denuncia,
           COALESCE(status_atual.ordem, 0), COALESCE(status_atual.terminal, 0)
      INTO v_id_instituicao, v_id_status_atual, v_ordem_atual, v_terminal_atual
      FROM tbl_denuncia AS denuncia
      LEFT JOIN tbl_status_denuncia AS status_atual
        ON status_atual.id = denuncia.id_status_denuncia
     WHERE denuncia.id = p_id_denuncia
     LIMIT 1
     FOR UPDATE;

    IF v_id_instituicao IS NULL OR v_id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Denuncia ou funcionario nao encontrado';
    END IF;

    IF fn_funcionario_vinculado_instituicao(p_id_funcionario, v_id_instituicao) = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Funcionario nao possui permissao para esta denuncia';
    END IF;

    IF p_status IS NULL OR TRIM(p_status) = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Status da denuncia obrigatorio';
    END IF;

    SELECT id, codigo, nome, ordem, terminal
      INTO v_id_status_novo, v_codigo_novo, v_nome_novo, v_ordem_nova, v_terminal_novo
      FROM tbl_status_denuncia
     WHERE ativo = 1
       AND (LOWER(codigo) = LOWER(TRIM(p_status))
            OR LOWER(nome) = LOWER(TRIM(p_status)))
     LIMIT 1;

    IF v_id_status_novo IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Status de denuncia nao cadastrado';
    END IF;

    IF v_terminal_atual = 1 AND v_id_status_novo <> v_id_status_atual THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Uma denuncia encerrada nao pode receber outro status';
    END IF;

    IF v_ordem_nova < v_ordem_atual THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O status da denuncia nao pode retroceder';
    END IF;

    UPDATE tbl_denuncia
       SET id_status_denuncia = v_id_status_novo
     WHERE id = p_id_denuncia;

    INSERT INTO tbl_historico_status_denuncia (
        data_hora, id_denuncia, nome, codigo,
        id_status_denuncia, id_usuario_responsavel
    ) VALUES (
        NOW(), p_id_denuncia, v_nome_novo, v_codigo_novo,
        v_id_status_novo, v_id_usuario
    );

    SET v_id_historico = LAST_INSERT_ID();

    UPDATE tbl_chat_anonimo
       SET id_historico_status = v_id_historico,
           ultima_atualizacao = NOW(),
           status_sala = CASE WHEN v_terminal_novo = 1 THEN 'encerrada' ELSE status_sala END,
           encerrado_em = CASE WHEN v_terminal_novo = 1 THEN COALESCE(encerrado_em, NOW()) ELSE encerrado_em END
     WHERE id_denuncia = p_id_denuncia;

    INSERT INTO tbl_auditoria_denuncia (
        id_denuncia, id_usuario, acao, detalhe
    ) VALUES (
        p_id_denuncia, v_id_usuario, 'status_atualizado',
        JSON_OBJECT('codigo', v_codigo_novo, 'nome', v_nome_novo)
    );

    COMMIT;

    SELECT v_id_historico AS id_historico_status,
           p_id_denuncia AS id_denuncia,
           v_codigo_novo AS codigo_status,
           v_nome_novo AS status;
END$$

-- ============================================================================
-- 7. VINCULO INSTITUCIONAL DO ESTUDANTE
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_usar_codigo_acesso_turma$$
CREATE PROCEDURE sp_usar_codigo_acesso_turma(
    IN p_id_aluno INT,
    IN p_codigo_hash CHAR(64),
    IN p_id_turno INT
)
BEGIN
    DECLARE v_id_codigo INT DEFAULT NULL;
    DECLARE v_id_turma INT DEFAULT NULL;
    DECLARE v_id_instituicao INT DEFAULT NULL;
    DECLARE v_id_turno_turma INT DEFAULT NULL;
    DECLARE v_id_turno_final INT DEFAULT NULL;
    DECLARE v_total_usos INT DEFAULT 0;
    DECLARE v_max_usos INT DEFAULT NULL;
    DECLARE v_expira_em DATETIME DEFAULT NULL;
    DECLARE v_revogado_em DATETIME DEFAULT NULL;
    DECLARE v_ativo TINYINT DEFAULT 0;
    DECLARE v_id_matricula INT DEFAULT NULL;
    DECLARE v_id_matricula_existente INT DEFAULT NULL;
    DECLARE v_id_uso INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_codigo_hash IS NULL OR CHAR_LENGTH(TRIM(p_codigo_hash)) <> 64 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Hash do codigo de acesso invalido';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM tbl_aluno WHERE id = p_id_aluno) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado';
    END IF;

    START TRANSACTION;

    SELECT id, id_turma, id_instituicao, total_usos, max_usos,
           expira_em, revogado_em, ativo
      INTO v_id_codigo, v_id_turma, v_id_instituicao, v_total_usos,
           v_max_usos, v_expira_em, v_revogado_em, v_ativo
      FROM tbl_turma_codigo_acesso
     WHERE codigo_hash = TRIM(p_codigo_hash)
     LIMIT 1
     FOR UPDATE;

    IF v_id_codigo IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Codigo de acesso nao encontrado';
    END IF;

    IF v_ativo <> 1 OR v_revogado_em IS NOT NULL OR v_expira_em <= NOW() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Codigo de acesso expirado ou revogado';
    END IF;

    IF v_max_usos IS NOT NULL AND v_total_usos >= v_max_usos THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Codigo de acesso atingiu o limite de utilizacoes';
    END IF;

    SELECT MAX(id_turno)
      INTO v_id_turno_turma
      FROM tbl_turma
     WHERE id = v_id_turma
       AND ativa = 1;

    IF NOT EXISTS (SELECT 1 FROM tbl_turma WHERE id = v_id_turma AND ativa = 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Turma vinculada ao codigo nao esta ativa';
    END IF;

    IF v_id_turno_turma IS NOT NULL AND p_id_turno IS NOT NULL
       AND v_id_turno_turma <> p_id_turno THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O turno informado nao corresponde ao turno da turma';
    END IF;

    SET v_id_turno_final = COALESCE(v_id_turno_turma, p_id_turno);

    IF v_id_turno_final IS NULL OR NOT EXISTS (
        SELECT 1 FROM tbl_turno WHERE id = v_id_turno_final
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A turma precisa possuir um turno valido para efetivar a matricula';
    END IF;

    SELECT MAX(id_matricula)
      INTO v_id_matricula_existente
      FROM tbl_turma_codigo_acesso_uso
     WHERE id_codigo_acesso = v_id_codigo
       AND id_aluno = p_id_aluno;

    IF v_id_matricula_existente IS NOT NULL THEN
        COMMIT;
        SELECT v_id_matricula_existente AS id_matricula,
               v_id_instituicao AS id_instituicao,
               v_id_turma AS id_turma,
               1 AS repeticao_idempotente;
    ELSE
        IF EXISTS (
            SELECT 1 FROM tbl_matricula
             WHERE id_aluno = p_id_aluno
               AND id_instituicao = v_id_instituicao
               AND ativa = 1
        ) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Estudante ja possui vinculo ativo com esta instituicao';
        END IF;

        INSERT INTO tbl_matricula (
            data_de_entrada, ativa, id_aluno, id_turma,
            id_turno, id_instituicao, nivel, xp_atual
        ) VALUES (
            CURDATE(), 1, p_id_aluno, v_id_turma,
            v_id_turno_final, v_id_instituicao, 1, 0
        );

        SET v_id_matricula = LAST_INSERT_ID();

        INSERT INTO tbl_turma_codigo_acesso_uso (
            id_codigo_acesso, id_aluno, id_matricula, utilizado_em
        ) VALUES (
            v_id_codigo, p_id_aluno, v_id_matricula, NOW()
        );

        UPDATE tbl_turma_codigo_acesso
           SET total_usos = total_usos + 1,
               utilizado_em = COALESCE(utilizado_em, NOW())
         WHERE id = v_id_codigo;

        INSERT INTO tbl_preferencia_vinculo_institucional (
            id_aluno, id_instituicao, notificacoes_ativas
        ) VALUES (
            p_id_aluno, v_id_instituicao, 1
        )
        ON DUPLICATE KEY UPDATE notificacoes_ativas = VALUES(notificacoes_ativas);

        COMMIT;

        SELECT v_id_matricula AS id_matricula,
               v_id_instituicao AS id_instituicao,
               v_id_turma AS id_turma,
               0 AS repeticao_idempotente;
    END IF;
END$$

DROP PROCEDURE IF EXISTS sp_desvincular_aluno_instituicao$$
CREATE PROCEDURE sp_desvincular_aluno_instituicao(
    IN p_id_aluno INT,
    IN p_id_instituicao INT
)
BEGIN
    DECLARE v_matriculas_atualizadas INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    UPDATE tbl_matricula
       SET ativa = 0,
           data_de_saida = COALESCE(data_de_saida, NOW())
     WHERE id_aluno = p_id_aluno
       AND id_instituicao = p_id_instituicao
       AND ativa = 1;

    SET v_matriculas_atualizadas = ROW_COUNT();

    IF v_matriculas_atualizadas = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nao existe vinculo ativo deste estudante com a instituicao';
    END IF;

    UPDATE tbl_preferencia_vinculo_institucional
       SET notificacoes_ativas = 0,
           atualizado_em = NOW()
     WHERE id_aluno = p_id_aluno
       AND id_instituicao = p_id_instituicao;

    COMMIT;

    SELECT v_matriculas_atualizadas AS matriculas_desvinculadas;
END$$

DROP PROCEDURE IF EXISTS sp_atualizar_preferencia_vinculo_institucional$$
CREATE PROCEDURE sp_atualizar_preferencia_vinculo_institucional(
    IN p_id_aluno INT,
    IN p_id_instituicao INT,
    IN p_notificacoes_ativas TINYINT
)
BEGIN
    IF p_notificacoes_ativas IS NULL OR p_notificacoes_ativas NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A preferencia de notificacoes deve ser 0 ou 1';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_matricula
         WHERE id_aluno = p_id_aluno
           AND id_instituicao = p_id_instituicao
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui vinculo ativo com esta instituicao';
    END IF;

    INSERT INTO tbl_preferencia_vinculo_institucional (
        id_aluno, id_instituicao, notificacoes_ativas
    ) VALUES (
        p_id_aluno, p_id_instituicao, p_notificacoes_ativas
    )
    ON DUPLICATE KEY UPDATE
        notificacoes_ativas = VALUES(notificacoes_ativas),
        atualizado_em = NOW();

    SELECT id_aluno, id_instituicao, notificacoes_ativas, atualizado_em
      FROM tbl_preferencia_vinculo_institucional
     WHERE id_aluno = p_id_aluno
       AND id_instituicao = p_id_instituicao;
END$$

-- ============================================================================
-- 8. AVALIACAO DE AULA
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_registrar_avaliacao_aula$$
CREATE PROCEDURE sp_registrar_avaliacao_aula(
    IN p_id_aluno INT,
    IN p_id_matricula INT,
    IN p_id_materia_turma INT,
    IN p_id_aula_ocorrencia BIGINT UNSIGNED,
    IN p_data_aula DATE,
    IN p_data_avaliacao DATE,
    IN p_data_hora_registro DATETIME,
    IN p_descricao TEXT,
    IN p_id_humor TINYINT,
    IN p_anonima TINYINT,
    IN p_nivel_estresse TINYINT UNSIGNED,
    IN p_audio_url VARCHAR(255),
    IN p_id_midia_audio BIGINT UNSIGNED,
    IN p_marca_pagina TINYINT,
    IN p_cor_marca_pagina VARCHAR(30),
    IN p_fatores JSON,
    IN p_fotos JSON,
    IN p_chave_idempotencia VARCHAR(100)
)
BEGIN
    DECLARE v_id_turma INT DEFAULT NULL;
    DECLARE v_id_materia INT DEFAULT NULL;
    DECLARE v_id_materia_aluno INT DEFAULT NULL;
    DECLARE v_id_avaliacao INT DEFAULT NULL;
    DECLARE v_id_foto INT DEFAULT NULL;
    DECLARE v_id_midia BIGINT UNSIGNED DEFAULT NULL;
    DECLARE v_id_fator INT DEFAULT NULL;
    DECLARE v_total INT DEFAULT 0;
    DECLARE v_indice INT DEFAULT 0;
    DECLARE v_horario_inicio TIME DEFAULT NULL;
    DECLARE v_status_aula VARCHAR(20) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_id_aluno IS NULL OR p_id_matricula IS NULL
       OR p_id_materia_turma IS NULL OR p_data_aula IS NULL
       OR p_id_humor IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante, matricula, aula, data e humor sao obrigatorios';
    END IF;

    IF p_anonima IS NULL OR p_anonima NOT IN (0, 1)
       OR p_marca_pagina IS NULL OR p_marca_pagina NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Os campos anonima e marca_pagina devem ser 0 ou 1';
    END IF;

    IF p_nivel_estresse IS NOT NULL AND p_nivel_estresse > 10 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O nivel de estresse deve estar entre 0 e 10';
    END IF;

    IF p_chave_idempotencia IS NOT NULL
       AND (CHAR_LENGTH(TRIM(p_chave_idempotencia)) < 8
            OR CHAR_LENGTH(p_chave_idempotencia) > 100) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A chave de idempotencia deve possuir de 8 a 100 caracteres';
    END IF;

    IF p_fatores IS NOT NULL AND JSON_TYPE(p_fatores) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Os fatores de impacto devem ser enviados em um array JSON';
    END IF;

    IF p_fotos IS NOT NULL AND JSON_TYPE(p_fotos) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'As fotos devem ser enviadas em um array JSON';
    END IF;

    IF p_fotos IS NOT NULL AND JSON_LENGTH(p_fotos) > 4 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A avaliacao permite no maximo quatro fotos';
    END IF;

    START TRANSACTION;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_matricula
         WHERE id = p_id_matricula
           AND id_aluno = p_id_aluno
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Matricula ativa nao encontrada para este estudante';
    END IF;

    SELECT materia_turma.id_turma, materia_turma.id_materia,
           materia_turma.horario_inicio
      INTO v_id_turma, v_id_materia, v_horario_inicio
      FROM tbl_materia_turma AS materia_turma
      INNER JOIN tbl_matricula AS matricula
        ON matricula.id_turma = materia_turma.id_turma
     WHERE materia_turma.id = p_id_materia_turma
       AND materia_turma.ativo = 1
       AND matricula.id = p_id_matricula
       AND matricula.id_aluno = p_id_aluno
       AND matricula.ativa = 1
     LIMIT 1;

    IF v_id_turma IS NULL OR v_id_materia IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Aula nao pertence a turma da matricula ativa';
    END IF;

    IF p_data_aula > CURDATE()
       OR (p_data_aula = CURDATE() AND v_horario_inicio > CURRENT_TIME()) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nao e permitido avaliar uma aula futura';
    END IF;

    IF p_id_aula_ocorrencia IS NOT NULL THEN
        SELECT status, horario_inicio
          INTO v_status_aula, v_horario_inicio
          FROM tbl_aula_ocorrencia
         WHERE id = p_id_aula_ocorrencia
           AND id_materia_turma = p_id_materia_turma
           AND data_aula = p_data_aula
         LIMIT 1;

        IF v_status_aula IS NULL OR v_status_aula = 'cancelada' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Ocorrencia de aula nao encontrada ou cancelada';
        END IF;

        IF p_data_aula = CURDATE() AND v_horario_inicio > CURRENT_TIME() THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'A aula ainda nao comecou';
        END IF;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM tbl_humor WHERE id = p_id_humor AND ativo = 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Humor selecionado nao encontrado ou inativo';
    END IF;

    SELECT MAX(id)
      INTO v_id_materia_aluno
      FROM tbl_materia_aluno
     WHERE id_materia = v_id_materia
       AND id_aluno = p_id_aluno;

    IF v_id_materia_aluno IS NULL THEN
        INSERT INTO tbl_materia_aluno (id_materia, id_aluno)
        VALUES (v_id_materia, p_id_aluno);
        SET v_id_materia_aluno = LAST_INSERT_ID();
    END IF;

    SELECT id
      INTO v_id_avaliacao
      FROM tbl_avaliacao_materia
     WHERE id_matricula = p_id_matricula
       AND id_materia_turma = p_id_materia_turma
       AND data_aula = p_data_aula
     LIMIT 1
     FOR UPDATE;

    IF v_id_avaliacao IS NULL THEN
        INSERT INTO tbl_avaliacao_materia (
            data_avaliacao, descricao, id_materia_aluno, id_humor,
            audio_url, data_aula, data_hora_registro, anonima,
            nivel_estresse, chave_idempotencia, id_matricula,
            id_materia_turma, id_aula_ocorrencia, id_midia_audio,
            marca_pagina, cor_marca_pagina
        ) VALUES (
            COALESCE(p_data_avaliacao, CURDATE()), p_descricao,
            v_id_materia_aluno, p_id_humor, p_audio_url, p_data_aula,
            COALESCE(p_data_hora_registro, NOW()), p_anonima,
            p_nivel_estresse, p_chave_idempotencia, p_id_matricula,
            p_id_materia_turma, p_id_aula_ocorrencia, p_id_midia_audio,
            p_marca_pagina, p_cor_marca_pagina
        );
        SET v_id_avaliacao = LAST_INSERT_ID();
    ELSE
        UPDATE tbl_avaliacao_materia
           SET data_avaliacao = COALESCE(p_data_avaliacao, data_avaliacao),
               descricao = p_descricao,
               id_materia_aluno = v_id_materia_aluno,
               id_humor = p_id_humor,
               audio_url = p_audio_url,
               data_hora_registro = COALESCE(p_data_hora_registro, data_hora_registro),
               anonima = p_anonima,
               nivel_estresse = p_nivel_estresse,
               chave_idempotencia = COALESCE(p_chave_idempotencia, chave_idempotencia),
               id_aula_ocorrencia = p_id_aula_ocorrencia,
               id_midia_audio = p_id_midia_audio,
               marca_pagina = p_marca_pagina,
               cor_marca_pagina = p_cor_marca_pagina
         WHERE id = v_id_avaliacao;

        DELETE FROM tbl_avaliacao_fator_impacto
         WHERE id_avaliacao_materia = v_id_avaliacao;

        -- Remove apenas os vinculos antigos; os registros de midia continuam
        -- preservados para nao apagar arquivos que possam estar em uso externo.
        DELETE FROM tbl_foto_avaliacao
         WHERE id_avaliacao_materia = v_id_avaliacao;
    END IF;

    IF p_fatores IS NOT NULL THEN
        SET v_total = JSON_LENGTH(p_fatores);
        SET v_indice = 0;
        WHILE v_indice < v_total DO
            SET v_id_fator = CAST(
                JSON_UNQUOTE(JSON_EXTRACT(p_fatores, CONCAT('$[', v_indice, ']')))
                AS UNSIGNED
            );

            IF v_id_fator IS NULL OR NOT EXISTS (
                SELECT 1 FROM tbl_fator_impacto
                 WHERE id = v_id_fator AND ativo = 1
            ) THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'Um dos fatores de impacto nao existe ou esta inativo';
            END IF;

            INSERT INTO tbl_avaliacao_fator_impacto (
                id_avaliacao_materia, id_fator_impacto
            ) VALUES (
                v_id_avaliacao, v_id_fator
            );

            SET v_indice = v_indice + 1;
        END WHILE;
    END IF;

    IF p_fotos IS NOT NULL THEN
        SET v_total = JSON_LENGTH(p_fotos);
        SET v_indice = 0;
        WHILE v_indice < v_total DO
            SET v_id_midia = CAST(
                JSON_UNQUOTE(JSON_EXTRACT(p_fotos, CONCAT('$[', v_indice, ']')))
                AS UNSIGNED
            );

            IF v_id_midia IS NULL OR NOT EXISTS (
                SELECT 1 FROM tbl_midia
                 WHERE id = v_id_midia AND estado = 'ativo'
            ) THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'Uma das midias de foto nao existe ou nao esta ativa';
            END IF;

            INSERT INTO tbl_foto (id_midia)
            VALUES (v_id_midia);
            SET v_id_foto = LAST_INSERT_ID();

            INSERT INTO tbl_foto_avaliacao (id_avaliacao_materia, id_foto)
            VALUES (v_id_avaliacao, v_id_foto);

            SET v_indice = v_indice + 1;
        END WHILE;
    END IF;

    COMMIT;

    SELECT v_id_avaliacao AS id_avaliacao_materia,
           p_id_matricula AS id_matricula,
           p_id_materia_turma AS id_materia_turma,
           p_data_aula AS data_aula;
END$$

-- ============================================================================
-- 9. PARTICIPACAO EM EVENTOS E LEITURA DE COMUNICADOS
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_inscrever_evento_estudante$$
CREATE PROCEDURE sp_inscrever_evento_estudante(
    IN p_id_aluno INT,
    IN p_id_evento INT
)
BEGIN
    DECLARE v_id_instituicao INT DEFAULT NULL;
    DECLARE v_status_evento VARCHAR(20) DEFAULT NULL;
    DECLARE v_custo DECIMAL(8,2) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_id_aluno IS NULL OR p_id_evento IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante e evento sao obrigatorios.';
    END IF;

    START TRANSACTION;

    SELECT id_instituicao, status, custo
      INTO v_id_instituicao, v_status_evento, v_custo
      FROM tbl_evento
     WHERE id = p_id_evento
     LIMIT 1
     FOR UPDATE;

    IF v_id_instituicao IS NULL OR v_status_evento <> 'publicado' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Evento nao encontrado ou nao publicado.';
    END IF;

    IF COALESCE(v_custo, 0) < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O custo do evento nao pode ser negativo.';
    END IF;

    IF COALESCE(v_custo, 0) > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Evento pago exige pagamento Pix aprovado pela API de Instituicao; inscricao direta bloqueada.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_matricula
         WHERE id_aluno = p_id_aluno
           AND id_instituicao = v_id_instituicao
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui matricula ativa nesta instituicao.';
    END IF;

    IF EXISTS (SELECT 1 FROM tbl_evento_turma WHERE id_evento = p_id_evento)
       AND NOT EXISTS (
           SELECT 1
             FROM tbl_evento_turma AS evento_turma
             INNER JOIN tbl_matricula AS matricula
               ON matricula.id_turma = evento_turma.id_turma
            WHERE evento_turma.id_evento = p_id_evento
              AND matricula.id_aluno = p_id_aluno
              AND matricula.id_instituicao = v_id_instituicao
              AND matricula.ativa = 1
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Evento restrito a outras turmas.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_evento
         WHERE id = p_id_evento
           AND TIMESTAMP(data_evento, horario_fim) > NOW()
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O periodo de inscricao do evento ja terminou.';
    END IF;

    INSERT INTO tbl_evento_participacao (id_evento, id_aluno, status)
    VALUES (p_id_evento, p_id_aluno, 'inscrito')
    ON DUPLICATE KEY UPDATE
        status = CASE WHEN status = 'cancelado' THEN 'inscrito' ELSE status END,
        atualizado_em = NOW();

    COMMIT;

    SELECT id, id_evento, id_aluno, status, inscrito_em
      FROM tbl_evento_participacao
     WHERE id_evento = p_id_evento
       AND id_aluno = p_id_aluno;
END$$

DROP PROCEDURE IF EXISTS sp_cancelar_inscricao_evento_estudante$$
CREATE PROCEDURE sp_cancelar_inscricao_evento_estudante(
    IN p_id_aluno INT,
    IN p_id_evento INT
)
BEGIN
    DECLARE v_custo DECIMAL(8,2) DEFAULT NULL;
    DECLARE v_id_evento INT DEFAULT NULL;
    DECLARE v_atualizadas INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT id, custo
      INTO v_id_evento, v_custo
      FROM tbl_evento
     WHERE id = p_id_evento
     LIMIT 1
     FOR UPDATE;

    IF v_id_evento IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Evento nao encontrado.';
    END IF;

    IF COALESCE(v_custo, 0) > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cancelamento de evento pago deve passar pela API de Instituicao para aplicar a politica de reembolso.';
    END IF;

    UPDATE tbl_evento_participacao
       SET status = 'cancelado',
           atualizado_em = NOW()
     WHERE id_evento = p_id_evento
       AND id_aluno = p_id_aluno
       AND status IN ('inscrito', 'confirmado');

    SET v_atualizadas = ROW_COUNT();

    IF v_atualizadas = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Inscricao ativa nao encontrada para este evento.';
    END IF;

    COMMIT;

    SELECT id, id_evento, id_aluno, status, atualizado_em
      FROM tbl_evento_participacao
     WHERE id_evento = p_id_evento
       AND id_aluno = p_id_aluno;
END$$

DROP PROCEDURE IF EXISTS sp_marcar_comunicado_lido_estudante$$
CREATE PROCEDURE sp_marcar_comunicado_lido_estudante(
    IN p_id_aluno INT,
    IN p_id_comunicado INT
)
BEGIN
    DECLARE v_id_instituicao INT DEFAULT NULL;

    SELECT id_instituicao
      INTO v_id_instituicao
      FROM tbl_comunicado
     WHERE id = p_id_comunicado
       AND status = 'publicado'
     LIMIT 1;

    IF v_id_instituicao IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Comunicado nao encontrado ou nao publicado';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_matricula
         WHERE id_aluno = p_id_aluno
           AND id_instituicao = v_id_instituicao
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui matricula ativa nesta instituicao';
    END IF;

    IF EXISTS (SELECT 1 FROM tbl_comunicado_sala WHERE id_comunicado = p_id_comunicado)
       AND NOT EXISTS (
           SELECT 1
             FROM tbl_comunicado_sala AS comunicado_sala
             INNER JOIN tbl_materia_turma AS materia_turma
               ON materia_turma.id_sala = comunicado_sala.id_sala
             INNER JOIN tbl_matricula AS matricula
               ON matricula.id_turma = materia_turma.id_turma
            WHERE comunicado_sala.id_comunicado = p_id_comunicado
              AND matricula.id_aluno = p_id_aluno
              AND matricula.id_instituicao = v_id_instituicao
              AND matricula.ativa = 1
              AND materia_turma.ativo = 1
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Comunicado direcionado a outra sala';
    END IF;

    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    VALUES (p_id_comunicado, p_id_aluno, NOW())
    ON DUPLICATE KEY UPDATE visualizado_em = NOW();

    UPDATE tbl_notificacao
       SET lida = 1,
           lida_em = COALESCE(lida_em, NOW())
     WHERE id_aluno = p_id_aluno
       AND id_comunicado = p_id_comunicado;

    SELECT id, id_comunicado, id_aluno, visualizado_em
      FROM tbl_comunicado_leitura
     WHERE id_comunicado = p_id_comunicado
       AND id_aluno = p_id_aluno;
END$$

-- ============================================================================
-- 10. AVALIACAO DE REDE DE APOIO
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_avaliar_rede_apoio$$
CREATE PROCEDURE sp_avaliar_rede_apoio(
    IN p_id_aluno INT,
    IN p_id_rede_de_apoio INT,
    IN p_nota TINYINT UNSIGNED,
    IN p_comentario VARCHAR(1000)
)
BEGIN
    IF p_nota IS NULL OR p_nota < 1 OR p_nota > 5 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A avaliacao deve ser uma nota de 1 a 5';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM tbl_instituicao_rede_apoio AS vinculo
          INNER JOIN tbl_matricula AS matricula
            ON matricula.id_instituicao = vinculo.id_instituicao
         WHERE vinculo.id_rede_de_apoio = p_id_rede_de_apoio
           AND vinculo.ativa = 1
           AND matricula.id_aluno = p_id_aluno
           AND matricula.ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui vinculo com uma instituicao que disponibilize esta rede de apoio';
    END IF;

    INSERT INTO tbl_avaliacao_rede_apoio (
        id_rede_de_apoio, id_aluno, nota, comentario, status
    ) VALUES (
        p_id_rede_de_apoio, p_id_aluno, p_nota, p_comentario, 'publicada'
    )
    ON DUPLICATE KEY UPDATE
        nota = VALUES(nota),
        comentario = VALUES(comentario),
        status = 'publicada',
        atualizada_em = NOW();

    SELECT id, id_rede_de_apoio, id_aluno, nota, comentario,
           status, criada_em, atualizada_em
      FROM tbl_avaliacao_rede_apoio
     WHERE id_rede_de_apoio = p_id_rede_de_apoio
       AND id_aluno = p_id_aluno;
END$$

-- ============================================================================
-- 11. SNAPSHOTS AGREGADOS DE BEM-ESTAR INSTITUCIONAL
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_registrar_snapshot_indicador_instituicao$$
CREATE PROCEDURE sp_registrar_snapshot_indicador_instituicao(
    IN p_id_instituicao INT,
    IN p_id_indicador INT,
    IN p_id_curso INT,
    IN p_id_turma INT,
    IN p_periodo_tipo VARCHAR(10),
    IN p_periodo_inicio DATE,
    IN p_periodo_fim DATE,
    IN p_valor DECIMAL(8,3),
    IN p_numerador DECIMAL(14,3),
    IN p_denominador DECIMAL(14,3),
    IN p_tamanho_amostra INT UNSIGNED
)
BEGIN
    DECLARE v_id_snapshot BIGINT UNSIGNED DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_periodo_tipo NOT IN ('dia', 'semana', 'mes')
       OR p_periodo_inicio IS NULL OR p_periodo_fim IS NULL
       OR p_periodo_fim < p_periodo_inicio
       OR p_valor IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Periodo ou valor do indicador invalido';
    END IF;

    IF p_id_curso IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM tbl_curso
         WHERE id = p_id_curso
           AND id_instituicao = p_id_instituicao
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Curso nao pertence a instituicao informada';
    END IF;

    IF p_id_turma IS NOT NULL AND NOT EXISTS (
        SELECT 1
          FROM tbl_turma AS turma
          INNER JOIN tbl_curso AS curso ON curso.id = turma.id_curso
         WHERE turma.id = p_id_turma
           AND curso.id_instituicao = p_id_instituicao
           AND (p_id_curso IS NULL OR turma.id_curso = p_id_curso)
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Turma nao pertence ao curso ou instituicao informada';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_indicador_tipo
         WHERE id = p_id_indicador AND ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Indicador nao encontrado ou inativo';
    END IF;

    START TRANSACTION;

    DELETE FROM tbl_indicador_instituicao_snapshot
     WHERE id_instituicao = p_id_instituicao
       AND id_indicador = p_id_indicador
       AND (id_curso <=> p_id_curso)
       AND (id_turma <=> p_id_turma)
       AND periodo_tipo = p_periodo_tipo
       AND periodo_inicio = p_periodo_inicio
       AND periodo_fim = p_periodo_fim;

    INSERT INTO tbl_indicador_instituicao_snapshot (
        id_instituicao, id_indicador, id_curso, id_turma,
        periodo_tipo, periodo_inicio, periodo_fim, valor,
        numerador, denominador, tamanho_amostra, gerado_em
    ) VALUES (
        p_id_instituicao, p_id_indicador, p_id_curso, p_id_turma,
        p_periodo_tipo, p_periodo_inicio, p_periodo_fim, p_valor,
        p_numerador, p_denominador, COALESCE(p_tamanho_amostra, 0), NOW()
    );

    SET v_id_snapshot = LAST_INSERT_ID();

    COMMIT;

    SELECT v_id_snapshot AS id_snapshot,
           p_id_instituicao AS id_instituicao,
           p_id_indicador AS id_indicador,
           p_valor AS valor;
END$$

-- ============================================================================
-- 12. REGISTRO, IDENTIFICACAO E ENCERRAMENTO DE DENUNCIAS
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_criar_denuncia_estudante$$
CREATE PROCEDURE sp_criar_denuncia_estudante(
    IN p_id_aluno INT,
    IN p_id_instituicao INT,
    IN p_descricao_do_relato TEXT,
    IN p_data_ocorrencia DATE,
    IN p_horario_aproximado TIME,
    IN p_id_local_instituicao INT,
    IN p_local_texto VARCHAR(100),
    IN p_anonima TINYINT,
    IN p_descricao_outro VARCHAR(255),
    IN p_tipos JSON,
    IN p_envolvidos JSON,
    IN p_evidencias JSON
)
BEGIN
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_id_status INT DEFAULT NULL;
    DECLARE v_nome_status VARCHAR(80) DEFAULT NULL;
    DECLARE v_id_denuncia INT DEFAULT NULL;
    DECLARE v_id_chat INT DEFAULT NULL;
    DECLARE v_id_tipo INT DEFAULT NULL;
    DECLARE v_id_envolvido INT DEFAULT NULL;
    DECLARE v_indice INT DEFAULT 0;
    DECLARE v_total INT DEFAULT 0;
    DECLARE v_url_evidencia VARCHAR(255) DEFAULT NULL;
    DECLARE v_id_evidencia INT DEFAULT NULL;
    DECLARE v_id_historico INT DEFAULT NULL;
    DECLARE v_primeiro_tipo INT DEFAULT NULL;
    DECLARE v_primeiro_envolvido INT DEFAULT NULL;
    DECLARE v_local VARCHAR(100) DEFAULT NULL;
    DECLARE v_protocolo VARCHAR(24) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_descricao_do_relato IS NULL OR TRIM(p_descricao_do_relato) = ''
       OR CHAR_LENGTH(p_descricao_do_relato) > 1000 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O relato deve possuir entre 1 e 1000 caracteres';
    END IF;

    IF p_anonima IS NULL OR p_anonima NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O campo anonima deve ser 0 ou 1';
    END IF;

    IF p_tipos IS NULL OR JSON_TYPE(p_tipos) <> 'ARRAY' OR JSON_LENGTH(p_tipos) = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Selecione ao menos um tipo de denuncia';
    END IF;

    IF p_envolvidos IS NULL OR JSON_TYPE(p_envolvidos) <> 'ARRAY' OR JSON_LENGTH(p_envolvidos) = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Selecione ao menos um tipo de envolvido';
    END IF;

    IF p_evidencias IS NOT NULL AND JSON_TYPE(p_evidencias) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'As evidencias devem ser enviadas em um array JSON';
    END IF;

    IF p_evidencias IS NOT NULL AND JSON_LENGTH(p_evidencias) > 4 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A denuncia permite no maximo quatro anexos';
    END IF;

    SELECT MAX(id_usuario)
      INTO v_id_usuario
      FROM tbl_aluno
     WHERE id = p_id_aluno;

    IF v_id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_matricula
         WHERE id_aluno = p_id_aluno
           AND id_instituicao = p_id_instituicao
           AND ativa = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao possui vinculo ativo com esta instituicao';
    END IF;

    IF p_id_local_instituicao IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM tbl_local_instituicao
         WHERE id = p_id_local_instituicao
           AND id_instituicao = p_id_instituicao
           AND ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Local selecionado nao pertence a instituicao ou esta inativo';
    END IF;

    SELECT MAX(id), MAX(nome)
      INTO v_id_status, v_nome_status
      FROM tbl_status_denuncia
     WHERE codigo = 'enviada' AND ativo = 1;

    IF v_id_status IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Status inicial enviada nao cadastrado';
    END IF;

    SET v_local = COALESCE(
        NULLIF(TRIM(p_local_texto), ''),
        (SELECT nome FROM tbl_local_instituicao WHERE id = p_id_local_instituicao LIMIT 1)
    );

    START TRANSACTION;

    INSERT INTO tbl_denuncia (
        protocolo, descricao_do_relato, data_hora, data_ocorrencia,
        horario_aproximado, local, anonima, identificada_em,
        id_usuario_identificacao, id_local_instituicao, id_status_denuncia,
        id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido
    ) VALUES (
        NULL, TRIM(p_descricao_do_relato), NOW(), p_data_ocorrencia,
        p_horario_aproximado, v_local, p_anonima,
        CASE WHEN p_anonima = 0 THEN NOW() ELSE NULL END,
        CASE WHEN p_anonima = 0 THEN v_id_usuario ELSE NULL END,
        p_id_local_instituicao, v_id_status, p_id_instituicao,
        p_id_aluno, NULL, NULL
    );

    SET v_id_denuncia = LAST_INSERT_ID();
    SET v_protocolo = CONCAT('BLM-', DATE_FORMAT(NOW(), '%Y%m%d'), '-', LPAD(v_id_denuncia, 8, '0'));

    UPDATE tbl_denuncia
       SET protocolo = v_protocolo
     WHERE id = v_id_denuncia;

    SET v_total = JSON_LENGTH(p_tipos);
    SET v_indice = 0;
    WHILE v_indice < v_total DO
        SET v_id_tipo = CAST(
            JSON_UNQUOTE(JSON_EXTRACT(p_tipos, CONCAT('$[', v_indice, ']')))
            AS UNSIGNED
        );

        IF v_id_tipo IS NULL OR NOT EXISTS (
            SELECT 1 FROM tbl_tipo_denuncia
             WHERE id = v_id_tipo AND ativo = 1
        ) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Um tipo de denuncia informado nao existe ou esta inativo';
        END IF;

        INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia)
        VALUES (v_id_denuncia, v_id_tipo);

        IF v_primeiro_tipo IS NULL THEN
            SET v_primeiro_tipo = v_id_tipo;
        END IF;

        SET v_indice = v_indice + 1;
    END WHILE;

    SET v_total = JSON_LENGTH(p_envolvidos);
    SET v_indice = 0;
    WHILE v_indice < v_total DO
        SET v_id_envolvido = CAST(
            JSON_UNQUOTE(JSON_EXTRACT(p_envolvidos, CONCAT('$[', v_indice, ']')))
            AS UNSIGNED
        );

        IF v_id_envolvido IS NULL OR NOT EXISTS (
            SELECT 1 FROM tbl_tipo_envolvido
             WHERE id = v_id_envolvido AND ativo = 1
        ) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Um tipo de envolvido informado nao existe ou esta inativo';
        END IF;

        INSERT INTO tbl_denuncia_envolvido (
            id_denuncia, id_tipo_envolvido, descricao_outro
        ) VALUES (
            v_id_denuncia, v_id_envolvido,
            CASE WHEN v_id_envolvido = 7 THEN p_descricao_outro ELSE NULL END
        );

        IF v_primeiro_envolvido IS NULL THEN
            SET v_primeiro_envolvido = v_id_envolvido;
        END IF;

        SET v_indice = v_indice + 1;
    END WHILE;

    UPDATE tbl_denuncia
       SET id_tipo_denuncia = v_primeiro_tipo,
           id_tipo_envolvido = v_primeiro_envolvido
     WHERE id = v_id_denuncia;

    IF p_evidencias IS NOT NULL THEN
        SET v_total = JSON_LENGTH(p_evidencias);
        SET v_indice = 0;
        WHILE v_indice < v_total DO
            SET v_url_evidencia = JSON_UNQUOTE(
                JSON_EXTRACT(p_evidencias, CONCAT('$[', v_indice, ']'))
            );

            IF v_url_evidencia IS NULL OR TRIM(v_url_evidencia) = ''
               OR CHAR_LENGTH(v_url_evidencia) > 255 THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'Uma URL de evidencia e invalida';
            END IF;

            INSERT INTO tbl_evidencia (url_arquivo)
            VALUES (TRIM(v_url_evidencia));
            SET v_id_evidencia = LAST_INSERT_ID();

            INSERT INTO tbl_denuncia_evidencia (id_denuncia, id_evidencia)
            VALUES (v_id_denuncia, v_id_evidencia);

            SET v_indice = v_indice + 1;
        END WHILE;
    END IF;

    INSERT INTO tbl_historico_status_denuncia (
        data_hora, id_denuncia, nome, codigo,
        id_status_denuncia, id_usuario_responsavel
    ) VALUES (
        NOW(), v_id_denuncia, v_nome_status, 'enviada', v_id_status, NULL
    );

    SET v_id_historico = LAST_INSERT_ID();

    INSERT INTO tbl_chat_anonimo (
        data_de_abertura, ultima_atualizacao, status_sala,
        id_denuncia, id_historico_status
    ) VALUES (
        NOW(), NOW(), 'aberta', v_id_denuncia, v_id_historico
    );

    SET v_id_chat = LAST_INSERT_ID();

    INSERT INTO tbl_auditoria_denuncia (
        id_denuncia, id_usuario, acao, detalhe
    ) VALUES (
        v_id_denuncia, v_id_usuario, 'denuncia_criada',
        JSON_OBJECT('anonima', p_anonima, 'id_local_instituicao', p_id_local_instituicao)
    );

    COMMIT;

    SELECT v_id_denuncia AS id_denuncia,
           v_protocolo AS protocolo,
           v_id_chat AS id_chat_anonimo,
           'enviada' AS status_codigo;
END$$

DROP PROCEDURE IF EXISTS sp_identificar_denuncia_estudante$$
CREATE PROCEDURE sp_identificar_denuncia_estudante(
    IN p_id_denuncia INT,
    IN p_id_aluno INT
)
BEGIN
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_anonima TINYINT DEFAULT NULL;
    DECLARE v_status_terminal TINYINT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SELECT MAX(id_usuario)
      INTO v_id_usuario
      FROM tbl_aluno
     WHERE id = p_id_aluno;

    IF v_id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado';
    END IF;

    START TRANSACTION;

    SELECT denuncia.anonima, COALESCE(status_denuncia.terminal, 0)
      INTO v_anonima, v_status_terminal
      FROM tbl_denuncia AS denuncia
      LEFT JOIN tbl_status_denuncia AS status_denuncia
        ON status_denuncia.id = denuncia.id_status_denuncia
     WHERE denuncia.id = p_id_denuncia
       AND denuncia.id_aluno = p_id_aluno
     FOR UPDATE;

    IF v_anonima IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Denuncia nao encontrada para este estudante';
    END IF;

    IF v_status_terminal = 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nao e possivel alterar a identificacao de uma denuncia encerrada';
    END IF;

    IF v_anonima = 0 THEN
        COMMIT;
        SELECT p_id_denuncia AS id_denuncia, 0 AS anonima, 1 AS ja_identificada;
    ELSE
        UPDATE tbl_denuncia
           SET anonima = 0,
               identificada_em = NOW(),
               id_usuario_identificacao = v_id_usuario
         WHERE id = p_id_denuncia
           AND id_aluno = p_id_aluno;

        INSERT INTO tbl_auditoria_denuncia (
            id_denuncia, id_usuario, acao, detalhe
        ) VALUES (
            p_id_denuncia, v_id_usuario, 'estudante_se_identificou',
            JSON_OBJECT('anonima', 0)
        );

        COMMIT;
        SELECT p_id_denuncia AS id_denuncia, 0 AS anonima, 0 AS ja_identificada;
    END IF;
END$$

DROP PROCEDURE IF EXISTS sp_encerrar_denuncia_estudante$$
CREATE PROCEDURE sp_encerrar_denuncia_estudante(
    IN p_id_denuncia INT,
    IN p_id_aluno INT
)
BEGIN
    DECLARE v_id_usuario INT DEFAULT NULL;
    DECLARE v_id_status INT DEFAULT NULL;
    DECLARE v_nome_status VARCHAR(80) DEFAULT NULL;
    DECLARE v_terminal TINYINT DEFAULT 0;
    DECLARE v_id_historico INT DEFAULT NULL;
    DECLARE v_id_denuncia_encontrada INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SELECT MAX(id_usuario)
      INTO v_id_usuario
      FROM tbl_aluno
     WHERE id = p_id_aluno;

    IF v_id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Estudante nao encontrado';
    END IF;

    SELECT MAX(id), MAX(nome), MAX(terminal)
      INTO v_id_status, v_nome_status, v_terminal
      FROM tbl_status_denuncia
     WHERE codigo = 'encerrada' AND ativo = 1;

    IF v_id_status IS NULL OR v_terminal <> 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Status terminal encerrada nao cadastrado corretamente';
    END IF;

    START TRANSACTION;

    SELECT id
      INTO v_id_denuncia_encontrada
      FROM tbl_denuncia
     WHERE id = p_id_denuncia
       AND id_aluno = p_id_aluno
     LIMIT 1
     FOR UPDATE;

    IF v_id_denuncia_encontrada IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Denuncia nao encontrada para este estudante';
    END IF;

    IF EXISTS (
        SELECT 1 FROM tbl_denuncia
         WHERE id = p_id_denuncia AND id_status_denuncia = v_id_status
    ) THEN
        COMMIT;
        SELECT p_id_denuncia AS id_denuncia, 'encerrada' AS status_codigo, 1 AS ja_encerrada;
    ELSE
        UPDATE tbl_denuncia
           SET id_status_denuncia = v_id_status
         WHERE id = p_id_denuncia;

        INSERT INTO tbl_historico_status_denuncia (
            data_hora, id_denuncia, nome, codigo,
            id_status_denuncia, id_usuario_responsavel
        ) VALUES (
            NOW(), p_id_denuncia, v_nome_status, 'encerrada',
            v_id_status, v_id_usuario
        );

        SET v_id_historico = LAST_INSERT_ID();

        UPDATE tbl_chat_anonimo
           SET status_sala = 'encerrada',
               encerrado_em = COALESCE(encerrado_em, NOW()),
               ultima_atualizacao = NOW(),
               id_historico_status = v_id_historico
         WHERE id_denuncia = p_id_denuncia;

        INSERT INTO tbl_auditoria_denuncia (
            id_denuncia, id_usuario, acao, detalhe
        ) VALUES (
            p_id_denuncia, v_id_usuario, 'denuncia_encerrada_pelo_estudante',
            JSON_OBJECT('status', 'encerrada')
        );

        COMMIT;
        SELECT p_id_denuncia AS id_denuncia, 'encerrada' AS status_codigo, 0 AS ja_encerrada;
    END IF;
END$$

-- ============================================================================
-- 13. CHATBOT: MENSAGENS, EXECUCAO DE IA E MODERACAO
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_registrar_mensagem_chatbot_estudante$$
CREATE PROCEDURE sp_registrar_mensagem_chatbot_estudante(
    IN p_id_aluno INT,
    IN p_id_conversa_chatbot INT,
    IN p_texto TEXT
)
BEGIN
    DECLARE v_bloqueada TINYINT DEFAULT 0;
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_id_mensagem INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_texto IS NULL OR TRIM(p_texto) = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A mensagem do chatbot nao pode estar vazia';
    END IF;

    START TRANSACTION;

    SELECT bloqueada, status_conversa
      INTO v_bloqueada, v_status
      FROM tbl_conversa_chatbot
     WHERE id = p_id_conversa_chatbot
       AND id_aluno = p_id_aluno
     LIMIT 1
     FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Conversa nao encontrada para este estudante';
    END IF;

    IF v_bloqueada = 1 OR v_status <> 'aberta' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Esta conversa do chatbot esta bloqueada ou encerrada';
    END IF;

    INSERT INTO tbl_mensagem_chatbot (
        texto, data_hora, enviada_pelo_aluno,
        remetente_tipo, moderada, id_conversa_chatbot
    ) VALUES (
        TRIM(p_texto), NOW(), 1, 'estudante', 0, p_id_conversa_chatbot
    );

    SET v_id_mensagem = LAST_INSERT_ID();

    UPDATE tbl_conversa_chatbot
       SET atualizado_em = NOW()
     WHERE id = p_id_conversa_chatbot;

    COMMIT;

    SELECT v_id_mensagem AS id_mensagem_chatbot,
           p_id_conversa_chatbot AS id_conversa_chatbot,
           'estudante' AS remetente_tipo;
END$$

DROP PROCEDURE IF EXISTS sp_finalizar_execucao_chatbot$$
CREATE PROCEDURE sp_finalizar_execucao_chatbot(
    IN p_id_aluno INT,
    IN p_id_conversa_chatbot INT,
    IN p_id_mensagem_usuario INT,
    IN p_texto_resposta TEXT,
    IN p_provedor VARCHAR(60),
    IN p_modelo VARCHAR(120),
    IN p_status_execucao VARCHAR(20),
    IN p_tokens_entrada INT UNSIGNED,
    IN p_tokens_saida INT UNSIGNED,
    IN p_duracao_ms INT UNSIGNED,
    IN p_erro_codigo VARCHAR(100),
    IN p_provedor_moderacao VARCHAR(60),
    IN p_categoria_moderacao VARCHAR(80),
    IN p_severidade DECIMAL(5,2),
    IN p_acao_moderacao VARCHAR(30),
    IN p_codigo_referencia VARCHAR(120)
)
BEGIN
    DECLARE v_bloqueada TINYINT DEFAULT 0;
    DECLARE v_status_conversa VARCHAR(20) DEFAULT NULL;
    DECLARE v_id_mensagem_assistente INT DEFAULT NULL;
    DECLARE v_id_execucao BIGINT UNSIGNED DEFAULT NULL;
    DECLARE v_id_moderacao BIGINT UNSIGNED DEFAULT NULL;
    DECLARE v_status_final VARCHAR(20) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_status_execucao NOT IN ('concluida', 'falhou', 'bloqueada') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Status final da execucao de IA invalido';
    END IF;

    IF p_acao_moderacao IS NOT NULL
       AND p_acao_moderacao NOT IN ('permitida', 'orientada', 'bloqueada', 'encaminhada_apoio') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Acao de moderacao invalida';
    END IF;

    START TRANSACTION;

    SELECT bloqueada, status_conversa
      INTO v_bloqueada, v_status_conversa
      FROM tbl_conversa_chatbot
     WHERE id = p_id_conversa_chatbot
       AND id_aluno = p_id_aluno
     LIMIT 1
     FOR UPDATE;

    IF v_status_conversa IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Conversa do chatbot nao encontrada para este estudante';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_mensagem_chatbot
         WHERE id = p_id_mensagem_usuario
           AND id_conversa_chatbot = p_id_conversa_chatbot
           AND remetente_tipo = 'estudante'
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Mensagem do estudante nao pertence a esta conversa';
    END IF;

    IF v_status_conversa <> 'aberta' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A conversa nao esta aberta para receber o resultado da IA';
    END IF;

    IF v_bloqueada = 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A conversa ja esta bloqueada';
    END IF;

    IF p_texto_resposta IS NOT NULL AND TRIM(p_texto_resposta) <> '' THEN
        INSERT INTO tbl_mensagem_chatbot (
            texto, data_hora, enviada_pelo_aluno,
            remetente_tipo, moderada, codigo_moderacao,
            id_conversa_chatbot
        ) VALUES (
            TRIM(p_texto_resposta), NOW(), 0,
            'assistente', CASE WHEN p_acao_moderacao = 'bloqueada' THEN 1 ELSE 0 END,
            LEFT(p_codigo_referencia, 80), p_id_conversa_chatbot
        );

        SET v_id_mensagem_assistente = LAST_INSERT_ID();
    END IF;

    SET v_status_final = CASE
        WHEN p_acao_moderacao = 'bloqueada' THEN 'bloqueada'
        ELSE p_status_execucao
    END;

    INSERT INTO tbl_execucao_ia (
        id_conversa_chatbot, id_mensagem_usuario, id_mensagem_assistente,
        provedor, modelo, status, tokens_entrada, tokens_saida,
        duracao_ms, erro_codigo, concluida_em
    ) VALUES (
        p_id_conversa_chatbot, p_id_mensagem_usuario, v_id_mensagem_assistente,
        p_provedor, p_modelo, v_status_final, p_tokens_entrada, p_tokens_saida,
        p_duracao_ms, p_erro_codigo, NOW()
    );

    SET v_id_execucao = LAST_INSERT_ID();

    IF p_acao_moderacao IS NOT NULL THEN
        IF p_provedor_moderacao IS NULL OR p_categoria_moderacao IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Provedor e categoria sao obrigatorios para registrar moderacao';
        END IF;

        INSERT INTO tbl_moderacao_chatbot (
            id_conversa_chatbot, id_mensagem_chatbot, provedor_moderacao,
            categoria, severidade, acao, codigo_referencia
        ) VALUES (
            p_id_conversa_chatbot, COALESCE(v_id_mensagem_assistente, p_id_mensagem_usuario),
            p_provedor_moderacao, p_categoria_moderacao,
            p_severidade, p_acao_moderacao, p_codigo_referencia
        );

        SET v_id_moderacao = LAST_INSERT_ID();
    END IF;

    UPDATE tbl_conversa_chatbot
       SET provedor_ia = p_provedor,
           modelo_ia = p_modelo,
           atualizado_em = NOW(),
           bloqueada = CASE WHEN p_acao_moderacao = 'bloqueada' OR p_status_execucao = 'bloqueada' THEN 1 ELSE bloqueada END,
           bloqueada_em = CASE WHEN p_acao_moderacao = 'bloqueada' OR p_status_execucao = 'bloqueada' THEN COALESCE(bloqueada_em, NOW()) ELSE bloqueada_em END,
           motivo_bloqueio = CASE WHEN p_acao_moderacao = 'bloqueada' OR p_status_execucao = 'bloqueada' THEN COALESCE(p_categoria_moderacao, p_erro_codigo, 'Bloqueio de seguranca') ELSE motivo_bloqueio END
     WHERE id = p_id_conversa_chatbot;

    COMMIT;

    SELECT v_id_execucao AS id_execucao_ia,
           v_id_mensagem_assistente AS id_mensagem_assistente,
           v_id_moderacao AS id_moderacao,
           v_status_final AS status_execucao;
END$$

DROP PROCEDURE IF EXISTS sp_excluir_conversa_chatbot$$
CREATE PROCEDURE sp_excluir_conversa_chatbot(
    IN p_id_aluno INT,
    IN p_id_conversa_chatbot INT
)
BEGIN
    UPDATE tbl_conversa_chatbot
       SET status_conversa = 'excluida',
           atualizado_em = NOW()
     WHERE id = p_id_conversa_chatbot
       AND id_aluno = p_id_aluno
       AND status_conversa <> 'excluida';

    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Conversa nao encontrada ou ja excluida';
    END IF;

    SELECT id AS id_conversa_chatbot, status_conversa, atualizado_em
      FROM tbl_conversa_chatbot
     WHERE id = p_id_conversa_chatbot
       AND id_aluno = p_id_aluno;
END$$

-- ============================================================================
-- 14. EMAIL TRANSACIONAL
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_enfileirar_email$$
CREATE PROCEDURE sp_enfileirar_email(
    IN p_id_usuario INT,
    IN p_tipo_email VARCHAR(60),
    IN p_email_destinatario VARCHAR(254),
    IN p_assunto VARCHAR(255),
    IN p_referencia_tipo VARCHAR(60),
    IN p_referencia_id BIGINT UNSIGNED,
    IN p_chave_idempotencia VARCHAR(120),
    IN p_agendado_em DATETIME
)
BEGIN
    IF p_tipo_email IS NULL OR TRIM(p_tipo_email) = ''
       OR p_email_destinatario IS NULL OR TRIM(p_email_destinatario) = ''
       OR p_assunto IS NULL OR TRIM(p_assunto) = ''
       OR p_chave_idempotencia IS NULL OR TRIM(p_chave_idempotencia) = '' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Tipo, destinatario, assunto e chave de idempotencia sao obrigatorios';
    END IF;

    INSERT INTO tbl_email_outbox (
        id_usuario, tipo_email, email_destinatario, assunto,
        referencia_tipo, referencia_id, status, tentativas,
        agendado_em, chave_idempotencia
    ) VALUES (
        p_id_usuario, TRIM(p_tipo_email), LOWER(TRIM(p_email_destinatario)),
        TRIM(p_assunto), p_referencia_tipo, p_referencia_id,
        'pendente', 0, COALESCE(p_agendado_em, NOW()), TRIM(p_chave_idempotencia)
    )
    ON DUPLICATE KEY UPDATE id = LAST_INSERT_ID(id);

    SELECT id, status, tentativas, agendado_em, chave_idempotencia
      FROM tbl_email_outbox
     WHERE chave_idempotencia = TRIM(p_chave_idempotencia);
END$$

DELIMITER ;

-- ============================================================================
-- VALIDACAO FINAL
-- Retorna uma linha por procedure esperada: OK ou AUSENTE.
-- Total esperado: 47 procedures.
-- ============================================================================
SELECT
    esperada.nome_procedure,
    CASE
        WHEN encontrada.ROUTINE_NAME IS NULL THEN 'AUSENTE'
        ELSE 'OK'
    END AS status
FROM (
    SELECT 'sp_cadastrar_aluno' AS nome_procedure
    UNION ALL SELECT 'sp_primeiro_acesso_funcionario' AS nome_procedure
    UNION ALL SELECT 'sp_redefinir_senha_segura' AS nome_procedure
    UNION ALL SELECT 'sp_criar_diario' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_diario' AS nome_procedure
    UNION ALL SELECT 'sp_excluir_diario' AS nome_procedure
    UNION ALL SELECT 'sp_concluir_compromisso' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_etapa_compromisso' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_ciclo_pomodoro' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_progresso_conquista' AS nome_procedure
    UNION ALL SELECT 'sp_equipar_peca_capivara' AS nome_procedure
    UNION ALL SELECT 'sp_remover_peca_capivara' AS nome_procedure
    UNION ALL SELECT 'sp_favoritar_musica' AS nome_procedure
    UNION ALL SELECT 'sp_remover_musica_favorita' AS nome_procedure
    UNION ALL SELECT 'sp_marcar_notificacao_lida' AS nome_procedure
    UNION ALL SELECT 'sp_marcar_todas_notificacoes_lidas' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_acao_gamificacao' AS nome_procedure
    UNION ALL SELECT 'sp_sincronizar_estado_ibge' AS nome_procedure
    UNION ALL SELECT 'sp_sincronizar_cidade_ibge' AS nome_procedure
    UNION ALL SELECT 'sp_cadastrar_rede_apoio_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_rede_apoio_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_excluir_rede_apoio_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_criar_pergunta_anonima_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_comentario_feed_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_curtida_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_remover_curtida_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_responder_interacao_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_abrir_chat_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_mensagem_chat_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_mensagem_chat_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_status_denuncia_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_usar_codigo_acesso_turma' AS nome_procedure
    UNION ALL SELECT 'sp_desvincular_aluno_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_preferencia_vinculo_institucional' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_avaliacao_aula' AS nome_procedure
    UNION ALL SELECT 'sp_inscrever_evento_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_cancelar_inscricao_evento_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_marcar_comunicado_lido_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_avaliar_rede_apoio' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_snapshot_indicador_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_criar_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_identificar_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_encerrar_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_mensagem_chatbot_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_finalizar_execucao_chatbot' AS nome_procedure
    UNION ALL SELECT 'sp_excluir_conversa_chatbot' AS nome_procedure
    UNION ALL SELECT 'sp_enfileirar_email' AS nome_procedure
) AS esperada
LEFT JOIN information_schema.ROUTINES AS encontrada
    ON encontrada.ROUTINE_SCHEMA = DATABASE()
   AND encontrada.ROUTINE_TYPE = 'PROCEDURE'
   AND encontrada.ROUTINE_NAME = esperada.nome_procedure
ORDER BY esperada.nome_procedure;

SELECT COUNT(*) AS total_procedures_esperadas,
       SUM(encontrada.ROUTINE_NAME IS NOT NULL) AS total_procedures_encontradas
FROM (
    SELECT 'sp_cadastrar_aluno' AS nome_procedure
    UNION ALL SELECT 'sp_primeiro_acesso_funcionario' AS nome_procedure
    UNION ALL SELECT 'sp_redefinir_senha_segura' AS nome_procedure
    UNION ALL SELECT 'sp_criar_diario' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_diario' AS nome_procedure
    UNION ALL SELECT 'sp_excluir_diario' AS nome_procedure
    UNION ALL SELECT 'sp_concluir_compromisso' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_etapa_compromisso' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_ciclo_pomodoro' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_progresso_conquista' AS nome_procedure
    UNION ALL SELECT 'sp_equipar_peca_capivara' AS nome_procedure
    UNION ALL SELECT 'sp_remover_peca_capivara' AS nome_procedure
    UNION ALL SELECT 'sp_favoritar_musica' AS nome_procedure
    UNION ALL SELECT 'sp_remover_musica_favorita' AS nome_procedure
    UNION ALL SELECT 'sp_marcar_notificacao_lida' AS nome_procedure
    UNION ALL SELECT 'sp_marcar_todas_notificacoes_lidas' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_acao_gamificacao' AS nome_procedure
    UNION ALL SELECT 'sp_sincronizar_estado_ibge' AS nome_procedure
    UNION ALL SELECT 'sp_sincronizar_cidade_ibge' AS nome_procedure
    UNION ALL SELECT 'sp_cadastrar_rede_apoio_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_rede_apoio_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_excluir_rede_apoio_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_criar_pergunta_anonima_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_comentario_feed_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_curtida_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_remover_curtida_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_responder_interacao_comunicado' AS nome_procedure
    UNION ALL SELECT 'sp_abrir_chat_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_mensagem_chat_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_mensagem_chat_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_status_denuncia_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_usar_codigo_acesso_turma' AS nome_procedure
    UNION ALL SELECT 'sp_desvincular_aluno_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_atualizar_preferencia_vinculo_institucional' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_avaliacao_aula' AS nome_procedure
    UNION ALL SELECT 'sp_inscrever_evento_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_cancelar_inscricao_evento_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_marcar_comunicado_lido_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_avaliar_rede_apoio' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_snapshot_indicador_instituicao' AS nome_procedure
    UNION ALL SELECT 'sp_criar_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_identificar_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_encerrar_denuncia_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_registrar_mensagem_chatbot_estudante' AS nome_procedure
    UNION ALL SELECT 'sp_finalizar_execucao_chatbot' AS nome_procedure
    UNION ALL SELECT 'sp_excluir_conversa_chatbot' AS nome_procedure
    UNION ALL SELECT 'sp_enfileirar_email' AS nome_procedure
) AS esperada
LEFT JOIN information_schema.ROUTINES AS encontrada
    ON encontrada.ROUTINE_SCHEMA = DATABASE()
   AND encontrada.ROUTINE_TYPE = 'PROCEDURE'
   AND encontrada.ROUTINE_NAME = esperada.nome_procedure;

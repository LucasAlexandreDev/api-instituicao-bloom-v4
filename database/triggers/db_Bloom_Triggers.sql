-- ============================================================================
-- BLOOM | TRIGGERS CONSOLIDADAS | V4
-- Banco de dados: db_senai_bloom
-- Compatibilidade prevista: MySQL 8.0+
--
-- Escopo:
-- 1. Validar o perfil e o cargo de administradores vinculados a instituicoes.
-- 2. Impedir que um usuario vinculado como administrador perca esse perfil.
-- 3. Proteger a inscricao em eventos pagos contra ausencia de pagamento aprovado.
-- 4. Enfileirar reembolsos quando uma participacao ou evento for cancelado.
--
-- O Mercado Pago e chamado exclusivamente pela API da Instituicao V4.
-- Os triggers financeiros apenas protegem a integridade do banco e registram
-- os reembolsos na tbl_evento_pagamento_outbox.
-- ============================================================================

USE db_senai_bloom;

-- ============================================================================
-- REMOCAO PREVIA
-- Permite executar este arquivo novamente sem acumular triggers duplicados.
-- ============================================================================

DROP TRIGGER IF EXISTS trg_adm_inst_bi_validar_perfil;
DROP TRIGGER IF EXISTS trg_adm_inst_bu_validar_perfil;
DROP TRIGGER IF EXISTS trg_usuario_bu_impedir_perda_perfil_adm;
DROP TRIGGER IF EXISTS trg_v4_evento_participacao_validar_pagamento_insert;
DROP TRIGGER IF EXISTS trg_v4_evento_participacao_validar_pagamento_update;
DROP TRIGGER IF EXISTS trg_v4_evento_participacao_enfileirar_reembolso;
DROP TRIGGER IF EXISTS trg_v4_evento_cancelamento_enfileirar_reembolsos;

DELIMITER $$

-- ============================================================================
-- 1. VINCULO DO ADMINISTRADOR | VALIDACAO ANTES DA INSERCAO
-- Somente usuario com perfil Administrador e cargo administrativo ativo.
-- ============================================================================
CREATE TRIGGER trg_adm_inst_bi_validar_perfil
BEFORE INSERT ON tbl_administrador_instituicao
FOR EACH ROW
BEGIN
    IF NOT EXISTS (
        SELECT 1
          FROM tbl_usuario AS usuario
          INNER JOIN tbl_tipo_perfil AS perfil
            ON perfil.id = usuario.id_tipo_perfil
         WHERE usuario.id = NEW.id_usuario
           AND (
                LOWER(TRIM(perfil.nome)) = 'administrador'
                OR LOWER(TRIM(COALESCE(perfil.codigo, ''))) = 'administrador'
           )
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Somente usuarios com perfil Administrador podem ser vinculados a uma instituicao';
    END IF;

    IF NEW.id_cargo IS NULL OR NOT EXISTS (
        SELECT 1
          FROM tbl_cargo AS cargo
         WHERE cargo.id = NEW.id_cargo
           AND cargo.categoria = 'administrativo'
           AND cargo.ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O vinculo do administrador exige um cargo administrativo ativo';
    END IF;
END$$

-- ============================================================================
-- 2. VINCULO DO ADMINISTRADOR | VALIDACAO ANTES DA ATUALIZACAO
-- Impede trocar o usuario por perfil incorreto ou associar cargo de funcionario
-- ou inativo ao registro administrativo.
-- ============================================================================
CREATE TRIGGER trg_adm_inst_bu_validar_perfil
BEFORE UPDATE ON tbl_administrador_instituicao
FOR EACH ROW
BEGIN
    IF NOT EXISTS (
        SELECT 1
          FROM tbl_usuario AS usuario
          INNER JOIN tbl_tipo_perfil AS perfil
            ON perfil.id = usuario.id_tipo_perfil
         WHERE usuario.id = NEW.id_usuario
           AND (
                LOWER(TRIM(perfil.nome)) = 'administrador'
                OR LOWER(TRIM(COALESCE(perfil.codigo, ''))) = 'administrador'
           )
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A associacao deve pertencer a um usuario com perfil Administrador';
    END IF;

    IF NEW.id_cargo IS NULL OR NOT EXISTS (
        SELECT 1
          FROM tbl_cargo AS cargo
         WHERE cargo.id = NEW.id_cargo
           AND cargo.categoria = 'administrativo'
           AND cargo.ativo = 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O vinculo do administrador exige um cargo administrativo ativo';
    END IF;
END$$

-- ============================================================================
-- 3. USUARIO | IMPEDIR PERDA DO PERFIL ADMINISTRADOR
-- Enquanto existir registro em tbl_administrador_instituicao, o usuario nao
-- pode ser convertido para Aluno ou Funcionario.
-- ============================================================================
CREATE TRIGGER trg_usuario_bu_impedir_perda_perfil_adm
BEFORE UPDATE ON tbl_usuario
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1
          FROM tbl_administrador_instituicao AS vinculo
         WHERE vinculo.id_usuario = OLD.id
    )
    AND NOT EXISTS (
        SELECT 1
          FROM tbl_tipo_perfil AS perfil
         WHERE perfil.id = NEW.id_tipo_perfil
           AND (
                LOWER(TRIM(perfil.nome)) = 'administrador'
                OR LOWER(TRIM(COALESCE(perfil.codigo, ''))) = 'administrador'
           )
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'O usuario possui uma instituicao vinculada e nao pode perder o perfil Administrador';
    END IF;
END$$

-- ============================================================================
-- 4. EVENTO PAGO | VALIDAR PAGAMENTO ANTES DA INSCRICAO
-- Bloqueia a criacao direta de participacao inscrita/confirmada em evento pago
-- quando nao existe pagamento aprovado para o mesmo aluno e evento.
-- ============================================================================
CREATE TRIGGER trg_v4_evento_participacao_validar_pagamento_insert
BEFORE INSERT ON tbl_evento_participacao
FOR EACH ROW
BEGIN
    DECLARE v_custo DECIMAL(8,2) DEFAULT 0;
    DECLARE v_aprovado INT DEFAULT 0;

    SELECT custo
      INTO v_custo
      FROM tbl_evento
     WHERE id = NEW.id_evento;

    IF v_custo > 0 AND NEW.status IN ('inscrito', 'confirmado') THEN
        SELECT COUNT(*)
          INTO v_aprovado
          FROM tbl_evento_pagamento
         WHERE id_evento = NEW.id_evento
           AND id_aluno = NEW.id_aluno
           AND status = 'aprovado';

        IF v_aprovado = 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'PAGAMENTO_PENDENTE_EVENTO_PAGO';
        END IF;
    END IF;
END$$

-- ============================================================================
-- 5. EVENTO PAGO | VALIDAR PAGAMENTO ANTES DA ATUALIZACAO
-- Impede que uma participacao seja criada/reativada como inscrita ou confirmada
-- em evento pago sem que haja pagamento aprovado.
-- ============================================================================
CREATE TRIGGER trg_v4_evento_participacao_validar_pagamento_update
BEFORE UPDATE ON tbl_evento_participacao
FOR EACH ROW
BEGIN
    DECLARE v_custo DECIMAL(8,2) DEFAULT 0;
    DECLARE v_aprovado INT DEFAULT 0;

    SELECT custo
      INTO v_custo
      FROM tbl_evento
     WHERE id = NEW.id_evento;

    IF v_custo > 0 AND NEW.status IN ('inscrito', 'confirmado') THEN
        SELECT COUNT(*)
          INTO v_aprovado
          FROM tbl_evento_pagamento
         WHERE id_evento = NEW.id_evento
           AND id_aluno = NEW.id_aluno
           AND status = 'aprovado';

        IF v_aprovado = 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'PAGAMENTO_PENDENTE_EVENTO_PAGO';
        END IF;
    END IF;
END$$

-- ============================================================================
-- 6. CANCELAMENTO INDIVIDUAL | ENFILEIRAR REEMBOLSO
-- Quando a participacao passa para cancelado, pagamentos ainda aprovados sao
-- enviados para a outbox e marcados como reembolso_pendente.
-- A API pode marcar previamente cancelado_sem_reembolso quando o prazo
-- individual de reembolso ja tiver terminado; esses pagamentos nao entram aqui.
-- ============================================================================
CREATE TRIGGER trg_v4_evento_participacao_enfileirar_reembolso
AFTER UPDATE ON tbl_evento_participacao
FOR EACH ROW
BEGIN
    IF NEW.status = 'cancelado' AND OLD.status <> 'cancelado' THEN
        INSERT IGNORE INTO tbl_evento_pagamento_outbox (
            id_evento_pagamento,
            status,
            tentativas
        )
        SELECT
            pagamento.id,
            'pendente',
            0
        FROM tbl_evento_pagamento AS pagamento
        WHERE pagamento.id_evento = NEW.id_evento
          AND pagamento.id_aluno = NEW.id_aluno
          AND pagamento.status = 'aprovado';

        UPDATE tbl_evento_pagamento
           SET status = 'reembolso_pendente'
         WHERE id_evento = NEW.id_evento
           AND id_aluno = NEW.id_aluno
           AND status = 'aprovado';
    END IF;
END$$

-- ============================================================================
-- 7. CANCELAMENTO INSTITUCIONAL DO EVENTO | ENFILEIRAR REEMBOLSOS
-- Quando o evento passa para cancelado, pagamentos aprovados e pagamentos
-- anteriormente marcados como cancelado_sem_reembolso (cancelamento individual
-- fora do prazo) passam a solicitar reembolso integral pela instituicao.
-- ============================================================================
CREATE TRIGGER trg_v4_evento_cancelamento_enfileirar_reembolsos
AFTER UPDATE ON tbl_evento
FOR EACH ROW
BEGIN
    IF NEW.status = 'cancelado' AND OLD.status <> 'cancelado' THEN
        INSERT IGNORE INTO tbl_evento_pagamento_outbox (
            id_evento_pagamento,
            status,
            tentativas
        )
        SELECT
            pagamento.id,
            'pendente',
            0
        FROM tbl_evento_pagamento AS pagamento
        WHERE pagamento.id_evento = NEW.id
          AND pagamento.status IN ('aprovado', 'cancelado_sem_reembolso');

        UPDATE tbl_evento_pagamento
           SET status = 'reembolso_pendente'
         WHERE id_evento = NEW.id
           AND status IN ('aprovado', 'cancelado_sem_reembolso');
    END IF;
END$$

DELIMITER ;

-- ============================================================================
-- CONFERENCIA DOS TRIGGERS DESTE ARQUIVO
-- O resultado esperado e de sete registros.
-- ============================================================================
SELECT
    TRIGGER_NAME,
    EVENT_MANIPULATION,
    EVENT_OBJECT_TABLE,
    ACTION_TIMING
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()
  AND TRIGGER_NAME IN (
      'trg_adm_inst_bi_validar_perfil',
      'trg_adm_inst_bu_validar_perfil',
      'trg_usuario_bu_impedir_perda_perfil_adm',
      'trg_v4_evento_participacao_validar_pagamento_insert',
      'trg_v4_evento_participacao_validar_pagamento_update',
      'trg_v4_evento_participacao_enfileirar_reembolso',
      'trg_v4_evento_cancelamento_enfileirar_reembolsos'
  )
ORDER BY EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION, TRIGGER_NAME;

-- ============================================================================
-- FIM DO ARQUIVO
-- ============================================================================

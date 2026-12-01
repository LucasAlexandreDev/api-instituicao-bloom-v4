-- Execute no banco Bloom selecionado, após backup. Não recria tabelas.
SET @sql = IF(EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name='tbl_comunicado' AND column_name='permitir_comentarios'), 'SELECT 1', 'ALTER TABLE tbl_comunicado ADD COLUMN permitir_comentarios TINYINT(1) NOT NULL DEFAULT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;
SET @sql = IF(EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name='tbl_comunicado' AND column_name='permitir_perguntas'), 'SELECT 1', 'ALTER TABLE tbl_comunicado ADD COLUMN permitir_perguntas TINYINT(1) NOT NULL DEFAULT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

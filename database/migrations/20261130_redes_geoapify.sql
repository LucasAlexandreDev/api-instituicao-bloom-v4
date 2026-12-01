-- Execute após backup, com banco Bloom selecionado. Não recria tabelas.
SET @sql = IF(EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name='tbl_rede_de_apoio' AND column_name='foto_commons'), 'SELECT 1', 'ALTER TABLE tbl_rede_de_apoio ADD COLUMN foto_commons JSON NULL');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

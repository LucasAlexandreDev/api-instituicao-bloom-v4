-- BLOOM | CARGA INSTITUTO HORIZONTE VERDE V4
-- Somente banco de desenvolvimento/teste. Executar apos os 7 scripts base.
-- Nenhum email, pagamento, webhook, token ou blob real e criado.
-- Dados privados sao inteiramente sinteticos; fotos de ambientes sao ilustrativas.
-- A carga usa IDs gerados pelo MySQL, nao desativa FKs e reverte DML em caso de erro.
-- Execute o arquivo inteiro, nao apenas um trecho. Segunda execucao aborta sem duplicar.
SET NAMES utf8mb4;
USE db_senai_bloom;
DROP PROCEDURE IF EXISTS sp_bloom_hv_carga_202612;
DELIMITER $$
CREATE PROCEDURE sp_bloom_hv_carga_202612()
BEGIN
    DECLARE v_inst INT;
    DECLARE v_admin INT;
    DECLARE v_hoje DATE DEFAULT CURDATE();
    DECLARE v_d INT DEFAULT -120;
    DECLARE v_sp INT;
    DECLARE v_cidade INT;
    DECLARE v_endereco INT;
    DECLARE v_lock INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        DROP TEMPORARY TABLE IF EXISTS bloom_hv_alunos, bloom_hv_grade, bloom_hv_datas, bloom_hv_semanas, bloom_hv_ultimas, bloom_hv_amostras;
        IF v_lock = 1 THEN DO RELEASE_LOCK('bloom_hv_carga_202612'); END IF;
        RESIGNAL;
    END;
    SELECT GET_LOCK('bloom_hv_carga_202612', 10) INTO v_lock;
    IF COALESCE(v_lock, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Outra carga institucional esta em andamento.';
    END IF;
    START TRANSACTION;
    IF EXISTS (SELECT 1 FROM tbl_instituicao WHERE email = 'secretaria@horizonteverde.example.org' OR nome LIKE 'Instituto Horizonte Verde%')
       OR EXISTS (SELECT 1 FROM tbl_usuario WHERE email LIKE '%@horizonteverde.example.org') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Carga institucional ja existente. Nenhum registro foi alterado.';
    END IF;
    IF (SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND ((table_name='tbl_comunicado' AND column_name IN ('permitir_comentarios','permitir_perguntas')) OR (table_name='tbl_rede_de_apoio' AND column_name='foto_commons'))) <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aplique o CREATE consolidado ou as migrations anteriores.';
    END IF;
    -- Os IDs de catalogo abaixo sao os definidos pelo INSERTS_BLOOM_V4 fornecido.
    SELECT id INTO v_sp FROM tbl_estado WHERE sigla='SP';
    IF v_sp IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Execute primeiro os catalogos base.'; END IF;
    INSERT INTO tbl_cidade (codigo_ibge,nome,id_estado) VALUES (3522505,'Itapevi',v_sp)
        ON DUPLICATE KEY UPDATE codigo_ibge=VALUES(codigo_ibge);
    SELECT id INTO v_cidade FROM tbl_cidade WHERE codigo_ibge=3522505;
    INSERT INTO tbl_endereco (id_estado,id_cidade) VALUES (v_sp,v_cidade);
    SET v_endereco=LAST_INSERT_ID();
    CREATE TEMPORARY TABLE bloom_hv_alunos (n INT PRIMARY KEY, id_aluno INT NOT NULL, id_usuario INT NOT NULL, id_turma INT NOT NULL, id_matricula INT NOT NULL, grupo INT NOT NULL, respondente TINYINT NOT NULL);
    CREATE TEMPORARY TABLE bloom_hv_grade (id_grade INT PRIMARY KEY, id_turma INT NOT NULL, id_materia INT NOT NULL, id_sala INT NOT NULL, inicio TIME NOT NULL, fim TIME NOT NULL, slot INT NOT NULL);
    CREATE TEMPORARY TABLE bloom_hv_datas (dia DATE PRIMARY KEY, deslocamento INT NOT NULL);
    WHILE v_d <= 14 DO
        INSERT INTO bloom_hv_datas VALUES (DATE_ADD(v_hoje, INTERVAL v_d DAY), v_d);
        SET v_d=v_d+1;
    END WHILE;
    CREATE TEMPORARY TABLE bloom_hv_semanas (inicio DATE PRIMARY KEY, fim DATE NOT NULL);
    SET v_d=0;
    WHILE v_d < 16 DO
        INSERT INTO bloom_hv_semanas VALUES (DATE_SUB(DATE_SUB(v_hoje, INTERVAL WEEKDAY(v_hoje) DAY), INTERVAL (7*(v_d+1)) DAY), DATE_SUB(DATE_SUB(v_hoje, INTERVAL WEEKDAY(v_hoje) DAY), INTERVAL (7*v_d+1) DAY));
        SET v_d=v_d+1;
    END WHILE;

    INSERT INTO tbl_instituicao (nome, email, descricao, logo, foto_da_unidade, site, verificada, id_endereco) VALUES ('Instituto Horizonte Verde', 'secretaria@horizonteverde.example.org', 'Educação técnica voltada à formação profissional, à inovação e ao desenvolvimento humano. Oferecemos acompanhamento pedagógico e ações de bem-estar para toda a comunidade escolar.', 'https://api.dicebear.com/10.x/initials/svg?seed=HV&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'https://horizonteverde.example.org', 0, v_endereco);
    SET v_inst = LAST_INSERT_ID();
    INSERT INTO tbl_instituicao_segmento (id_instituicao, id_segmento_educacional) VALUES (v_inst, 1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Helena Duarte', 'helena.duarte@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 3);
    SET v_admin = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (v_admin, 1, '$2b$10$FXsvPvPxwTO5VkcXXjAIDeoMuBbX5DeLoQUFySvYtpkS9Z0cUURKS', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_administrador_instituicao (id_usuario, id_instituicao, id_cargo, administrador_principal) VALUES (v_admin, v_inst, 13, 1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Marcos Lima', 'marcos.lima@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 2);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$G.BEighBrByTVvg3iGruvehIb3EQ0zLg/5C2pO20xHcS2JFu7LvzK', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_funcionario (id_cargo, id_usuario, url_foto) VALUES (1, @bd_user, 'https://api.dicebear.com/10.x/initials/svg?seed=Marcos%20Lima&backgroundColor=497351&fontFamily=Arial');
    SET @bd_func = LAST_INSERT_ID();
    INSERT INTO tbl_funcionario_instituicao (id_instituicao, id_funcionario, id_cargo) VALUES (v_inst, @bd_func, 1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Clara Nunes', 'clara.nunes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 2);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$sJ0HquGaHVHXIQ5Dk00t7OE.ATvEpxibDwdYEcVgdZBXKWnxEm2rG', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_funcionario (id_cargo, id_usuario, url_foto) VALUES (3, @bd_user, 'https://api.dicebear.com/10.x/initials/svg?seed=Clara%20Nunes&backgroundColor=497351&fontFamily=Arial');
    SET @bd_func = LAST_INSERT_ID();
    INSERT INTO tbl_funcionario_instituicao (id_instituicao, id_funcionario, id_cargo) VALUES (v_inst, @bd_func, 3);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Rafael Prado', 'rafael.prado@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 2);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$lLmKGKBp64ITDwGnakWz1.d9m2A.QHrLGHexTM7IchxUYy1E7sfau', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_funcionario (id_cargo, id_usuario, url_foto) VALUES (6, @bd_user, 'https://api.dicebear.com/10.x/initials/svg?seed=Rafael%20Prado&backgroundColor=497351&fontFamily=Arial');
    SET @bd_func = LAST_INSERT_ID();
    INSERT INTO tbl_funcionario_instituicao (id_instituicao, id_funcionario, id_cargo) VALUES (v_inst, @bd_func, 6);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Sofia Ribeiro', 'sofia.ribeiro@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 2);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$mb4jm6gZHl.h5PRBW0ZeuubThrSVjOL80UPtPiueETvBnhEs8fbJK', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_funcionario (id_cargo, id_usuario, url_foto) VALUES (5, @bd_user, 'https://api.dicebear.com/10.x/initials/svg?seed=Sofia%20Ribeiro&backgroundColor=497351&fontFamily=Arial');
    SET @bd_func = LAST_INSERT_ID();
    INSERT INTO tbl_funcionario_instituicao (id_instituicao, id_funcionario, id_cargo) VALUES (v_inst, @bd_func, 5);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Diego Mota', 'diego.mota@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 2);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$04grljVMxcfgl0hFm6CIaOCqPmBo5rvka0BnYrkuFZZA0EYgrvzQS', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_funcionario (id_cargo, id_usuario, url_foto) VALUES (2, @bd_user, 'https://api.dicebear.com/10.x/initials/svg?seed=Diego%20Mota&backgroundColor=497351&fontFamily=Arial');
    SET @bd_func = LAST_INSERT_ID();
    INSERT INTO tbl_funcionario_instituicao (id_instituicao, id_funcionario, id_cargo) VALUES (v_inst, @bd_func, 2);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Camila Torres', 'camila.torres@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 2);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$/KYLchgIJc6BbbBJfAoK0uq9OwrZjUpIe5rZmzkgKRwdisUxE0iGm', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_funcionario (id_cargo, id_usuario, url_foto) VALUES (1, @bd_user, 'https://api.dicebear.com/10.x/initials/svg?seed=Camila%20Torres&backgroundColor=497351&fontFamily=Arial');
    SET @bd_func = LAST_INSERT_ID();
    INSERT INTO tbl_funcionario_instituicao (id_instituicao, id_funcionario, id_cargo) VALUES (v_inst, @bd_func, 1);
    INSERT INTO tbl_sala (nome, capacidade, descricao, url_imagem_icone, id_instituicao, id_tipo_sala) VALUES ('Laboratório Web A', 35, 'Laboratório com computadores para práticas de desenvolvimento web.', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', v_inst, 3);
    SET @bd_sala1 = LAST_INSERT_ID();
    INSERT INTO tbl_sala (nome, capacidade, descricao, url_imagem_icone, id_instituicao, id_tipo_sala) VALUES ('Sala B12', 35, 'Sala de aula com projetor e quadro branco.', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', v_inst, 1);
    SET @bd_sala2 = LAST_INSERT_ID();
    INSERT INTO tbl_sala (nome, capacidade, descricao, url_imagem_icone, id_instituicao, id_tipo_sala) VALUES ('Laboratório de Gestão', 35, 'Espaço para atividades práticas de gestão e administração.', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', v_inst, 3);
    SET @bd_sala3 = LAST_INSERT_ID();
    INSERT INTO tbl_sala (nome, capacidade, descricao, url_imagem_icone, id_instituicao, id_tipo_sala) VALUES ('Auditório Ipê', 100, 'Auditório destinado a palestras, encontros e apresentações.', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', v_inst, 2);
    SET @bd_sala4 = LAST_INSERT_ID();
    INSERT INTO tbl_sala (nome, capacidade, descricao, url_imagem_icone, id_instituicao, id_tipo_sala) VALUES ('Biblioteca Horizonte', 35, 'Acervo de livros técnicos e espaço reservado para estudos.', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', v_inst, 4);
    SET @bd_sala5 = LAST_INSERT_ID();
    INSERT INTO tbl_sala (nome, capacidade, descricao, url_imagem_icone, id_instituicao, id_tipo_sala) VALUES ('Sala de Acolhimento', 35, 'Ambiente reservado para escuta e orientação dos estudantes.', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', v_inst, 7);
    SET @bd_sala6 = LAST_INSERT_ID();
    INSERT INTO tbl_local_instituicao (id_instituicao, nome, descricao) VALUES (v_inst, 'Pátio', 'Espaço de convivência da comunidade escolar');
    SET @bd_local1 = LAST_INSERT_ID();
    INSERT INTO tbl_local_instituicao (id_instituicao, nome, descricao) VALUES (v_inst, 'Corredor principal', 'Espaço de convivência da comunidade escolar');
    SET @bd_local2 = LAST_INSERT_ID();
    INSERT INTO tbl_local_instituicao (id_instituicao, nome, descricao) VALUES (v_inst, 'Biblioteca Horizonte', 'Espaço de convivência da comunidade escolar');
    SET @bd_local3 = LAST_INSERT_ID();
    INSERT INTO tbl_local_instituicao (id_instituicao, nome, descricao) VALUES (v_inst, 'Laboratório Web A', 'Espaço de convivência da comunidade escolar');
    SET @bd_local4 = LAST_INSERT_ID();
    INSERT INTO tbl_local_instituicao (id_instituicao, nome, descricao) VALUES (v_inst, 'Sala de Acolhimento', 'Espaço de convivência da comunidade escolar');
    SET @bd_local5 = LAST_INSERT_ID();
    INSERT INTO tbl_curso (nome, descricao, id_tipo_curso, id_instituicao) VALUES ('Desenvolvimento de Sistemas', 'Formação técnica em programação, banco de dados e desenvolvimento de aplicações.', 1, v_inst);
    SET @bd_curso1 = LAST_INSERT_ID();
    INSERT INTO tbl_curso (nome, descricao, id_tipo_curso, id_instituicao) VALUES ('Administração', 'Formação técnica em gestão, planejamento financeiro e processos administrativos.', 1, v_inst);
    SET @bd_curso2 = LAST_INSERT_ID();
    INSERT INTO tbl_turma (nome, descricao, horario_inicio_aulas, horario_fim_aulas, id_turno, id_curso) VALUES ('DS-2026A', 'Turma de desenvolvimento de sistemas do período da manhã.', '07:00:00', '12:00:00', 1, @bd_curso1);
    SET @bd_turma1 = LAST_INSERT_ID();
    INSERT INTO tbl_turma_intervalo (id_turma, horario_inicio, horario_fim, ordem) VALUES (@bd_turma1, '09:50:00', '10:00:00', 1);
    INSERT INTO tbl_materia (sigla, nome, descricao, id_instituicao, id_curso) VALUES ('PW', 'Programação Web', 'Desenvolvimento de interfaces e aplicações web.', v_inst, @bd_curso1);
    SET @bd_materia = LAST_INSERT_ID();
    INSERT INTO tbl_materia_curso (id_materia, id_curso) VALUES (@bd_materia, @bd_curso1);
    INSERT INTO tbl_materia_turma (id_materia, id_turma, horario_inicio, horario_fim, id_sala) VALUES (@bd_materia, @bd_turma1, '07:00:00', '09:50:00', @bd_sala1);
    SET @bd_grade = LAST_INSERT_ID();
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (1, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (2, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (3, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (4, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (5, @bd_grade);
    INSERT INTO bloom_hv_grade VALUES (@bd_grade,@bd_turma1,@bd_materia,@bd_sala1,'07:00:00','09:50:00',1);
    INSERT INTO tbl_materia (sigla, nome, descricao, id_instituicao, id_curso) VALUES ('BD', 'Banco de Dados', 'Modelagem, consultas SQL e persistência de dados.', v_inst, @bd_curso1);
    SET @bd_materia = LAST_INSERT_ID();
    INSERT INTO tbl_materia_curso (id_materia, id_curso) VALUES (@bd_materia, @bd_curso1);
    INSERT INTO tbl_materia_turma (id_materia, id_turma, horario_inicio, horario_fim, id_sala) VALUES (@bd_materia, @bd_turma1, '10:00:00', '12:00:00', @bd_sala1);
    SET @bd_grade = LAST_INSERT_ID();
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (1, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (2, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (3, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (4, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (5, @bd_grade);
    INSERT INTO bloom_hv_grade VALUES (@bd_grade,@bd_turma1,@bd_materia,@bd_sala1,'10:00:00','12:00:00',2);
    INSERT INTO tbl_turma (nome, descricao, horario_inicio_aulas, horario_fim_aulas, id_turno, id_curso) VALUES ('DS-2026B', 'Turma de desenvolvimento de sistemas do período da tarde.', '13:00:00', '18:00:00', 2, @bd_curso1);
    SET @bd_turma2 = LAST_INSERT_ID();
    INSERT INTO tbl_turma_intervalo (id_turma, horario_inicio, horario_fim, ordem) VALUES (@bd_turma2, '15:30:00', '15:45:00', 1);
    INSERT INTO tbl_materia (sigla, nome, descricao, id_instituicao, id_curso) VALUES ('LP', 'Lógica de Programação', 'Algoritmos, estruturas de controle e resolução de problemas.', v_inst, @bd_curso1);
    SET @bd_materia = LAST_INSERT_ID();
    INSERT INTO tbl_materia_curso (id_materia, id_curso) VALUES (@bd_materia, @bd_curso1);
    INSERT INTO tbl_materia_turma (id_materia, id_turma, horario_inicio, horario_fim, id_sala) VALUES (@bd_materia, @bd_turma2, '13:00:00', '15:30:00', @bd_sala2);
    SET @bd_grade = LAST_INSERT_ID();
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (1, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (2, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (3, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (4, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (5, @bd_grade);
    INSERT INTO bloom_hv_grade VALUES (@bd_grade,@bd_turma2,@bd_materia,@bd_sala2,'13:00:00','15:30:00',1);
    INSERT INTO tbl_materia (sigla, nome, descricao, id_instituicao, id_curso) VALUES ('PS', 'Projetos de Software', 'Planejamento, implementação e documentação de projetos.', v_inst, @bd_curso1);
    SET @bd_materia = LAST_INSERT_ID();
    INSERT INTO tbl_materia_curso (id_materia, id_curso) VALUES (@bd_materia, @bd_curso1);
    INSERT INTO tbl_materia_turma (id_materia, id_turma, horario_inicio, horario_fim, id_sala) VALUES (@bd_materia, @bd_turma2, '15:45:00', '18:00:00', @bd_sala2);
    SET @bd_grade = LAST_INSERT_ID();
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (1, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (2, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (3, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (4, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (5, @bd_grade);
    INSERT INTO bloom_hv_grade VALUES (@bd_grade,@bd_turma2,@bd_materia,@bd_sala2,'15:45:00','18:00:00',2);
    INSERT INTO tbl_turma (nome, descricao, horario_inicio_aulas, horario_fim_aulas, id_turno, id_curso) VALUES ('ADM-2026A', 'Turma de administração do período noturno.', '18:00:00', '23:00:00', 3, @bd_curso2);
    SET @bd_turma3 = LAST_INSERT_ID();
    INSERT INTO tbl_turma_intervalo (id_turma, horario_inicio, horario_fim, ordem) VALUES (@bd_turma3, '20:20:00', '20:35:00', 1);
    INSERT INTO tbl_materia (sigla, nome, descricao, id_instituicao, id_curso) VALUES ('GP', 'Gestão de Pessoas', 'Comunicação, trabalho em equipe e desenvolvimento profissional.', v_inst, @bd_curso2);
    SET @bd_materia = LAST_INSERT_ID();
    INSERT INTO tbl_materia_curso (id_materia, id_curso) VALUES (@bd_materia, @bd_curso2);
    INSERT INTO tbl_materia_turma (id_materia, id_turma, horario_inicio, horario_fim, id_sala) VALUES (@bd_materia, @bd_turma3, '18:00:00', '20:20:00', @bd_sala3);
    SET @bd_grade = LAST_INSERT_ID();
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (1, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (2, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (3, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (4, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (5, @bd_grade);
    INSERT INTO bloom_hv_grade VALUES (@bd_grade,@bd_turma3,@bd_materia,@bd_sala3,'18:00:00','20:20:00',1);
    INSERT INTO tbl_materia (sigla, nome, descricao, id_instituicao, id_curso) VALUES ('PF', 'Planejamento Financeiro', 'Orçamento, fluxo de caixa e análise financeira.', v_inst, @bd_curso2);
    SET @bd_materia = LAST_INSERT_ID();
    INSERT INTO tbl_materia_curso (id_materia, id_curso) VALUES (@bd_materia, @bd_curso2);
    INSERT INTO tbl_materia_turma (id_materia, id_turma, horario_inicio, horario_fim, id_sala) VALUES (@bd_materia, @bd_turma3, '20:35:00', '23:00:00', @bd_sala3);
    SET @bd_grade = LAST_INSERT_ID();
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (1, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (2, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (3, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (4, @bd_grade);
    INSERT INTO tbl_dia_materia (id_dia_semana, id_materia_turma) VALUES (5, @bd_grade);
    INSERT INTO bloom_hv_grade VALUES (@bd_grade,@bd_turma3,@bd_materia,@bd_sala3,'20:35:00','23:00:00',2);
    INSERT INTO tbl_aula_ocorrencia (id_materia_turma, data_aula, horario_inicio, horario_fim, id_sala, status)
    SELECT g.id_grade,d.dia,g.inicio,g.fim,g.id_sala,IF(d.dia<v_hoje,'realizada','prevista') FROM bloom_hv_grade g CROSS JOIN bloom_hv_datas d WHERE WEEKDAY(d.dia)<5;
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Lívia Campos', 'livia.campos@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$NckRng2zq5vLVxCTx6P/U.vaxtvyS3FzW.X5iwQxNJmrQRqJnI11y', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=L%C3%ADvia%20Campos&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Liv', 0, 0, 'Folhinha', 0, 'Gosto de desenhar, ouvir música e descobrir coisas novas.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (1,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Miguel Oliveira', 'miguel.oliveira@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$/IqXVXPGHqwjo.xiNREWxeJJfRG26a/bIRSJXh9u1XlYtgee/Ffx6', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Miguel%20Oliveira&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Migs', 0, 0, 'Caju', 0, 'Café, tecnologia e futebol nos fins de semana.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (2,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Isabela Prado', 'isabela.prado@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$E9DDyvQvGqvor/b8eKMFxOnyeQ3K/sPNQz5WTxdrw38D4Ay3b54KS', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Isabela%20Prado&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Bela', 0, 0, 'Nuvem', 0, 'Entre livros, playlists e projetos da escola.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (3,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Arthur Cardoso', 'arthur.cardoso@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$c53chOculMGmb8tW8ydFp.nIcsdzPABdzIvTie7lE8nIsLxNw66Pi', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Arthur%20Cardoso&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Tutu', 0, 0, 'Pipoca', 0, 'Aprendendo programação e tentando organizar melhor a rotina.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (4,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Beatriz Almeida', 'beatriz.almeida@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$IcPGlRG8OaLRISRsZPIwAeiKJyRuGNwelSdUaX0kONqWZwxDbG.Ce', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Beatriz%20Almeida&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Bia', 0, 0, 'Amora', 0, 'Adoro fotografia e tardes com meus amigos.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (5,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Theo Lopes', 'theo.lopes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$pxbVryWbrKUmAb9q5jgynuh3ILDmpwKkYilkrUN9PeJhAst8EXaDi', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Theo%20Lopes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Teozin', 0, 0, 'Biscoito', 0, 'Curto jogos, lógica e desafios de matemática.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (6,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Mariana Freitas', 'mariana.freitas@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$/HJ0nVHC4/QkoQCPmAcJz.4lgrvoVNdNaq8Iu4wU.sdlxGXWmJJZe', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Mariana%20Freitas&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Mari', 0, 0, 'Chico', 0, 'Sempre com um livro na mochila e uma música na cabeça.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (7,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Enzo Moreira', 'enzo.moreira@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$J7osEr6Bbq0WRu0PsDNE3ewC5yC0rHCZUqKpL4LLMAZzo6zn.LLGS', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Enzo%20Moreira&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Enz', 0, 0, 'Mel', 0, 'Gosto de montar computadores e jogar basquete.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (8,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Luana Reis', 'luana.reis@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$SmRQnsT9FKrqIKzyyF41EeK.YBFy1zZUB1OdMWTTHLJDYK61AEoky', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Luana%20Reis&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Lulu', 0, 0, 'Paçoca', 0, 'Amo animais, filmes e caminhadas no parque.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (9,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Pedro Nunes', 'pedro.nunes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$cNBMi/UmI6pvCrcL4NX1HOJn2Hna7c.zWIelT9k7kvRnX/tAw/C7u', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Pedro%20Nunes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Pedrinho', 0, 0, 'Canela', 0, 'Futebol, música e um bom pão de queijo.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (10,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Alice Pereira', 'alice.pereira@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$B2A3COnom4bHNQbrQa2thu9VUnlSMw2g66.9OAN4GxgT7HgqPj98i', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Alice%20Pereira&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Lice', 0, 0, 'Pingo', 0, 'Gosto de escrever e aprender idiomas.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (11,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Davi Mendes', 'davi.mendes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$so5WaAg7jzi3Ms4UVhmNsOmOBbv0iOjO.GeKCEsyBRFtGLWeWQDWe', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Davi%20Mendes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Davizinho', 0, 0, 'Bento', 0, 'Quero trabalhar com tecnologia e criar meus próprios aplicativos.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (12,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Júlia Ribeiro', 'julia.ribeiro@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$BAhOHyJCNdrc7IXgAMeMZueQQnMi8RdIrw4Hx3v7DvLrwvXQus/pe', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=J%C3%BAlia%20Ribeiro&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Juju', 0, 0, 'Lua', 0, 'Faço desenhos quando preciso relaxar.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (13,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Ravi Rocha', 'ravi.rocha@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$Sk8xEO7gj6tVcOjk6tPuVOhRvLHb2ousAy/hmeh.KlzZGi1gOeHFK', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Ravi%20Rocha&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Rav', 0, 0, 'Tobias', 0, 'Curto astronomia e jogos de estratégia.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (14,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Laura Silva', 'laura.silva@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$A5P4QE.JvVUHderCJK8ns.11HtDDMBS7D8YqDwu7wqdPODXf0/bIa', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Laura%20Silva&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Laurinha', 0, 0, 'Kiwi', 0, 'Amo cozinhar e descobrir receitas diferentes.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (15,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Samuel Moraes', 'samuel.moraes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$px/UVnz4ZVUvV6YBP4UhBeK41C.ZdYsmX37VAfftd3j3i25vq3Yz.', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Samuel%20Moraes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Samuca', 0, 0, 'Sol', 0, 'Gosto de estudar em grupo e ouvir podcasts.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (16,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Bianca Souza', 'bianca.souza@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$beeoAmw0HjweNDBXInXVE.Kr1HbZI8em6cqAYKJckmVAC78S/lBz2', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Bianca%20Souza&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Bibi', 0, 0, 'Nina', 0, 'Apaixonada por design e ilustração digital.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (17,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Gabriel Dias', 'gabriel.dias@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$zSaJWqvsNwmGdkjXCanP/OljiAtrrjP1WKiIpkm7wk3PWRbMBQbPC', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Gabriel%20Dias&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Gab', 0, 0, 'Farofa', 0, 'Curto violão e projetos de programação.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma1, 1, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (18,@bd_aluno,@bd_user,@bd_turma1,@bd_mat,1,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Nicole Costa', 'nicole.costa@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$fyusWQkMLTt6AJMPBZInZugL4jEvJZ75aqRwnDX2T1ciZQRObi7qe', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Nicole%20Costa&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Nicky', 0, 0, 'Cacau', 0, 'Gosto de moda, fotografia e viagens.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (19,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Gustavo Barros', 'gustavo.barros@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$7YQ0g.C9s9IPwc.ephIK7OLLVyrJBRWbPVkGksBnodalfAlI5NRcq', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Gustavo%20Barros&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Guga', 0, 0, 'Dengo', 0, 'Sempre inventando alguma coisa no laboratório.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (20,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Yasmin Mota', 'yasmin.mota@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$FhWLLWIGksZ9wwLb7kdyC.ByubT/RL8va2xaxwd.Cg6.9hLPMJz2W', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Yasmin%20Mota&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Yas', 0, 0, 'Flor', 0, 'Amo dança e cinema.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (21,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Felipe Duarte', 'felipe.duarte@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$OJD3/UzpTxPz0J6UGASN2uEFaRdk/XM3aOHcqb.hT/EJ322GZqVL6', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Felipe%20Duarte&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Fê', 0, 0, 'Churros', 0, 'Gosto de aprender sobre eletrônica e redes.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (22,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Helena Santos', 'helena.santos@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$1Q31JvXHM89fKFpVWH3uMeNlmtvi5Wmdh7Qsv4G8QS7E6.K4ZP8CG', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Helena%20Santos&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Lena', 0, 0, 'Lola', 0, 'Curto jardinagem e leitura.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (23,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Lucas Torres', 'lucas.torres@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$Mq1HMrhU4/S8CXxi/hrKyeHaCqoL5r8gUmysI5TRjHGvsRKSvpFA2', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Lucas%20Torres&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Luquinhas', 0, 0, 'Marfim', 0, 'Gosto de correr e estudar com música.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (24,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Cecília Duarte', 'cecilia.duarte@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$tRrSzZou/LzO.JRNg/ZSQuC6.7LgSLw6/CSJdlJIN4nUc//prPo5O', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Cec%C3%ADlia%20Duarte&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Ceci', 0, 0, 'Oliva', 0, 'Quero conhecer mais sobre desenvolvimento de sites.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (25,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Henrique Santos', 'henrique.santos@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$uP2vbMQA/M6m64USRX/3p.Z753GLZicpwRdJ05tbs3m68D9D3hfU6', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Henrique%20Santos&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Rique', 0, 0, 'Pudim', 0, 'Fã de xadrez e histórias de ficção científica.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (26,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Manuela Torres', 'manuela.torres@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$KnfQ6BKR6Hrw984KsVZ7g.imOVFoy6hnhwcFE4jiuKDuqOy/Q58Bu', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Manuela%20Torres&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Manu', 0, 0, 'Quindim', 0, 'Gosto de artesanato e de organizar meus estudos.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (27,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Leonardo Campos', 'leonardo.campos@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$cm4REkZr0iIcG6/55n75seUtMFfk8zQUK1jP9wXfTIf.0WxRA2heO', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Leonardo%20Campos&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Leo', 0, 0, 'Rubi', 0, 'Curto skate e edição de vídeos.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (28,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Vitória Oliveira', 'vitoria.oliveira@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$DaI1iRJAcEMMGFS.7EigW.F0U.UnVlggW/bMl7Dz0ml0cXN84Rw8G', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Vit%C3%B3ria%20Oliveira&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Vivi', 0, 0, 'Sushi', 0, 'Amo pintura, café e conversas longas.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (29,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Bernardo Prado', 'bernardo.prado@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$p5Pgue5y7/4dfgTggbMZMu59Byb5lsdG2o8shicXAfaKgNieRRcRm', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Bernardo%20Prado&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Bern', 0, 0, 'Tico', 0, 'Aprendendo a tocar guitarra nas horas livres.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (30,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Carolina Cardoso', 'carolina.cardoso@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$IPMlrJR9TJkDAFXqZ/SC8e5O5ANoU0Tn4ZsrNjPvQYddDP4dfMc8m', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Carolina%20Cardoso&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Cacá', 0, 0, 'Uva', 0, 'Gosto de trabalhar em equipe e fazer apresentações.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (31,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Matheus Almeida', 'matheus.almeida@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$5uvB50TJPl1XQ/9BLtPmBO9i1C4RcGz7xK/AT9srWjvWJziNv9MM2', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Matheus%20Almeida&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Math', 0, 0, 'Vento', 0, 'Curto vôlei e fotografia de paisagens.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (32,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Letícia Lopes', 'leticia.lopes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$pns1eKni5gfYGuNPSOyUjuq/ATBB8c6OIAvAK5PifPsUKO6Gqte62', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Let%C3%ADcia%20Lopes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Lê', 0, 0, 'Xodó', 0, 'Adoro livros de suspense e filmes antigos.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (33,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('João Freitas', 'joao.freitas@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$30oV3A6ZXmiNZ.ZyKHibeeJXFNxpaAewY8mUJje7OAhfh2jI6o/uq', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Jo%C3%A3o%20Freitas&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Jota', 0, 0, 'Zeca', 0, 'Interesse em finanças e empreendedorismo.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma2, 2, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (34,@bd_aluno,@bd_user,@bd_turma2,@bd_mat,2,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Valentina Moreira', 'valentina.moreira@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$1Q0TeMxPw7jL7aRIkh3S6OBUOvtnaJtbuzigGVVOObC3cbrOUDr.O', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Valentina%20Moreira&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Val', 0, 0, 'Avelã', 0, 'Gosto de aprender sobre negócios e comunicação.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (35,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Daniel Reis', 'daniel.reis@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$rZIkr.Eh2Ba3fWuELfhQIOzeXny9umPuGEzRIol08PRXXEOnPWDj.', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Daniel%20Reis&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Dani', 0, 0, 'Bolota', 0, 'Estudo de noite e gosto de caminhar pela manhã.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (36,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Sarah Nunes', 'sarah.nunes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$N8uFzta4pYBiMzcs82oiq.wN6P2YZWRUTcy2fF.Dak0D5wGuF8EjW', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Sarah%20Nunes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Sah', 0, 0, 'Café', 0, 'Amo música brasileira e escrever no meu diário.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (37,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Heitor Pereira', 'heitor.pereira@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$vDOfRgfE.3R7MAiOrovR3.FZ65tbetwd8HuzFz5vQH0rmzkicIiH6', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Heitor%20Pereira&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Hei', 0, 0, 'Duna', 0, 'Curto esportes e planilhas bem organizadas.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (38,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Ana Mendes', 'ana.mendes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$CirXwKTcOeKOayb3CQ6t8eP9xFx0BMgNDKnDKGkTaxX3cfWrrEyvq', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Ana%20Mendes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Aninha', 0, 0, 'Estrela', 0, 'Quero abrir meu próprio negócio um dia.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (39,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Bruno Ribeiro', 'bruno.ribeiro@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$xC9bJNSk0NTi3ATIhD4dJelSywxs2wp2rTHulUAVPiQhyf2A/IAEi', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Bruno%20Ribeiro&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Bru', 0, 0, 'Fubá', 0, 'Gosto de cozinhar para a família e assistir séries.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (40,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Amanda Rocha', 'amanda.rocha@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$rIXNJ8L3LbgQhaC4y8ZnJezzbU9ajlxsMKJtGevjlq8Yysz/mKL2W', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Amanda%20Rocha&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Mandy', 0, 0, 'Gota', 0, 'Amo natureza e projetos sustentáveis.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (41,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('André Silva', 'andre.silva@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$jYqqHkzNpRkhJ.68CzvH8e7enxBT5CbKDutqUHp9xRViTb2HSKhS2', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Andr%C3%A9%20Silva&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Deco', 0, 0, 'Hortelã', 0, 'Curto edição de áudio e tecnologia.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (42,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Melissa Moraes', 'melissa.moraes@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$a3zr.9oMVlcYLCKVdj.1vugx61OggkhptBQYulUEa34d3h5zj.ODq', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Melissa%20Moraes&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Mel', 0, 0, 'Íris', 0, 'Gosto de estudar marketing e criar artes.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (43,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,1);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Renan Souza', 'renan.souza@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$yubnhEwq7i2.QlTJWL4XLOd7/O4xFfIStzzg6DJgjPVATJA.7KcG2', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Renan%20Souza&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Ren', 0, 0, 'Jade', 0, 'Sempre procurando uma forma melhor de planejar a semana.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (44,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Giovanna Dias', 'giovanna.dias@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$7luUIuwszgqUPklOLarWQejOMUUB77rNWjGWjH7DwnCC665sQTDYO', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Giovanna%20Dias&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Gi', 0, 0, 'Kiko', 0, 'Adoro fazer listas, ler e ouvir música.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (45,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Vinícius Costa', 'vinicius.costa@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$659lnagpZT9KSfZNgG961.UJ74sW8O23HnG1UCkpldRlU3w3Htu2m', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Vin%C3%ADcius%20Costa&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Vini', 0, 0, 'Lima', 0, 'Gosto de desafios de raciocínio e de jogar com amigos.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (46,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Esther Barros', 'esther.barros@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$33Ja3axY/88EkvHw7jaiku5fimrUXJT1qnPiG3FXA6eiSkDtv9RUG', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Esther%20Barros&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Teté', 0, 0, 'Mimo', 0, 'Interesse em gestão de pessoas e trabalho em equipe.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (47,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,0);
    INSERT INTO tbl_usuario (nome, email, data_de_cadastro, email_verificado_em, status_conta, cadastro_completo_em, id_tipo_perfil) VALUES ('Caio Mota', 'caio.mota@horizonteverde.example.org', DATE_SUB(v_hoje, INTERVAL 130 DAY), TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1, TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'), 1);
    SET @bd_user = LAST_INSERT_ID();
    INSERT INTO tbl_credencial (id_usuario, id_tipo_login, senha_hash, criado_em) VALUES (@bd_user, 1, '$2b$10$nHQUigGvZ5qov6S9SQQMc.JS3CjG97igOxdc1nUuru3.WG1xd7TJu', TIMESTAMP(DATE_SUB(v_hoje, INTERVAL 130 DAY), '08:00:00'));
    INSERT INTO tbl_aluno (foto_de_perfil, url_banner, apelido, sequencia_atual_login, melhor_sequencia_login, nome_capivara, total_de_registros, biografia, id_usuario) VALUES ('https://api.dicebear.com/10.x/initials/svg?seed=Caio%20Mota&backgroundColor=497351&fontFamily=Arial', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Cai', 0, 0, 'Nori', 0, 'Curto trilhas, fotografia e aprender coisas novas.', @bd_user);
    SET @bd_aluno = LAST_INSERT_ID();
    INSERT INTO tbl_matricula (data_de_entrada, id_aluno, id_turma, id_turno, id_instituicao) VALUES (DATE_SUB(v_hoje, INTERVAL 130 DAY), @bd_aluno, @bd_turma3, 3, v_inst);
    SET @bd_mat = LAST_INSERT_ID();
    INSERT INTO bloom_hv_alunos VALUES (48,@bd_aluno,@bd_user,@bd_turma3,@bd_mat,3,0);
    INSERT INTO tbl_materia_aluno (id_materia, id_aluno)
    SELECT g.id_materia,a.id_aluno FROM bloom_hv_grade g JOIN bloom_hv_alunos a ON a.id_turma=g.id_turma;
    INSERT INTO tbl_preferencia_aluno (id_aluno)
    SELECT id_aluno FROM bloom_hv_alunos;
    INSERT INTO tbl_preferencia_vinculo_institucional (id_aluno, id_instituicao)
    SELECT id_aluno,v_inst FROM bloom_hv_alunos;
    INSERT INTO tbl_avaliacao_materia (data_avaliacao, descricao, id_materia_aluno, id_humor, data_aula, data_hora_registro, anonima, nivel_estresse, chave_idempotencia, id_matricula, id_materia_turma, id_aula_ocorrencia)
    SELECT o.data_aula,
        ELT(1+MOD(CRC32(CONCAT(a.n,':relato:',o.data_aula,':',g.slot)),5),'Entendi melhor o conteúdo com os exemplos.','A atividade em grupo ajudou na aprendizagem.','Precisei de mais tempo para acompanhar o ritmo.','Consegui organizar melhor as tarefas de hoje.','A aula foi produtiva, apesar do cansaço.'),
        ma.id, CASE WHEN MOD(CRC32(CONCAT(a.n,':humor:',o.data_aula,':',g.slot)),100)<(55-8*a.grupo+MOD(WEEK(o.data_aula),4)*6) THEN 1+MOD(a.n+g.slot,2)
             WHEN MOD(CRC32(CONCAT(a.n,':humor:',o.data_aula,':',g.slot)),100)<68 THEN 3
             WHEN MOD(CRC32(CONCAT(a.n,':humor:',o.data_aula,':',g.slot)),100)<88 THEN 4 ELSE 5+MOD(a.n,2) END,
        o.data_aula,TIMESTAMP(o.data_aula,o.horario_fim),1,MOD(CRC32(CONCAT(a.n,':estresse:',o.data_aula)),11),CONCAT('hv-av-',a.n,'-',o.data_aula,'-',g.slot),a.id_matricula,g.id_grade,o.id
    FROM bloom_hv_alunos a JOIN bloom_hv_grade g ON g.id_turma=a.id_turma
    JOIN tbl_aula_ocorrencia o ON o.id_materia_turma=g.id_grade
    JOIN tbl_materia_aluno ma ON ma.id_aluno=a.id_aluno AND ma.id_materia=g.id_materia
    WHERE a.respondente=1 AND o.status='realizada' AND MOD(CRC32(CONCAT(a.n,':presenca:',o.data_aula,':',g.slot)),100)<(64-8*a.grupo);
    INSERT INTO tbl_avaliacao_fator_impacto (id_avaliacao_materia, id_fator_impacto)
    SELECT av.id,f.id FROM tbl_avaliacao_materia av JOIN bloom_hv_alunos a ON av.id_matricula=a.id_matricula CROSS JOIN tbl_fator_impacto f WHERE f.id BETWEEN 1 AND 5 AND MOD(CRC32(CONCAT(av.chave_idempotencia,':impacto:',f.id)),100)<(CASE f.id WHEN 1 THEN 32 WHEN 2 THEN 20 WHEN 3 THEN 28 WHEN 4 THEN 39 ELSE 17 END + a.grupo*3);
    INSERT INTO tbl_avaliacao (id_avaliacao_materia, id_fator_influencia)
    SELECT av.id,f.id FROM tbl_avaliacao_materia av JOIN bloom_hv_alunos a ON av.id_matricula=a.id_matricula CROSS JOIN tbl_fator_influencia f WHERE f.id BETWEEN 1 AND 7 AND MOD(CRC32(CONCAT(av.chave_idempotencia,':influencia:',f.id)),100)<24;
    INSERT INTO tbl_diario (data_hora_registro, relato_do_dia, id_aluno, id_humor, id_instituicao)
    SELECT TIMESTAMP(d.dia,'20:00:00'),ELT(1+MOD(a.n+ABS(d.deslocamento),4),'Hoje organizei meus estudos e revisei as atividades.','Conversei com colegas e fiz uma pausa.','Tive dificuldade em uma tarefa, mas pedi orientação.','Reservei um tempo para descansar e refletir.'),a.id_aluno,1+MOD(CRC32(CONCAT(a.n,':diario:',d.dia)),6),v_inst FROM bloom_hv_alunos a CROSS JOIN bloom_hv_datas d WHERE d.deslocamento<0 AND MOD(CRC32(CONCAT(a.n,':registro:',d.dia)),100)<32;
    INSERT INTO tbl_diario_fator_impacto (id_diario, id_fator_impacto)
    SELECT d.id,1+MOD(CRC32(CONCAT(a.n,DATE(d.data_hora_registro))),5) FROM tbl_diario d JOIN bloom_hv_alunos a ON a.id_aluno=d.id_aluno WHERE d.id_instituicao=v_inst;
    INSERT INTO tbl_historico_acesso_aluno (id_aluno, data_hora_acesso, origem, plataforma)
    SELECT a.id_aluno,TIMESTAMP(d.dia,IF(MOD(a.n,4)=0 AND MOD(CRC32(CONCAT(a.n,d.dia)),100)<18,'23:10:00','17:20:00')),'aplicativo','web' FROM bloom_hv_alunos a CROSS JOIN bloom_hv_datas d WHERE d.deslocamento<0 AND MOD(CRC32(CONCAT(a.n,':acesso:',d.dia)),100)<65;
    UPDATE tbl_aluno al JOIN bloom_hv_alunos a ON a.id_aluno=al.id
    SET al.total_de_registros=(SELECT COUNT(*) FROM tbl_diario d WHERE d.id_aluno=al.id),
        al.ultimo_login=(SELECT DATE(MAX(h.data_hora_acesso)) FROM tbl_historico_acesso_aluno h WHERE h.id_aluno=al.id),
        al.ultimo_acesso_em=(SELECT MAX(h.data_hora_acesso) FROM tbl_historico_acesso_aluno h WHERE h.id_aluno=al.id);
    INSERT INTO tbl_compromisso (titulo, data_e_hora, descricao, expectativa, experiencia, concluido_em, id_aluno, icone_url, id_humor_antes, id_humor_depois)
    SELECT ELT(1+MOD(ABS(d.deslocamento),3),'Revisão de conteúdo','Entrega de projeto','Organizar a semana'),TIMESTAMP(d.dia,'19:00:00'),'Reservar um tempo para revisar o conteúdo e organizar as próximas entregas.','Concluir as atividades planejadas.',IF(d.deslocamento<0,'Consegui avançar no planejamento.',NULL),IF(d.deslocamento<0,TIMESTAMP(d.dia,'20:00:00'),NULL),a.id_aluno,(SELECT icone_url FROM tbl_icone_compromisso WHERE id=1),IF(d.deslocamento<0,3,NULL),IF(d.deslocamento<0,2,NULL) FROM bloom_hv_alunos a CROSS JOIN bloom_hv_datas d WHERE d.deslocamento IN(-21,-14,-7,2,5,9);
    INSERT INTO tbl_etapa_tarefa (concluida, data_conclusao, id_compromisso)
    SELECT IF(c.concluido_em IS NULL,0,1),c.concluido_em,c.id FROM tbl_compromisso c JOIN bloom_hv_alunos a ON c.id_aluno=a.id_aluno;
    INSERT INTO tbl_tarefa (nome, ciclos_totais, ciclos_concluidos, id_aluno, id_status_tarefa)
    SELECT 'Revisar exercícios do curso',4,2,id_aluno,2 FROM bloom_hv_alunos;
    INSERT INTO tbl_tarefa (nome, ciclos_totais, ciclos_concluidos, id_aluno, id_status_tarefa)
    SELECT 'Preparar apresentação em grupo',3,3,id_aluno,4 FROM bloom_hv_alunos;
    INSERT INTO tbl_pomodoro_tarefa (id_pomodoro, id_tarefa)
    SELECT 1,t.id FROM tbl_tarefa t JOIN bloom_hv_alunos a ON a.id_aluno=t.id_aluno;
    INSERT INTO tbl_historico_pomodoro (chave_idempotencia, data_hora, id_aluno, id_tarefa)
    SELECT CONCAT('hv-pom-',t.id,'-',d.deslocamento),TIMESTAMP(d.dia,'18:00:00'),a.id_aluno,t.id FROM tbl_tarefa t JOIN bloom_hv_alunos a ON a.id_aluno=t.id_aluno CROSS JOIN bloom_hv_datas d WHERE (t.id_status_tarefa=2 AND d.deslocamento IN(-2,-1)) OR (t.id_status_tarefa=4 AND d.deslocamento IN(-5,-4,-3));
    INSERT INTO tbl_anotacao (titulo, url_foto_capa, texto_conteudo, ultima_atualizacao, id_aluno, id_categoria_anotacao)
    SELECT 'Resumo da semana','https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80','Revisar pontos principais; organizar os exercícios; conversar com a equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'18:00:00'),id_aluno,1 FROM bloom_hv_alunos;
    INSERT INTO tbl_aluno_exercicio (data_hora, chave_idempotencia, id_exercicio, id_aluno)
    SELECT TIMESTAMP(d.dia,'21:00:00'),CONCAT('hv-ex-',a.n,'-',d.deslocamento),1+MOD(a.n+ABS(d.deslocamento),3),a.id_aluno FROM bloom_hv_alunos a CROSS JOIN bloom_hv_datas d WHERE d.deslocamento<0 AND MOD(CRC32(CONCAT(a.n,':ex:',d.dia)),100)<12;
    INSERT INTO tbl_historico_acao_aluno (codigo_acao, chave_idempotencia, data_hora, id_aluno)
    SELECT 'DIARIO_CRIADO',CONCAT('hv-diario-',d.id),d.data_hora_registro,d.id_aluno FROM tbl_diario d JOIN bloom_hv_alunos a ON a.id_aluno=d.id_aluno WHERE d.id_instituicao=v_inst;
    INSERT INTO tbl_historico_xp (codigo_acao, quantidade, chave_idempotencia, data_hora, id_aluno)
    SELECT 'DIARIO_CRIADO',10,CONCAT('hv-xp-diario-',d.id),d.data_hora_registro,d.id_aluno FROM tbl_diario d JOIN bloom_hv_alunos a ON a.id_aluno=d.id_aluno WHERE d.id_instituicao=v_inst;
    INSERT INTO tbl_gamificacao_aluno (xp_total, nivel, id_aluno)
    SELECT COALESCE(SUM(h.quantidade),0),fn_nivel_por_xp(COALESCE(SUM(h.quantidade),0)),a.id_aluno FROM bloom_hv_alunos a LEFT JOIN tbl_historico_xp h ON h.id_aluno=a.id_aluno GROUP BY a.id_aluno;
    INSERT INTO tbl_aluno_conquista (marco_de_progresso, data_conclusao, id_aluno, id_conquista)
    SELECT 1,MIN(d.data_hora_registro),a.id_aluno,c.id FROM bloom_hv_alunos a JOIN tbl_diario d ON d.id_aluno=a.id_aluno JOIN tbl_conquista c ON c.nome='Primeiro passo' GROUP BY a.id_aluno,c.id;
    UPDATE tbl_aluno al JOIN bloom_hv_alunos a ON a.id_aluno=al.id JOIN tbl_titulo t ON t.nome='Explorador da calma' JOIN tbl_aluno_conquista ac ON ac.id_aluno=al.id AND ac.id_conquista=t.id_conquista SET al.id_titulo_atual=t.id;
    INSERT INTO tbl_tarefa_diaria (nome, xp_recompensa, id_instituicao) VALUES ('Registrar meu bem-estar', 10, v_inst);
    SET @bd_td = LAST_INSERT_ID();
    INSERT INTO tbl_matricula_tarefa (data_conclusao, data_referencia, id_tarefa_diaria, id_matricula)
    SELECT TIMESTAMP(d.dia,'20:00:00'),d.dia,@bd_td,a.id_matricula FROM bloom_hv_alunos a CROSS JOIN bloom_hv_datas d WHERE d.deslocamento BETWEEN -30 AND -1 AND MOD(CRC32(CONCAT(a.n,':td1:',d.dia)),100)<35;
    INSERT INTO tbl_tarefa_diaria (nome, xp_recompensa, id_instituicao) VALUES ('Organizar o cronograma', 10, v_inst);
    SET @bd_td = LAST_INSERT_ID();
    INSERT INTO tbl_matricula_tarefa (data_conclusao, data_referencia, id_tarefa_diaria, id_matricula)
    SELECT TIMESTAMP(d.dia,'20:00:00'),d.dia,@bd_td,a.id_matricula FROM bloom_hv_alunos a CROSS JOIN bloom_hv_datas d WHERE d.deslocamento BETWEEN -30 AND -1 AND MOD(CRC32(CONCAT(a.n,':td2:',d.dia)),100)<35;
    INSERT INTO tbl_tarefa_diaria (nome, xp_recompensa, id_instituicao) VALUES ('Fazer uma pausa consciente', 10, v_inst);
    SET @bd_td = LAST_INSERT_ID();
    INSERT INTO tbl_matricula_tarefa (data_conclusao, data_referencia, id_tarefa_diaria, id_matricula)
    SELECT TIMESTAMP(d.dia,'20:00:00'),d.dia,@bd_td,a.id_matricula FROM bloom_hv_alunos a CROSS JOIN bloom_hv_datas d WHERE d.deslocamento BETWEEN -30 AND -1 AND MOD(CRC32(CONCAT(a.n,':td3:',d.dia)),100)<35;
    INSERT INTO tbl_evento (nome, descricao, custo, data_evento, horario_inicio, horario_fim, local_do_evento, url_imagem, status, publicado_em, id_usuario_autor, id_instituicao, id_sala, id_tipo_evento) VALUES ('Oficina de organização e estudos', 'Aprenda técnicas de planejamento semanal, revisão de conteúdos e organização de tarefas. Participação gratuita.', 0, DATE_ADD(v_hoje, INTERVAL -25 DAY), '14:00:00', '15:30:00', 'Auditório Ipê', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'concluido', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), v_admin, v_inst, @bd_sala4, 2);
    SET @bd_evento1 = LAST_INSERT_ID();
    INSERT INTO tbl_tag_evento (id_evento, id_tag) VALUES (@bd_evento1, 2);
    INSERT INTO tbl_evento_participacao (id_evento, id_aluno, status, inscrito_em)
    SELECT @bd_evento1,id_aluno,'presente',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 30 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+1,3)<>0;
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_imagem, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_evento, id_usuario_autor) VALUES ('Oficina de organização e estudos', 'Oficina de organização e estudos', 'Agenda institucional', 'Aprenda técnicas de planejamento semanal, revisão de conteúdos e organização de tarefas.', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Eventos', 4, DATE_ADD(v_hoje, INTERVAL -25 DAY), '14:00:00', '15:30:00', 'Aprenda técnicas de planejamento semanal, revisão de conteúdos e organização de tarefas. A atividade será realizada no Auditório Ipê. Confira o horário e organize sua participação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), 1, 1, v_inst, @bd_evento1, v_admin);
    SET @bd_com1 = LAST_INSERT_ID();
    INSERT INTO tbl_evento (nome, descricao, custo, data_evento, horario_inicio, horario_fim, local_do_evento, url_imagem, status, publicado_em, id_usuario_autor, id_instituicao, id_sala, id_tipo_evento) VALUES ('Roda de conversa e acolhimento', 'Encontro mediado pela equipe de acolhimento para conversar sobre convivência e rotina escolar. Participação gratuita.', 0, DATE_ADD(v_hoje, INTERVAL -12 DAY), '14:00:00', '15:30:00', 'Auditório Ipê', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'concluido', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), v_admin, v_inst, @bd_sala4, 1);
    SET @bd_evento2 = LAST_INSERT_ID();
    INSERT INTO tbl_tag_evento (id_evento, id_tag) VALUES (@bd_evento2, 3);
    INSERT INTO tbl_evento_participacao (id_evento, id_aluno, status, inscrito_em)
    SELECT @bd_evento2,id_aluno,'presente',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 30 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+2,3)<>0;
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_imagem, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_evento, id_usuario_autor) VALUES ('Roda de conversa e acolhimento', 'Roda de conversa e acolhimento', 'Agenda institucional', 'Encontro mediado pela equipe de acolhimento para conversar sobre convivência e rotina escolar.', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Eventos', 4, DATE_ADD(v_hoje, INTERVAL -12 DAY), '14:00:00', '15:30:00', 'Encontro mediado pela equipe de acolhimento para conversar sobre convivência e rotina escolar. A atividade será realizada no Auditório Ipê. Confira o horário e organize sua participação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), 1, 1, v_inst, @bd_evento2, v_admin);
    SET @bd_com2 = LAST_INSERT_ID();
    INSERT INTO tbl_evento (nome, descricao, custo, data_evento, horario_inicio, horario_fim, local_do_evento, url_imagem, status, publicado_em, id_usuario_autor, id_instituicao, id_sala, id_tipo_evento) VALUES ('Feira de projetos técnicos', 'Apresentação dos projetos desenvolvidos pelas turmas técnicas, com espaço para perguntas. Participação gratuita.', 0, DATE_ADD(v_hoje, INTERVAL 3 DAY), '14:00:00', '15:30:00', 'Auditório Ipê', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), v_admin, v_inst, @bd_sala4, 2);
    SET @bd_evento3 = LAST_INSERT_ID();
    INSERT INTO tbl_tag_evento (id_evento, id_tag) VALUES (@bd_evento3, 4);
    INSERT INTO tbl_evento_participacao (id_evento, id_aluno, status, inscrito_em)
    SELECT @bd_evento3,id_aluno,'inscrito',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 30 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+3,3)<>0;
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_imagem, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_evento, id_usuario_autor) VALUES ('Feira de projetos técnicos', 'Feira de projetos técnicos', 'Agenda institucional', 'Apresentação dos projetos desenvolvidos pelas turmas técnicas, com espaço para perguntas.', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Eventos', 4, DATE_ADD(v_hoje, INTERVAL 3 DAY), '14:00:00', '15:30:00', 'Apresentação dos projetos desenvolvidos pelas turmas técnicas, com espaço para perguntas. A atividade será realizada no Auditório Ipê. Confira o horário e organize sua participação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), 1, 1, v_inst, @bd_evento3, v_admin);
    SET @bd_com3 = LAST_INSERT_ID();
    INSERT INTO tbl_evento (nome, descricao, custo, data_evento, horario_inicio, horario_fim, local_do_evento, url_imagem, status, publicado_em, id_usuario_autor, id_instituicao, id_sala, id_tipo_evento) VALUES ('Campanha de bem-estar', 'Atividades sobre descanso, hábitos saudáveis e equilíbrio na rotina de estudos. Participação gratuita.', 0, DATE_ADD(v_hoje, INTERVAL 7 DAY), '14:00:00', '15:30:00', 'Auditório Ipê', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), v_admin, v_inst, @bd_sala4, 3);
    SET @bd_evento4 = LAST_INSERT_ID();
    INSERT INTO tbl_tag_evento (id_evento, id_tag) VALUES (@bd_evento4, 5);
    INSERT INTO tbl_evento_participacao (id_evento, id_aluno, status, inscrito_em)
    SELECT @bd_evento4,id_aluno,'inscrito',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 30 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+4,3)<>0;
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_imagem, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_evento, id_usuario_autor) VALUES ('Campanha de bem-estar', 'Campanha de bem-estar', 'Agenda institucional', 'Atividades sobre descanso, hábitos saudáveis e equilíbrio na rotina de estudos.', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Eventos', 4, DATE_ADD(v_hoje, INTERVAL 7 DAY), '14:00:00', '15:30:00', 'Atividades sobre descanso, hábitos saudáveis e equilíbrio na rotina de estudos. A atividade será realizada no Auditório Ipê. Confira o horário e organize sua participação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), 1, 1, v_inst, @bd_evento4, v_admin);
    SET @bd_com4 = LAST_INSERT_ID();
    INSERT INTO tbl_evento (nome, descricao, custo, data_evento, horario_inicio, horario_fim, local_do_evento, url_imagem, status, publicado_em, id_usuario_autor, id_instituicao, id_sala, id_tipo_evento) VALUES ('Encontro de integração', 'Momento de integração entre as turmas com atividades colaborativas. Participação gratuita.', 0, DATE_ADD(v_hoje, INTERVAL 12 DAY), '14:00:00', '15:30:00', 'Auditório Ipê', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), v_admin, v_inst, @bd_sala4, 4);
    SET @bd_evento5 = LAST_INSERT_ID();
    INSERT INTO tbl_tag_evento (id_evento, id_tag) VALUES (@bd_evento5, 1);
    INSERT INTO tbl_evento_participacao (id_evento, id_aluno, status, inscrito_em)
    SELECT @bd_evento5,id_aluno,'inscrito',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 30 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+5,3)<>0;
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_imagem, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_evento, id_usuario_autor) VALUES ('Encontro de integração', 'Encontro de integração', 'Agenda institucional', 'Momento de integração entre as turmas com atividades colaborativas.', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Eventos', 4, DATE_ADD(v_hoje, INTERVAL 12 DAY), '14:00:00', '15:30:00', 'Momento de integração entre as turmas com atividades colaborativas. A atividade será realizada no Auditório Ipê. Confira o horário e organize sua participação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), 1, 1, v_inst, @bd_evento5, v_admin);
    SET @bd_com5 = LAST_INSERT_ID();
    INSERT INTO tbl_evento (nome, descricao, custo, data_evento, horario_inicio, horario_fim, local_do_evento, url_imagem, status, publicado_em, id_usuario_autor, id_instituicao, id_sala, id_tipo_evento) VALUES ('Palestra sobre planejamento', 'Palestra sobre metas profissionais, planejamento e preparação para o mercado de trabalho. Participação gratuita.', 0, DATE_ADD(v_hoje, INTERVAL 21 DAY), '14:00:00', '15:30:00', 'Auditório Ipê', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), v_admin, v_inst, @bd_sala4, 1);
    SET @bd_evento6 = LAST_INSERT_ID();
    INSERT INTO tbl_tag_evento (id_evento, id_tag) VALUES (@bd_evento6, 2);
    INSERT INTO tbl_evento_participacao (id_evento, id_aluno, status, inscrito_em)
    SELECT @bd_evento6,id_aluno,'inscrito',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 30 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+6,3)<>0;
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_imagem, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_evento, id_usuario_autor) VALUES ('Palestra sobre planejamento', 'Palestra sobre planejamento', 'Agenda institucional', 'Palestra sobre metas profissionais, planejamento e preparação para o mercado de trabalho.', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Eventos', 4, DATE_ADD(v_hoje, INTERVAL 21 DAY), '14:00:00', '15:30:00', 'Palestra sobre metas profissionais, planejamento e preparação para o mercado de trabalho. A atividade será realizada no Auditório Ipê. Confira o horário e organize sua participação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 35 DAY),'09:00:00'), 1, 1, v_inst, @bd_evento6, v_admin);
    SET @bd_com6 = LAST_INSERT_ID();
    INSERT INTO tbl_evento (nome, descricao, data_evento, horario_inicio, horario_fim, url_imagem, status, id_instituicao, id_tipo_evento, id_usuario_autor) VALUES ('Reunião de planejamento pedagógico', 'Alinhamento da equipe pedagógica sobre o próximo ciclo de atividades.', DATE_ADD(v_hoje,INTERVAL 15 DAY), '10:00:00', '11:00:00', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'rascunho', v_inst, 5, v_admin);
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_banner, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_usuario_autor) VALUES ('Novos horários de atendimento', 'Novos horários de atendimento', 'Notícias Horizonte Verde', 'A secretaria atenderá das 8h às 12h e das 13h às 18h nos dias úteis.', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Avisos', 1, DATE_ADD(v_hoje,INTERVAL -16 DAY), '00:00:00', '23:59:59', 'A secretaria atenderá das 8h às 12h e das 13h às 18h nos dias úteis. Em caso de dúvidas, procure a coordenação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 20 DAY),'09:00:00'), 1, 1, v_inst, v_admin);
    SET @bd_com7 = LAST_INSERT_ID();
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_banner, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_usuario_autor) VALUES ('Biblioteca e materiais de apoio', 'Biblioteca e materiais de apoio', 'Notícias Horizonte Verde', 'A biblioteca disponibiliza novos materiais técnicos para consulta e empréstimo.', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Informativos', 2, DATE_ADD(v_hoje,INTERVAL -7 DAY), '00:00:00', '23:59:59', 'A biblioteca disponibiliza novos materiais técnicos para consulta e empréstimo. Em caso de dúvidas, procure a coordenação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 20 DAY),'09:00:00'), 1, 1, v_inst, v_admin);
    SET @bd_com8 = LAST_INSERT_ID();
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_banner, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_usuario_autor) VALUES ('Orientações para a semana de projetos', 'Orientações para a semana de projetos', 'Notícias Horizonte Verde', 'Organize os arquivos do projeto e combine as responsabilidades com sua equipe.', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Orientações', 3, DATE_ADD(v_hoje,INTERVAL -2 DAY), '00:00:00', '23:59:59', 'Organize os arquivos do projeto e combine as responsabilidades com sua equipe. Em caso de dúvidas, procure a coordenação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 20 DAY),'09:00:00'), 1, 1, v_inst, v_admin);
    SET @bd_com9 = LAST_INSERT_ID();
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_banner, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_usuario_autor) VALUES ('Organização da rotina de estudos', 'Organização da rotina de estudos', 'Notícias Horizonte Verde', 'Reserve horários de estudo e pequenas pausas durante a semana.', 'https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=1200&q=80', 'Informativos', 2, DATE_ADD(v_hoje,INTERVAL 0 DAY), '00:00:00', '23:59:59', 'Reserve horários de estudo e pequenas pausas durante a semana. Em caso de dúvidas, procure a coordenação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 20 DAY),'09:00:00'), 1, 1, v_inst, v_admin);
    SET @bd_com10 = LAST_INSERT_ID();
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_banner, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_usuario_autor) VALUES ('Calendário de entregas', 'Calendário de entregas', 'Notícias Horizonte Verde', 'Consulte os prazos de cada matéria e alinhe eventuais dúvidas com os professores.', 'https://images.unsplash.com/photo-1541829070764-84a7d30dd3f3?auto=format&fit=crop&w=1200&q=80', 'Avisos', 1, DATE_ADD(v_hoje,INTERVAL 2 DAY), '00:00:00', '23:59:59', 'Consulte os prazos de cada matéria e alinhe eventuais dúvidas com os professores. Em caso de dúvidas, procure a coordenação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 20 DAY),'09:00:00'), 1, 1, v_inst, v_admin);
    SET @bd_com11 = LAST_INSERT_ID();
    INSERT INTO tbl_comunicado (nome, titulo, subtitulo, descricao, url_banner, tipo, id_tipo_comunicado, data_comunicado, horario_inicio, horario_fim, conteudo, status, publicado_em, permitir_perguntas_anonimas, permitir_comentarios, id_instituicao, id_usuario_autor) VALUES ('Cuidados com o descanso', 'Cuidados com o descanso', 'Notícias Horizonte Verde', 'Mantenha horários regulares de sono e procure a equipe de acolhimento se precisar conversar.', 'https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=1200&q=80', 'Orientações', 3, DATE_ADD(v_hoje,INTERVAL 5 DAY), '00:00:00', '23:59:59', 'Mantenha horários regulares de sono e procure a equipe de acolhimento se precisar conversar. Em caso de dúvidas, procure a coordenação.', 'publicado', TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 20 DAY),'09:00:00'), 0, 0, v_inst, v_admin);
    SET @bd_com12 = LAST_INSERT_ID();
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com1, 2);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com1,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+1,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com1,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+1,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com1 FROM bloom_hv_alunos WHERE MOD(n+1,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com1);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com1,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com1 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com1,id FROM tbl_comentario WHERE id_comunicado=@bd_com1 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com2, 3);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com2,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+2,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com2,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+2,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com2 FROM bloom_hv_alunos WHERE MOD(n+2,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com2);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com2,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com2 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com2,id FROM tbl_comentario WHERE id_comunicado=@bd_com2 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com3, 4);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com3,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+3,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com3,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+3,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com3 FROM bloom_hv_alunos WHERE MOD(n+3,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com3);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com3,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com3 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com3,id FROM tbl_comentario WHERE id_comunicado=@bd_com3 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com4, 5);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com4,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+4,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com4,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+4,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com4 FROM bloom_hv_alunos WHERE MOD(n+4,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com4);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com4,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com4 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com4,id FROM tbl_comentario WHERE id_comunicado=@bd_com4 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com5, 1);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com5,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+5,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com5,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+5,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com5 FROM bloom_hv_alunos WHERE MOD(n+5,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com5);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com5,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com5 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com5,id FROM tbl_comentario WHERE id_comunicado=@bd_com5 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com6, 2);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com6,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+6,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com6,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+6,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com6 FROM bloom_hv_alunos WHERE MOD(n+6,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com6);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com6,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com6 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com6,id FROM tbl_comentario WHERE id_comunicado=@bd_com6 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com7, 3);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com7,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+7,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com7,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+7,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com7 FROM bloom_hv_alunos WHERE MOD(n+7,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com7);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com7,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com7 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com7,id FROM tbl_comentario WHERE id_comunicado=@bd_com7 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com8, 4);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com8,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+8,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com8,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+8,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com8 FROM bloom_hv_alunos WHERE MOD(n+8,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com8);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com8,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com8 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com8,id FROM tbl_comentario WHERE id_comunicado=@bd_com8 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com9, 5);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com9,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+9,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com9,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+9,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com9 FROM bloom_hv_alunos WHERE MOD(n+9,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com9);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com9,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com9 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com9,id FROM tbl_comentario WHERE id_comunicado=@bd_com9 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com10, 1);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com10,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+10,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com10,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+10,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com10 FROM bloom_hv_alunos WHERE MOD(n+10,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com10);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com10,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com10 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com10,id FROM tbl_comentario WHERE id_comunicado=@bd_com10 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com11, 2);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com11,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+11,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com11,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+11,3)=0;
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado)
    SELECT ELT(1+MOD(n,3),'Gostei da proposta!','Obrigado pelo aviso.','Vou acompanhar a atividade.'),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'11:00:00'),id_usuario,@bd_com11 FROM bloom_hv_alunos WHERE MOD(n+11,9)=0;
    SET @bd_pai=(SELECT MIN(id) FROM tbl_comentario WHERE id_comunicado=@bd_com11);
    INSERT INTO tbl_comentario (texto, data_hora, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Também achei interessante!',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'12:00:00'),id_usuario,@bd_com11,@bd_pai FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, anonimo, status, id_usuario, id_comunicado)
    SELECT 'A atividade terá material complementar?',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'13:00:00'),'PERGUNTA',MOD(n,2),'respondida',id_usuario,@bd_com11 FROM bloom_hv_alunos WHERE n IN(2,3);
    INSERT INTO tbl_comentario (texto, data_hora, tipo_interacao, id_usuario, id_comunicado, id_comentario_pai)
    SELECT 'Sim, os materiais serão disponibilizados pela equipe.',TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'14:00:00'),'PERGUNTA',v_admin,@bd_com11,id FROM tbl_comentario WHERE id_comunicado=@bd_com11 AND tipo_interacao='PERGUNTA' AND id_comentario_pai IS NULL;
    INSERT INTO tbl_comunicado_tag (id_comunicado, id_tag) VALUES (@bd_com12, 3);
    INSERT INTO tbl_comunicado_leitura (id_comunicado, id_aluno, visualizado_em)
    SELECT @bd_com12,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:00:00') FROM bloom_hv_alunos WHERE MOD(n+12,4)<>0;
    INSERT INTO tbl_comunicado_curtida (id_comunicado, id_aluno, data_hora)
    SELECT @bd_com12,id_aluno,TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'10:05:00') FROM bloom_hv_alunos WHERE MOD(n+12,3)=0;
    INSERT INTO tbl_comentario_favorito (id_comentario, id_aluno)
    SELECT c.id,a.id_aluno FROM tbl_comentario c JOIN tbl_comunicado co ON co.id=c.id_comunicado CROSS JOIN bloom_hv_alunos a WHERE co.id_instituicao=v_inst AND c.tipo_interacao='COMENTARIO' AND MOD(a.n+c.id,11)=0;
    INSERT INTO tbl_notificacao (titulo, mensagem, tipo, referencia_tipo, referencia_id, id_instituicao, id_comunicado, id_aluno, lida, data_hora)
    SELECT 'Novo comunicado',c.titulo,'comunicado','comunicado',c.id,v_inst,c.id,a.id_aluno,MOD(a.n,2),TIMESTAMP(DATE_SUB(v_hoje,INTERVAL 1 DAY),'09:00:00') FROM tbl_comunicado c CROSS JOIN bloom_hv_alunos a WHERE c.id_instituicao=v_inst AND c.id IN(@bd_com7,@bd_com8,@bd_com9);
    INSERT INTO tbl_rede_de_apoio (nome, descricao, telefone, email, especialidade, latitude, longitude, endereco, cep, id_categoria_rede_apoio, fonte_dados) VALUES ('Espaço Acolher', 'Referência interna da rede de apoio. Atendimento não disponível por este cadastro.', '00000000000', 'rede1@horizonteverde.example.org', 'Acolhimento psicológico ilustrativo', -23.553, -46.933, 'Itapevi/SP — endereço não informado', '00000-000', 1, 'manual');
    SET @bd_rede = LAST_INSERT_ID();
    INSERT INTO tbl_instituicao_rede_apoio (id_instituicao, id_rede_de_apoio, criado_por) VALUES (v_inst, @bd_rede, v_admin);
    INSERT INTO tbl_avaliacao_rede_apoio (id_rede_de_apoio, id_aluno, nota, comentario)
    SELECT @bd_rede,id_aluno,3+MOD(n+1,3),'O atendimento foi atencioso e as orientações foram claras.' FROM bloom_hv_alunos WHERE MOD(n+1,4)=0;
    INSERT INTO tbl_rede_de_apoio (nome, descricao, telefone, email, especialidade, latitude, longitude, endereco, cep, id_categoria_rede_apoio, fonte_dados) VALUES ('Centro Vida', 'Referência interna da rede de apoio. Atendimento não disponível por este cadastro.', '00000000000', 'rede2@horizonteverde.example.org', 'Orientação de saúde', -23.556, -46.936, 'Itapevi/SP — endereço não informado', '00000-000', 2, 'manual');
    SET @bd_rede = LAST_INSERT_ID();
    INSERT INTO tbl_instituicao_rede_apoio (id_instituicao, id_rede_de_apoio, criado_por) VALUES (v_inst, @bd_rede, v_admin);
    INSERT INTO tbl_avaliacao_rede_apoio (id_rede_de_apoio, id_aluno, nota, comentario)
    SELECT @bd_rede,id_aluno,3+MOD(n+2,3),'O atendimento foi atencioso e as orientações foram claras.' FROM bloom_hv_alunos WHERE MOD(n+2,4)=0;
    INSERT INTO tbl_rede_de_apoio (nome, descricao, telefone, email, especialidade, latitude, longitude, endereco, cep, id_categoria_rede_apoio, fonte_dados) VALUES ('Rede Vínculo', 'Referência interna da rede de apoio. Atendimento não disponível por este cadastro.', '00000000000', 'rede3@horizonteverde.example.org', 'Assistência social', -23.559, -46.939, 'Itapevi/SP — endereço não informado', '00000-000', 3, 'manual');
    SET @bd_rede = LAST_INSERT_ID();
    INSERT INTO tbl_instituicao_rede_apoio (id_instituicao, id_rede_de_apoio, criado_por) VALUES (v_inst, @bd_rede, v_admin);
    INSERT INTO tbl_avaliacao_rede_apoio (id_rede_de_apoio, id_aluno, nota, comentario)
    SELECT @bd_rede,id_aluno,3+MOD(n+3,3),'O atendimento foi atencioso e as orientações foram claras.' FROM bloom_hv_alunos WHERE MOD(n+3,4)=0;
    INSERT INTO tbl_rede_de_apoio (nome, descricao, telefone, email, especialidade, latitude, longitude, endereco, cep, id_categoria_rede_apoio, fonte_dados) VALUES ('Espaço Proteção', 'Referência interna da rede de apoio. Atendimento não disponível por este cadastro.', '00000000000', 'rede4@horizonteverde.example.org', 'Orientação e proteção', -23.562, -46.942, 'Itapevi/SP — endereço não informado', '00000-000', 4, 'manual');
    SET @bd_rede = LAST_INSERT_ID();
    INSERT INTO tbl_instituicao_rede_apoio (id_instituicao, id_rede_de_apoio, criado_por) VALUES (v_inst, @bd_rede, v_admin);
    INSERT INTO tbl_avaliacao_rede_apoio (id_rede_de_apoio, id_aluno, nota, comentario)
    SELECT @bd_rede,id_aluno,3+MOD(n+4,3),'O atendimento foi atencioso e as orientações foram claras.' FROM bloom_hv_alunos WHERE MOD(n+4,4)=0;
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=1;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0001', 'Alguns colegas têm feito piadas sobre mim durante o intervalo. Isso tem me deixado desconfortável e gostaria de orientação.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -3 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -3 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 1, v_inst, @bd_aluno, 1, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 1);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -3 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -3 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -3 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -3 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-1-0');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=2;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0002', 'Recebi comentários insistentes que me deixaram desconfortável, mesmo depois de pedir que parassem. Gostaria de conversar em particular.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -6 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 2, v_inst, @bd_aluno, 2, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 2);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-2-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-2-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -6 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-2-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=3;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0003', 'Fui excluído de uma atividade em grupo por comentários sobre minhas características pessoais. Preciso de apoio para lidar com a situação.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -9 DAY), '09:00:00', 'Pátio', 0, TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'), @bd_user, @bd_local1, 3, v_inst, @bd_aluno, 3, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 3);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'),INTERVAL 2 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=3;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_auditoria_denuncia (id_denuncia, id_usuario, acao, detalhe, criado_em) VALUES (@bd_den, @bd_user, 'identificacao_voluntaria', JSON_OBJECT('origem','carga_institucional'), TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'));
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-3-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-3-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -9 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-3-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=4;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0004', 'Houve uma discussão no pátio que terminou com empurrões. Gostaria que a equipe acompanhasse a situação.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -12 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 4, v_inst, @bd_aluno, 4, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 4);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 2 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=3;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 3 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=4;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 45 MINUTE), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 3 HOUR), 'encerrada', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-4-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-4-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -12 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-4-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=5;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0005', 'Um colega fez comentários ameaçadores durante o intervalo e fiquei preocupado com a convivência na turma.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -15 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -15 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 1, v_inst, @bd_aluno, 5, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 5);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -15 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -15 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -15 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -15 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-5-0');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=6;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0006', 'Mensagens ofensivas sobre mim foram compartilhadas em um grupo de estudantes. Gostaria de orientação sobre como proceder.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -18 DAY), '09:00:00', 'Pátio', 0, TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'), @bd_user, @bd_local1, 2, v_inst, @bd_aluno, 6, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 6);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_auditoria_denuncia (id_denuncia, id_usuario, acao, detalhe, criado_em) VALUES (@bd_den, @bd_user, 'identificacao_voluntaria', JSON_OBJECT('origem','carga_institucional'), TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'));
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-6-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-6-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -18 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-6-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=7;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0007', 'Tenho enfrentado dificuldades na convivência escolar e gostaria de conversar com a coordenação.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -21 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 3, v_inst, @bd_aluno, 7, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 7);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'),INTERVAL 2 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=3;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-7-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-7-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -21 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-7-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=8;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0008', 'Um grupo de colegas faz brincadeiras repetidas às minhas custas. Estou evitando ficar no pátio por causa disso.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -24 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 4, v_inst, @bd_aluno, 1, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 1);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 2 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=3;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 3 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=4;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 45 MINUTE), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 3 HOUR), 'encerrada', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-8-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-8-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -24 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-8-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=9;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0009', 'Uma pessoa tem insistido em interações que já deixei claro que não desejo. Gostaria de receber apoio.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -27 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -27 DAY), '09:00:00', 'Pátio', 0, TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -27 DAY),'10:00:00'), @bd_user, @bd_local1, 1, v_inst, @bd_aluno, 2, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 2);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -27 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_auditoria_denuncia (id_denuncia, id_usuario, acao, detalhe, criado_em) VALUES (@bd_den, @bd_user, 'identificacao_voluntaria', JSON_OBJECT('origem','carga_institucional'), TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -27 DAY),'10:00:00'));
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -27 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -27 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -27 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-9-0');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=10;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0010', 'Ouvi comentários depreciativos sobre minha origem durante uma conversa entre colegas. A situação me afetou.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -30 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 2, v_inst, @bd_aluno, 3, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 3);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-10-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-10-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -30 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-10-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=11;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0011', 'Uma discussão entre estudantes ficou agressiva e me deixou inseguro durante o intervalo.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -33 DAY), '09:00:00', 'Pátio', 1, NULL, NULL, @bd_local1, 3, v_inst, @bd_aluno, 4, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 4);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'),INTERVAL 2 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=3;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'),INTERVAL 45 MINUTE), NULL, 'aberta', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-11-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-11-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -33 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-11-2');
    SELECT id_aluno,id_usuario INTO @bd_aluno,@bd_user FROM bloom_hv_alunos WHERE n=12;
    INSERT INTO tbl_denuncia (protocolo, descricao_do_relato, data_hora, data_ocorrencia, horario_aproximado, local, anonima, identificada_em, id_usuario_identificacao, id_local_instituicao, id_status_denuncia, id_instituicao, id_aluno, id_tipo_denuncia, id_tipo_envolvido) VALUES ('HV-2026-0012', 'Recebi uma ameaça verbal e gostaria de conversar com a equipe antes de retornar às atividades em grupo.', TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'), DATE_ADD(v_hoje,INTERVAL -36 DAY), '09:00:00', 'Pátio', 0, TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'), @bd_user, @bd_local1, 4, v_inst, @bd_aluno, 5, 1);
    SET @bd_den = LAST_INSERT_ID();
    INSERT INTO tbl_denuncia_tipo (id_denuncia, id_tipo_denuncia) VALUES (@bd_den, 5);
    INSERT INTO tbl_denuncia_envolvido (id_denuncia, id_tipo_envolvido) VALUES (@bd_den, 1);
    INSERT INTO tbl_local_ocorrencia (nome, id_denuncia) VALUES ('Pátio', @bd_den);
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 0 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',NULL FROM tbl_status_denuncia WHERE id=1;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 1 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=2;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 2 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=3;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_historico_status_denuncia (data_hora, id_denuncia, nome, codigo, id_status_denuncia, observacao, id_usuario_responsavel)
    SELECT DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 3 HOUR),@bd_den,nome,codigo,id,'Atualização do acompanhamento pela equipe responsável.',v_admin FROM tbl_status_denuncia WHERE id=4;
    SET @bd_hist=LAST_INSERT_ID();
    INSERT INTO tbl_auditoria_denuncia (id_denuncia, id_usuario, acao, detalhe, criado_em) VALUES (@bd_den, @bd_user, 'identificacao_voluntaria', JSON_OBJECT('origem','carga_institucional'), TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'));
    INSERT INTO tbl_chat_anonimo (data_de_abertura, ultima_atualizacao, encerrado_em, status_sala, id_denuncia, id_historico_status) VALUES (TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 45 MINUTE), DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 3 HOUR), 'encerrada', @bd_den, @bd_hist);
    SET @bd_chat = LAST_INSERT_ID();
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá, gostaria de conversar melhor sobre o que aconteceu.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 0 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-12-0');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Olá! A equipe está disponível para acolher você.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 15 MINUTE), 1, 'instituicao', v_admin, @bd_chat, 'hv-msg-12-1');
    INSERT INTO tbl_mensagem_chat (texto, data_hora, enviada_pela_instituicao, remetente_tipo, id_usuario_remetente, id_chat_anonimo, client_message_id) VALUES ('Agradeço a atenção. Vou aguardar as orientações.', DATE_ADD(TIMESTAMP(DATE_ADD(v_hoje, INTERVAL -36 DAY),'10:00:00'),INTERVAL 30 MINUTE), 0, 'estudante', @bd_user, @bd_chat, 'hv-msg-12-2');
    -- Artes/capas de exemplo e pecas desbloqueadas pela conquista ja concluida.
    INSERT INTO tbl_aluno_peca_desbloqueada (data_desbloqueio,id_aluno,id_peca_capivara)
    SELECT ac.data_conclusao,ac.id_aluno,p.id FROM tbl_aluno_conquista ac
    JOIN bloom_hv_alunos a ON a.id_aluno=ac.id_aluno
    JOIN tbl_conjunto_capivara c ON c.id_conquista=ac.id_conquista
    JOIN tbl_peca_capivara p ON p.id_conjunto_capivara=c.id
    WHERE ac.data_conclusao IS NOT NULL;
    INSERT INTO tbl_aluno_peca_equipada (id_aluno,id_peca_capivara,id_categoria_peca)
    SELECT u.id_aluno,MIN(u.id_peca_capivara),p.id_categoria_peca
    FROM tbl_aluno_peca_desbloqueada u JOIN bloom_hv_alunos a ON a.id_aluno=u.id_aluno
    JOIN tbl_peca_capivara p ON p.id=u.id_peca_capivara GROUP BY u.id_aluno,p.id_categoria_peca;
    SET v_d=1;
    WHILE v_d<=12 DO
        SELECT id_aluno,id_matricula INTO @bd_aluno,@bd_mat FROM bloom_hv_alunos WHERE n=v_d;
        SET @bd_diario=(SELECT MIN(id) FROM tbl_diario WHERE id_aluno=@bd_aluno);
        IF @bd_diario IS NOT NULL THEN
            INSERT INTO tbl_foto (url_foto) VALUES ('https://images.unsplash.com/photo-1741707596991-89e3d5dc6735?auto=format&fit=crop&w=900&q=80');
            INSERT INTO tbl_foto_diario (id_diario,id_foto) VALUES (@bd_diario,LAST_INSERT_ID());
        END IF;
        SET @bd_av=(SELECT MIN(id) FROM tbl_avaliacao_materia WHERE id_matricula=@bd_mat);
        IF @bd_av IS NOT NULL THEN
            INSERT INTO tbl_foto (url_foto) VALUES ('https://images.unsplash.com/photo-1580582932707-520aed937b7b?auto=format&fit=crop&w=900&q=80');
            INSERT INTO tbl_foto_avaliacao (id_avaliacao_materia,id_foto) VALUES (@bd_av,LAST_INSERT_ID());
        END IF;
        SET v_d=v_d+1;
    END WHILE;
    UPDATE tbl_diario d JOIN bloom_hv_alunos a ON a.id_aluno=d.id_aluno
    SET d.marca_pagina=1,d.nome_marca_pagina='Reflexões de estudo',d.cor_marca_pagina='verde'
    WHERE MOD(CRC32(CONCAT(a.n,DATE(d.data_hora_registro))),100)<8;
    UPDATE tbl_avaliacao_materia av JOIN bloom_hv_alunos a ON a.id_matricula=av.id_matricula
    SET av.marca_pagina=1,av.cor_marca_pagina='verde' WHERE MOD(CRC32(av.chave_idempotencia),100)<6;
    -- Restringe um rascunho interno a uma turma sem publicacao correspondente.
    INSERT INTO tbl_evento_turma (id_evento,id_turma)
    SELECT id,@bd_turma1 FROM tbl_evento WHERE id_instituicao=v_inst AND status='rascunho';

    CREATE TEMPORARY TABLE bloom_hv_ultimas (
        inicio DATE NOT NULL, fim DATE NOT NULL, id_turma INT NOT NULL, id_aluno INT NOT NULL,
        categoria VARCHAR(20) NOT NULL, PRIMARY KEY (inicio,id_turma,id_aluno)
    );
    INSERT INTO bloom_hv_ultimas (inicio,fim,id_turma,id_aluno,categoria)
    SELECT inicio,fim,id_turma,id_aluno,categoria_analitica FROM (
        SELECT s.inicio,s.fim,v.id_turma,v.id_aluno,v.categoria_analitica,
        ROW_NUMBER() OVER (PARTITION BY s.inicio,v.id_turma,v.id_aluno ORDER BY v.data_hora_registro DESC,v.id_avaliacao_materia DESC) AS rn
        FROM bloom_hv_semanas s JOIN vw_avaliacoes_materia_estudante v ON v.data_avaliacao BETWEEN s.inicio AND s.fim
        JOIN bloom_hv_alunos a ON a.id_aluno=v.id_aluno AND a.id_turma=v.id_turma
        WHERE v.id_instituicao=v_inst
    ) AS ranked WHERE rn=1;
    CREATE TEMPORARY TABLE bloom_hv_amostras (inicio DATE NOT NULL,fim DATE NOT NULL,id_turma INT NOT NULL,respondentes INT NOT NULL,matriculados INT NOT NULL,PRIMARY KEY(inicio,id_turma));
    INSERT INTO bloom_hv_amostras
    SELECT u.inicio,u.fim,u.id_turma,COUNT(*), (SELECT COUNT(DISTINCT m.id_aluno) FROM tbl_matricula m WHERE m.id_turma=u.id_turma AND m.ativa=1)
    FROM bloom_hv_ultimas u GROUP BY u.inicio,u.fim,u.id_turma;

    INSERT INTO tbl_indicador_instituicao_snapshot (id_instituicao, id_indicador, id_curso, id_turma, periodo_tipo, periodo_inicio, periodo_fim, valor, numerador, denominador, tamanho_amostra)
    SELECT v_inst,i.id,t.id_curso,a.id_turma,'semana',a.inicio,a.fim,
       ROUND(100*SUM(CASE WHEN u.categoria=IF(i.codigo='indice_bem_estar','bem',i.codigo) THEN 1 ELSE 0 END)/a.respondentes,3),
       SUM(CASE WHEN u.categoria=IF(i.codigo='indice_bem_estar','bem',i.codigo) THEN 1 ELSE 0 END),a.respondentes,a.respondentes
    FROM bloom_hv_amostras a JOIN bloom_hv_ultimas u ON u.inicio=a.inicio AND u.id_turma=a.id_turma JOIN tbl_turma t ON t.id=a.id_turma
    CROSS JOIN tbl_indicador_tipo i WHERE i.codigo IN('bem','atencao','regular','alerta','indice_bem_estar')
    AND a.respondentes>=GREATEST(5,CEIL(a.matriculados/3))
    GROUP BY i.id,i.codigo,t.id_curso,a.id_turma,a.inicio,a.fim,a.respondentes;
    INSERT INTO tbl_indicador_instituicao_snapshot (id_instituicao, id_indicador, id_curso, id_turma, periodo_tipo, periodo_inicio, periodo_fim, valor, numerador, denominador, tamanho_amostra)
    SELECT v_inst,i.id,t.id_curso,a.id_turma,'semana',a.inicio,a.fim,ROUND(100*a.respondentes/a.matriculados,3),a.respondentes,a.matriculados,a.respondentes FROM bloom_hv_amostras a JOIN tbl_turma t ON t.id=a.id_turma JOIN tbl_indicador_tipo i ON i.codigo='participacao' WHERE a.respondentes>=GREATEST(5,CEIL(a.matriculados/3));
    INSERT INTO tbl_indicador_instituicao_snapshot (id_instituicao, id_indicador, id_curso, id_turma, periodo_tipo, periodo_inicio, periodo_fim, valor, numerador, denominador, tamanho_amostra)
    SELECT v_inst,i.id,t.id_curso,a.id_turma,'semana',a.inicio,a.fim,
    ROUND(100*COUNT(DISTINCT CASE WHEN f.id IS NOT NULL THEN v.id_aluno END)/a.matriculados,3),COUNT(DISTINCT CASE WHEN f.id IS NOT NULL THEN v.id_aluno END),a.matriculados,a.respondentes
    FROM bloom_hv_amostras a JOIN tbl_turma t ON t.id=a.id_turma
    JOIN vw_avaliacoes_materia_estudante v ON v.id_turma=a.id_turma AND v.data_avaliacao BETWEEN a.inicio AND a.fim
    CROSS JOIN tbl_indicador_tipo i
    LEFT JOIN tbl_avaliacao_fator_impacto r ON r.id_avaliacao_materia=v.id_avaliacao_materia
    LEFT JOIN tbl_fator_impacto f ON f.id=r.id_fator_impacto AND f.codigo=CASE i.codigo WHEN 'estresse_academico' THEN 'sobrecarga_academica' WHEN 'ansiedade_estudos' THEN 'ansiedade' WHEN 'pertencimento' THEN 'falta_de_pertencimento' ELSE i.codigo END
    WHERE i.codigo IN('estresse_academico','sobrecarga_academica','ansiedade_estudos','organizacao','pertencimento') AND a.respondentes>=GREATEST(5,CEIL(a.matriculados/3))
    GROUP BY i.id,t.id_curso,a.id_turma,a.inicio,a.fim,a.matriculados,a.respondentes;
    INSERT INTO tbl_indicador_instituicao_snapshot (id_instituicao, id_indicador, id_curso, id_turma, periodo_tipo, periodo_inicio, periodo_fim, valor, numerador, denominador, tamanho_amostra)
    SELECT v_inst,i.id,t.id_curso,a.id_turma,'semana',a.inicio,a.fim,ROUND(100*COUNT(DISTINCT h.id_aluno)/a.matriculados,3),COUNT(DISTINCT h.id_aluno),a.matriculados,a.respondentes
    FROM bloom_hv_amostras a JOIN tbl_turma t ON t.id=a.id_turma JOIN tbl_matricula m ON m.id_turma=a.id_turma AND m.ativa=1
    JOIN tbl_indicador_tipo i ON i.codigo='qualidade_sono'
    LEFT JOIN tbl_historico_acesso_aluno h ON h.id_aluno=m.id_aluno AND h.data_hora_acesso>=a.inicio AND h.data_hora_acesso<DATE_ADD(a.fim,INTERVAL 1 DAY) AND (HOUR(h.data_hora_acesso)>=22 OR HOUR(h.data_hora_acesso)<6)
    WHERE a.respondentes>=GREATEST(5,CEIL(a.matriculados/3)) GROUP BY i.id,t.id_curso,a.id_turma,a.inicio,a.fim,a.matriculados,a.respondentes;
    -- Resumo para homologacao (somente dados da instituicao Horizonte Verde).
    COMMIT;
    SELECT v_inst AS id_instituicao_hv, (SELECT COUNT(*) FROM bloom_hv_alunos) AS alunos,
        (SELECT COUNT(*) FROM tbl_avaliacao_materia av JOIN tbl_matricula m ON m.id=av.id_matricula WHERE m.id_instituicao=v_inst) AS avaliacoes,
        (SELECT COUNT(*) FROM tbl_diario WHERE id_instituicao=v_inst) AS diarios,
        (SELECT COUNT(*) FROM tbl_indicador_instituicao_snapshot WHERE id_instituicao=v_inst) AS snapshots;
    DROP TEMPORARY TABLE IF EXISTS bloom_hv_alunos, bloom_hv_grade, bloom_hv_datas, bloom_hv_semanas, bloom_hv_ultimas, bloom_hv_amostras;
    DO RELEASE_LOCK('bloom_hv_carga_202612');
END$$
DELIMITER ;
CALL sp_bloom_hv_carga_202612();
DROP PROCEDURE IF EXISTS sp_bloom_hv_carga_202612;

-- ============================================================================
-- BLOOM | CREATE CONSOLIDADO - AUTENTICACAO + ESTUDANTE + INSTITUICAO + CHATBOT
-- Banco: db_senai_bloom
-- Versao: schema alinhado a Autenticacao V4, Estudante V4.1 e Instituicao V4
-- Compatibilidade: MySQL 8.0.16+ (CHECK constraints aplicadas)
--
-- IMPORTANTE: script para instalacao nova em schema vazio. Nao e migracao para
-- banco existente. Para banco com dados, gerar e aplicar migracao aditiva apos
-- comparar o schema real. Este arquivo nao executa DROP nem apaga dados.
-- Arquivos binarios permanecem no armazenamento; tbl_midia guarda metadados.
-- Imagens de curso, materia, turma e sala sao referencias opcionais a tbl_midia.
-- ============================================================================

CREATE DATABASE IF NOT EXISTS db_senai_bloom
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE db_senai_bloom;

#=======================================================
# 1. TABELAS DE APOIO
#=======================================================

#--------tbl_tipo_perfil------
create table tbl_tipo_perfil (
    id      int not null auto_increment primary key,
    nome    varchar(30) not null,
    codigo  varchar(30),
    ativo   tinyint not null default 1,
    constraint uq_tipo_perfil_nome unique (nome),
    constraint uq_tipo_perfil_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci; -- Configura suporte a transações/FKs, acentos/emojis (utf8mb4) e buscas sem diferenciar maiúsculas de minúsculas (boas práticas)

#--------tbl_tipo_login------

create table tbl_tipo_login (
    id      int not null auto_increment primary key,
    tipo    varchar(15) not null,
    codigo  varchar(30),
    constraint uq_tipo_login_tipo unique (tipo),
    constraint uq_tipo_login_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_estado------

create table tbl_estado (
    id              int not null auto_increment primary key,
    codigo_ibge     int unsigned not null,
    nome            varchar(100) not null,
    sigla           varchar(10) not null,
    constraint uq_estado_codigo_ibge unique (codigo_ibge),
    constraint uq_estado_sigla unique (sigla)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tipo_evento------

create table tbl_tipo_evento (
    id      int not null auto_increment primary key,
    nome    varchar(100) not null,
    codigo  varchar(40),
    ativo   tinyint not null default 1,
    constraint uq_tipo_evento_nome unique (nome),
    constraint uq_tipo_evento_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tipo_conquista------

create table tbl_tipo_conquista (
    id      int not null auto_increment primary key,
    nome    varchar(30) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#--------tbl_tipo_sala------

create table tbl_tipo_sala (
    id      int not null auto_increment primary key,
    tipo    varchar(100) not null,
    codigo  varchar(40),
    ativo   tinyint not null default 1,
    constraint uq_tipo_sala_tipo unique (tipo),
    constraint uq_tipo_sala_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tipo_curso------

create table tbl_tipo_curso (
    id      int not null auto_increment primary key,
    nome    varchar(50) not null,
    codigo  varchar(40),
    ativo   tinyint not null default 1,
    constraint uq_tipo_curso_nome unique (nome),
    constraint uq_tipo_curso_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_intervalo------

create table tbl_intervalo (
    id              int not null auto_increment primary key,
    horario_inicio  time not null,
    horario_fim     time not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_cargo-------

create table tbl_cargo (
    id              int not null auto_increment primary key,
    nome            varchar(80) not null,
    codigo          varchar(50),
    categoria       enum('administrativo', 'funcionario') not null default 'funcionario',
    ativo           tinyint not null default 1,
    constraint uq_cargo_nome unique (nome),
    constraint uq_cargo_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_segmento_educacional-------

create table tbl_segmento_educacional (
    id          int not null auto_increment primary key,
    segmento    varchar(100) not null,
    codigo      varchar(50),
    ativo       tinyint not null default 1,
    constraint uq_segmento_educacional_nome unique (segmento),
    constraint uq_segmento_educacional_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_turno-------

create table tbl_turno (
    id              int not null auto_increment primary key,
    nome            varchar(30) not null,
    horario_inicio  time,
    horario_fim     time,
    constraint uq_turno_nome unique (nome)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- tbl_evidencia sera declarada apos tbl_midia para permitir a chave estrangeira.
#--------tbl_tipo_envolvido-------

create table tbl_tipo_envolvido (
    id int not null auto_increment primary key,
    tipo varchar(80) not null,
    codigo varchar(50),
    ativo tinyint not null default 1,
    constraint uq_tipo_envolvido_nome unique (tipo),
    constraint uq_tipo_envolvido_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tipo_denuncia-------

create table tbl_tipo_denuncia (
    id int not null auto_increment primary key,
    nome varchar(80) not null,
    codigo varchar(50),
    ativo tinyint not null default 1,
    constraint uq_tipo_denuncia_nome unique (nome),
    constraint uq_tipo_denuncia_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_humor-------

create table tbl_humor (
    id                      tinyint not null auto_increment primary key,
    nome                    varchar(30) not null,
    codigo                  varchar(40),
    categoria_analitica     enum('bem', 'atencao', 'regular', 'alerta'),
    ordem                   tinyint unsigned not null default 0,
    icone_url               varchar(255) not null,
    ativo                   tinyint not null default 1,
    constraint uq_humor_nome unique (nome),
    constraint uq_humor_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_status_tarefa------

create table tbl_status_tarefa (
    id      int not null auto_increment primary key,
    nome    varchar(30) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_status_convite------

create table tbl_status_convite (
    id      int not null auto_increment primary key,
    nome    varchar(20) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_fator_impacto------

create table tbl_fator_impacto (
    id                  int not null auto_increment primary key,
    nome                varchar(60) not null,
    codigo              varchar(60),
    descricao           varchar(255),
    ativo               tinyint not null default 1,
    constraint uq_fator_impacto_nome unique (nome),
    constraint uq_fator_impacto_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_fator_influencia------

create table tbl_fator_influencia (
    id          int not null auto_increment primary key,
    nome        varchar(60) not null,
    codigo      varchar(60),
    permite_descricao tinyint not null default 0,
    ativo       tinyint not null default 1,
    constraint uq_fator_influencia_nome unique (nome),
    constraint uq_fator_influencia_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_categoria_musica------

create table tbl_categoria_musica (
    id      int not null auto_increment primary key,
    nome    varchar(50) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_categoria_peca------

create table tbl_categoria_peca (
    id      int not null auto_increment primary key,
    nome    varchar(50) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tag------

create table tbl_tag (
    id      int not null auto_increment primary key,
    nome    varchar(100) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_dia_semana------

create table tbl_dia_semana (
    id      int not null auto_increment primary key,
    nome    varchar(15) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_motivo_reporte------

create table tbl_motivo_reporte (
    id      int not null auto_increment primary key,
    nome    varchar(100) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_icone_compromisso------

create table tbl_icone_compromisso (
    id          int not null auto_increment primary key,
    icone_url   varchar(255) not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_categoria_rede_apoio------

create table tbl_categoria_rede_apoio (
    id      int not null auto_increment primary key,
    nome    varchar(60) not null,
    codigo  varchar(50),
    ativo   tinyint not null default 1,
    constraint uq_categoria_rede_apoio_nome unique (nome),
    constraint uq_categoria_rede_apoio_codigo unique (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_cidade------

create table tbl_cidade (
    id              int not null auto_increment primary key,
    codigo_ibge     int unsigned not null,
    nome            varchar(100) not null,
    id_estado       int not null,
    constraint uq_cidade_codigo_ibge unique (codigo_ibge),
    constraint fk_cidade_estado
        foreign key (id_estado) references tbl_estado(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 2. LOGIN E CADASTRO
#=======================================================

#--------tbl_usuario------

create table tbl_usuario (
    id                  int not null auto_increment primary key,
    nome                varchar(150) not null,
    email               varchar(254) not null,
    data_de_cadastro    date not null,
    email_verificado_em datetime,
    status_conta        tinyint not null default 1,
    cadastro_completo_em datetime,
    atualizado_em       datetime not null default current_timestamp on update current_timestamp,
    id_tipo_perfil      int not null,

    constraint uq_usuario_email unique (email),
    constraint fk_usuario_tipo_perfil
    foreign key (id_tipo_perfil)
    references tbl_tipo_perfil(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_midia------
-- O arquivo binario fica no Azure Blob; esta tabela guarda somente metadados.
create table tbl_midia (
    id                  bigint unsigned not null auto_increment primary key,
    provedor            varchar(30) not null default 'azure_blob',
    container           varchar(100) not null,
    blob_name           varchar(500) not null,
    nome_original       varchar(255),
    mime_type           varchar(120) not null,
    tamanho_bytes       bigint unsigned not null,
    hash_sha256         char(64),
    finalidade          varchar(50) not null,
    visibilidade        enum('privada', 'autenticada', 'publica') not null default 'privada',
    estado              enum('ativo', 'pendente_exclusao', 'excluido') not null default 'ativo',
    criado_em           datetime not null default current_timestamp,
    criado_por          int,
    constraint uq_midia_container_blob unique (container, blob_name),
    constraint fk_midia_usuario foreign key (criado_por) references tbl_usuario(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_evidencia------
-- O arquivo pode permanecer em URL legado ou usar metadados de tbl_midia.
CREATE TABLE tbl_evidencia (
    id          INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    url_arquivo VARCHAR(255) NULL,
    id_midia    BIGINT UNSIGNED NULL,
    CONSTRAINT fk_evidencia_midia FOREIGN KEY (id_midia) REFERENCES tbl_midia(id),
    CONSTRAINT ck_evidencia_arquivo CHECK (id_midia IS NOT NULL OR url_arquivo IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#--------tbl_credencial------

create table tbl_credencial (
    id                  int not null auto_increment primary key,
    id_usuario          int not null,
    id_tipo_login       int not null,
    senha_hash          varchar(255),
    id_provedor_externo varchar(255),
    criado_em           datetime not null,
    constraint uq_credencial_usuario_tipo_login unique (id_usuario, id_tipo_login),
    constraint uq_credencial_provedor_externo unique (id_tipo_login, id_provedor_externo),

    constraint fk_credencial_usuario
    foreign key (id_usuario)
    references tbl_usuario(id),

    constraint fk_credencial_tipo_login
    foreign key (id_tipo_login)
    references tbl_tipo_login(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_recuperacao_senha------

create table tbl_recuperacao_senha (
    id              int not null auto_increment primary key,
    codigo_hash     varchar(255) not null,
    criado_em       datetime not null,
    expira_em       datetime not null,
    usado_em        datetime,
    finalidade      enum('recuperacao_senha', 'primeiro_acesso', 'verificacao_email') not null default 'recuperacao_senha',
    tentativas      smallint unsigned not null default 0,
    token_hash      char(64),
    consumido_em    datetime,
    canal           varchar(20) not null default 'email',
    id_usuario      int not null,

    constraint fk_usuario_recuperacao_senha
    foreign key (id_usuario)
    references tbl_usuario(id)

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 3. CONQUISTAS E ALUNO
#=======================================================

#--------tbl_conquista------

create table tbl_conquista (
    id                  int not null auto_increment primary key,
    nome                varchar(100) not null,
    descricao           varchar(255),
    icone_url           varchar(255),
    id_tipo_conquista   int not null,

    constraint fk_conquista_tipo_conquista
    foreign key (id_tipo_conquista)
    references tbl_tipo_conquista(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_titulo------

create table tbl_titulo (
    id              int not null auto_increment primary key,
    nome            varchar(100) not null,
    url_icone       varchar(255),
    id_conquista    int not null,

    constraint fk_titulo_conquista
    foreign key (id_conquista)
    references tbl_conquista(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_aluno------

create table tbl_aluno (
    id                      int not null auto_increment primary key,
    foto_de_perfil          varchar(255),
    url_banner              varchar(255),
    apelido                 varchar(50),
    sequencia_atual_login   int not null,
    melhor_sequencia_login  int not null,
    nome_capivara           varchar(50),
    telefone                varchar(15),
    total_de_registros      int not null,
    biografia               varchar(255),
    ultimo_login            date,
    ultimo_acesso_em        datetime,
    id_midia_foto           bigint unsigned,
    id_midia_banner         bigint unsigned,
    id_usuario              int not null,
    id_titulo_atual         int,
    constraint uq_aluno_usuario unique (id_usuario),


    constraint fk_aluno_usuario
    foreign key (id_usuario)
    references tbl_usuario(id),

    constraint fk_aluno_titulo
    foreign key (id_titulo_atual)
    references tbl_titulo(id),

    constraint fk_aluno_midia_foto foreign key (id_midia_foto) references tbl_midia(id),
    constraint fk_aluno_midia_banner foreign key (id_midia_banner) references tbl_midia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_aluno_conquista------

create table tbl_aluno_conquista (
    id                  int not null auto_increment primary key,
    marco_de_progresso  int not null default 0,
    data_conclusao      datetime,
    id_aluno            int not null,
    id_conquista        int not null,

    constraint uq_aluno_conquista unique (id_aluno, id_conquista),

    constraint fk_aluno_conquista_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_aluno_conquista_conquista
    foreign key (id_conquista)
    references tbl_conquista(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 4. INSTITUICAO
#=======================================================

#--------tbl_endereco------

create table tbl_endereco (
    id          int not null auto_increment primary key,
    id_estado   int not null,
    id_cidade   int not null,

    constraint fk_endereco_estado
    foreign key (id_estado)
    references tbl_estado(id),

    constraint fk_endereco_cidade
    foreign key (id_cidade)
    references tbl_cidade(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_instituicao------

create table tbl_instituicao (
    id                  int not null auto_increment primary key,
    nome                varchar(150) not null,
    email               varchar(254),
    telefone            varchar(20),
    descricao           text,
    logo                varchar(255),
    foto_da_unidade     varchar(255),
    site                varchar(255),
    verificada          tinyint not null default 0,
    verificada_em       datetime,
    fuso_horario       varchar(64) not null default 'America/Sao_Paulo',
    id_midia_logo       bigint unsigned,
    id_midia_banner     bigint unsigned,
    id_endereco         int not null,

    constraint fk_instituicao_endereco
    foreign key (id_endereco)
    references tbl_endereco(id),
    constraint fk_instituicao_midia_logo foreign key (id_midia_logo) references tbl_midia(id),
    constraint fk_instituicao_midia_banner foreign key (id_midia_banner) references tbl_midia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#--------tbl_administrador_instituicao------

create table tbl_administrador_instituicao (
    id                      int not null auto_increment primary key,
    id_usuario              int not null,
    id_instituicao          int not null,
    id_cargo                int not null,
    administrador_principal tinyint not null default 0,
    ativo                   tinyint not null default 1,
    criado_em               datetime not null default current_timestamp,

    constraint uq_administrador_instituicao_usuario unique (id_usuario),

    constraint fk_administrador_instituicao_usuario
        foreign key (id_usuario)
        references tbl_usuario(id),

    constraint fk_administrador_instituicao_instituicao
        foreign key (id_instituicao)
        references tbl_instituicao(id),
    constraint fk_administrador_instituicao_cargo
        foreign key (id_cargo) references tbl_cargo(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_instituicao_segmento------

create table tbl_instituicao_segmento (
    id                          int not null auto_increment primary key,
    id_instituicao              int not null,
    id_segmento_educacional     int not null,

    constraint uq_instituicao_segmento unique (id_instituicao, id_segmento_educacional),

    constraint fk_instituicao_segmento_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_instituicao_segmento_segmento
    foreign key (id_segmento_educacional)
    references tbl_segmento_educacional(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_funcionario------

create table tbl_funcionario (
    id              int not null auto_increment primary key,
    id_cargo        int not null,
    id_usuario      int not null,
    url_foto        varchar(255),
    id_midia_foto   bigint unsigned,
    constraint uq_funcionario_usuario unique (id_usuario),


    constraint fk_funcionario_cargo
    foreign key (id_cargo)
    references tbl_cargo(id),

    constraint fk_funcionario_usuario
    foreign key (id_usuario)
    references tbl_usuario(id),
    constraint fk_funcionario_midia_foto foreign key (id_midia_foto) references tbl_midia(id),
    constraint ck_funcionario_foto check (id_midia_foto is not null or url_foto is not null)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_funcionario_instituicao------

create table tbl_funcionario_instituicao (
    id              int not null auto_increment primary key,
    id_instituicao  int not null,
    id_funcionario  int not null,
    id_cargo        int,
    ativo           tinyint not null default 1,
    criado_em       datetime not null default current_timestamp,
    desativado_em   datetime,

    constraint uq_funcionario_instituicao unique (id_instituicao, id_funcionario),
    constraint fk_funcionario_instituicao_cargo foreign key (id_cargo) references tbl_cargo(id),
    constraint fk_funcionario_instituicao_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_funcionario_instituicao_funcionario
    foreign key (id_funcionario)
    references tbl_funcionario(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 5. GERENCIAMENTO INSTITUCIONAL
#=======================================================

#--------tbl_curso------

create table tbl_curso (
    id              int not null auto_increment primary key,
    nome            varchar(100) not null,
    descricao       text,
    ativo           tinyint not null default 1,
    id_tipo_curso   int not null,
    id_instituicao  int not null,
    id_midia_icone BIGINT UNSIGNED NULL,
    constraint uq_curso_nome_instituicao unique (id_instituicao, nome),

    constraint fk_curso_tipo_curso
    foreign key (id_tipo_curso)
    references tbl_tipo_curso(id),

    constraint fk_curso_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),
    CONSTRAINT fk_curso_midia_icone FOREIGN KEY (id_midia_icone) REFERENCES tbl_midia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_materia------

create table tbl_materia (
    id          int not null auto_increment primary key,
    sigla       varchar(10) not null,
    nome        varchar(100) not null,
    descricao       text,
    ativa           tinyint not null default 1,
    id_instituicao  int not null,
    id_midia_icone BIGINT UNSIGNED NULL,
    id_curso        int, -- legado: primeiro curso associado; fonte oficial e tbl_materia_curso

    constraint fk_materia_curso_legado
        foreign key (id_curso) references tbl_curso(id),
    constraint fk_materia_instituicao
        foreign key (id_instituicao) references tbl_instituicao(id),
    CONSTRAINT fk_materia_midia_icone FOREIGN KEY (id_midia_icone) REFERENCES tbl_midia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_turma------

create table tbl_turma (
    id                  int not null auto_increment primary key,
    nome                varchar(50) not null,
    descricao           text,
    ativa               tinyint not null default 1,
    horario_inicio_aulas time not null,
    horario_fim_aulas   time not null,
    id_turno            int,
    id_curso            int not null,
    id_midia_icone BIGINT UNSIGNED NULL,

    constraint uq_turma_id_turno unique (id, id_turno),
    constraint fk_turma_turno foreign key (id_turno) references tbl_turno(id),
    constraint fk_turma_curso
    foreign key (id_curso)
    references tbl_curso(id),
    CONSTRAINT fk_turma_midia_icone FOREIGN KEY (id_midia_icone) REFERENCES tbl_midia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_turma_intervalo------

create table tbl_turma_intervalo (
    id              int not null auto_increment primary key,
    id_intervalo    int,
    id_turma        int not null,
    horario_inicio  time,
    horario_fim     time,
    ordem           smallint unsigned not null default 1,

    constraint fk_turma_intervalo_intervalo
    foreign key (id_intervalo)
    references tbl_intervalo(id),

    constraint fk_turma_intervalo_turma
    foreign key (id_turma)
    references tbl_turma(id),
    constraint uq_turma_intervalo_ordem unique (id_turma, ordem),
    constraint ck_turma_intervalo_horarios check (
        (id_intervalo is not null) or (horario_inicio is not null and horario_fim is not null)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_sala------

create table tbl_sala (
    id              int not null auto_increment primary key,
    nome            varchar(150) not null,
    capacidade      int not null,
    descricao       text,
    url_imagem_icone varchar(255) NULL, -- legado; novas imagens referenciam tbl_midia
    id_midia_icone  bigint unsigned,
    ativa           tinyint not null default 1,
    id_instituicao  int not null,
    id_tipo_sala    int not null,

    constraint fk_sala_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_sala_tipo_sala
    foreign key (id_tipo_sala)
    references tbl_tipo_sala(id),
    constraint fk_sala_midia_icone foreign key (id_midia_icone) references tbl_midia(id),
    constraint ck_sala_capacidade check (capacidade > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 6. ALUNO X INSTITUICAO
#=======================================================

#--------tbl_materia_turma------

create table tbl_materia_turma (
    id              int not null auto_increment primary key,
    id_materia      int not null,
    id_turma        int not null,
    horario_inicio  time not null,
    horario_fim     time not null,
    id_sala         int not null,
    ativo           tinyint not null default 1,

    constraint fk_materia_turma_materia
    foreign key (id_materia)
    references tbl_materia(id),

    constraint fk_materia_turma_turma
    foreign key (id_turma)
    references tbl_turma(id),

    constraint fk_materia_turma_sala
    foreign key (id_sala)
    references tbl_sala(id),
    constraint ck_materia_turma_horario check (horario_fim > horario_inicio)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#--------tbl_aula_ocorrencia------
-- Ocorrencia concreta de uma aula em uma data; id_materia_turma continua sendo a regra semanal.
CREATE TABLE tbl_aula_ocorrencia (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_materia_turma INT NOT NULL,
    data_aula DATE NOT NULL,
    horario_inicio TIME NOT NULL,
    horario_fim TIME NOT NULL,
    id_sala INT,
    status ENUM('prevista', 'realizada', 'cancelada', 'reposta') NOT NULL DEFAULT 'prevista',
    criada_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizada_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT uq_aula_ocorrencia_grade_data UNIQUE (id_materia_turma, data_aula),
    CONSTRAINT fk_aula_ocorrencia_grade FOREIGN KEY (id_materia_turma) REFERENCES tbl_materia_turma(id),
    CONSTRAINT fk_aula_ocorrencia_sala FOREIGN KEY (id_sala) REFERENCES tbl_sala(id),
    CONSTRAINT ck_aula_ocorrencia_horario CHECK (horario_fim > horario_inicio)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_dia_materia------

create table tbl_dia_materia (
    id                  int not null auto_increment primary key,
    id_dia_semana       int not null,
    id_materia_turma    int not null,

    constraint fk_dia_materia_dia_semana
    foreign key (id_dia_semana)
    references tbl_dia_semana(id),

    constraint uq_dia_materia unique (id_dia_semana, id_materia_turma),
    constraint fk_dia_materia_materia_turma
    foreign key (id_materia_turma)
    references tbl_materia_turma(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_convite------

create table tbl_convite (
    id                  int not null auto_increment primary key,
    codigo              varchar(20) not null unique,
    data_de_geracao     datetime not null,
    data_de_utilizacao  datetime,
    data_de_expiracao   datetime not null,
    id_instituicao      int not null,
    id_status            int not null,

    constraint fk_convite_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_convite_status_convite
    foreign key (id_status)
    references tbl_status_convite(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_matricula------

create table tbl_matricula (
    id              int not null auto_increment primary key,
    data_de_entrada date not null,
    ativa            tinyint not null default 1,
    id_aluno        int not null,
    id_turma        int not null,
    id_turno        int not null,
    id_instituicao  int not null,
    nivel           int not null default 1,
    xp_atual        bigint not null default 0,
    data_de_saida   datetime,
    id_convite      int,

    constraint fk_matricula_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_matricula_turma
    foreign key (id_turma)
    references tbl_turma(id),

    constraint fk_matricula_turno
    foreign key (id_turno)
    references tbl_turno(id),

    constraint fk_matricula_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),
    constraint fk_matricula_convite foreign key (id_convite) references tbl_convite(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_materia_aluno------

create table tbl_materia_aluno (
    id          int not null auto_increment primary key,
    id_materia  int not null,
    id_aluno    int not null,

    constraint uq_materia_aluno unique (id_materia, id_aluno),

    constraint fk_materia_aluno_materia
    foreign key (id_materia)
    references tbl_materia(id),

    constraint fk_materia_aluno_aluno
    foreign key (id_aluno)
    references tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_foto------

create table tbl_foto (
    id          int not null auto_increment primary key,
    url_foto    varchar(255), -- legado
    id_midia    bigint unsigned,
    constraint fk_foto_midia foreign key (id_midia) references tbl_midia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_avaliacao_materia------

create table tbl_avaliacao_materia (
    id                  int not null auto_increment primary key,
    data_avaliacao      date not null,
    descricao           text,
    id_materia_aluno    int not null,
    id_humor            tinyint not null,
    foto_url            varchar(255), -- legado; novas midias usam tbl_midia
    imagem_url          varchar(255), -- legado
    audio_url           varchar(255),
    data_aula           date,
    data_hora_registro  datetime not null default current_timestamp,
    anonima             tinyint not null default 1,
    nivel_estresse      tinyint unsigned,
    chave_idempotencia  varchar(100),
    id_matricula        int,
    id_materia_turma int,
    id_aula_ocorrencia bigint unsigned,
    id_midia_audio bigint unsigned,
    marca_pagina        tinyint not null default 0,
    cor_marca_pagina    varchar(30),
    atualizado_em       datetime not null default current_timestamp on update current_timestamp,

    constraint fk_avaliacao_materia_materia_aluno
    foreign key (id_materia_aluno)
    references tbl_materia_aluno(id),

    constraint fk_avaliacao_materia_humor
    foreign key (id_humor)
    references tbl_humor(id),
    constraint fk_avaliacao_materia_matricula foreign key (id_matricula) references tbl_matricula(id),
    constraint fk_avaliacao_materia_grade foreign key (id_materia_turma) references tbl_materia_turma(id),
    constraint fk_avaliacao_materia_audio foreign key (id_midia_audio) references tbl_midia(id),
    constraint fk_avaliacao_materia_ocorrencia foreign key (id_aula_ocorrencia) references tbl_aula_ocorrencia(id),
    constraint uq_avaliacao_aula_matricula unique (id_matricula, id_materia_turma, data_aula),
    constraint ck_avaliacao_nivel_estresse check (nivel_estresse is null or nivel_estresse between 0 and 10)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_foto_avaliacao------

create table tbl_foto_avaliacao (
    id                  int not null auto_increment primary key,
    id_avaliacao_materia int not null,
    id_foto             int not null,

    constraint fk_foto_avaliacao_avaliacao_materia
    foreign key (id_avaliacao_materia)
    references tbl_avaliacao_materia(id),

    constraint fk_foto_avaliacao_foto
    foreign key (id_foto)
    references tbl_foto(id),
    constraint uq_foto_avaliacao unique (id_avaliacao_materia, id_foto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_avaliacao_fator_impacto------

create table tbl_avaliacao_fator_impacto (
    id                  int not null auto_increment primary key,
    id_avaliacao_materia int not null,
    id_fator_impacto    int not null,

    constraint fk_avaliacao_fator_impacto_avaliacao_materia
    foreign key (id_avaliacao_materia)
    references tbl_avaliacao_materia(id),

    constraint fk_avaliacao_fator_impacto_fator_impacto
    foreign key (id_fator_impacto)
    references tbl_fator_impacto(id),
    constraint uq_avaliacao_materia_fator_impacto unique (id_avaliacao_materia, id_fator_impacto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_avaliacao------

create table tbl_avaliacao (
    id                  int not null auto_increment primary key,
    id_avaliacao_materia int not null,
    id_fator_influencia int not null,

    constraint fk_avaliacao_avaliacao_materia
    foreign key (id_avaliacao_materia)
    references tbl_avaliacao_materia(id),

    constraint fk_avaliacao_fator_influencia
    foreign key (id_fator_influencia)
    references tbl_fator_influencia(id),
    constraint uq_avaliacao_materia_fator_influencia unique (id_avaliacao_materia, id_fator_influencia)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tarefa_diaria------

create table tbl_tarefa_diaria (
    id              int not null auto_increment primary key,
    nome            varchar(100) not null,
    xp_recompensa   int not null,
    id_instituicao  int not null,

    constraint fk_tarefa_diaria_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_matricula_tarefa------

create table tbl_matricula_tarefa (
    id                  int not null auto_increment primary key,
    data_conclusao      datetime not null,
    data_referencia     date not null,
    id_tarefa_diaria    int not null,
    id_matricula        int not null,

    constraint uq_matricula_tarefa_dia
    unique (id_matricula, id_tarefa_diaria, data_referencia),

    constraint fk_matricula_tarefa_tarefa_diaria
    foreign key (id_tarefa_diaria)
    references tbl_tarefa_diaria(id),

    constraint fk_matricula_tarefa_matricula
    foreign key (id_matricula)
    references tbl_matricula(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 7. CALENDARIO INTELIGENTE
#=======================================================

#--------tbl_compromisso------

CREATE TABLE tbl_compromisso (
    id              INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    titulo          VARCHAR(100) NOT NULL,
    data_e_hora     DATETIME NOT NULL,
    descricao       TEXT,
    expectativa     TEXT,
    experiencia     TEXT,
    concluido_em    DATETIME,
    id_aluno        INT NOT NULL,
    icone_url       VARCHAR(500),
    id_humor_antes  TINYINT,
    id_humor_depois TINYINT,

    CONSTRAINT fk_compromisso_aluno
        FOREIGN KEY (id_aluno)
        REFERENCES tbl_aluno(id),

    CONSTRAINT fk_compromisso_humor_antes
        FOREIGN KEY (id_humor_antes)
        REFERENCES tbl_humor(id),

    CONSTRAINT fk_compromisso_humor_depois
        FOREIGN KEY (id_humor_depois)
        REFERENCES tbl_humor(id)

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_etapa_tarefa------

create table tbl_etapa_tarefa (
    id              int not null auto_increment primary key,
    concluida       tinyint not null default 0,
    data_conclusao  datetime,
    id_compromisso  int not null,

    constraint fk_etapa_tarefa_compromisso
    foreign key (id_compromisso)
    references tbl_compromisso(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 8. POMODORO
#=======================================================

#--------tbl_tarefa------

create table tbl_tarefa (
    id                  int not null auto_increment primary key,
    nome                varchar(100) not null,
    ciclos_totais       int not null,
    ciclos_concluidos   int not null default 0,
    id_aluno            int not null,
    id_status_tarefa    int not null,

    constraint fk_tarefa_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_tarefa_status_tarefa
    foreign key (id_status_tarefa)
    references tbl_status_tarefa(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_pomodoro------

create table tbl_pomodoro (
    id              int not null auto_increment primary key,
    tempo_de_estudo int not null,
    pausa_curta     int not null,
    pausa_longa     int not null,
    ciclos_totais   int not null
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_pomodoro_tarefa------

create table tbl_pomodoro_tarefa (
    id          int not null auto_increment primary key,
    id_pomodoro int not null,
    id_tarefa   int not null,

    constraint fk_pomodoro_tarefa_pomodoro
    foreign key (id_pomodoro)
    references tbl_pomodoro(id),

    constraint fk_pomodoro_tarefa_tarefa
    foreign key (id_tarefa)
    references tbl_tarefa(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 9. DIARIO
#=======================================================

#--------tbl_diario------

create table tbl_diario (
    id                  int not null auto_increment primary key,
    data_hora_registro  datetime not null,
    relato_do_dia       text,
    audio_url           varchar(255), -- legado
    id_midia_audio      bigint unsigned,
    id_aluno            int not null,
    id_humor            tinyint not null,
    marca_pagina        TINYINT NOT NULL DEFAULT 0,
    nome_marca_pagina   VARCHAR(80) NULL,
    cor_marca_pagina    VARCHAR(30) NULL,
    id_instituicao      INT NULL,

    constraint fk_diario_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_diario_humor
    foreign key (id_humor)
    references tbl_humor(id),
    CONSTRAINT fk_diario_midia_audio FOREIGN KEY (id_midia_audio) REFERENCES tbl_midia(id),
    CONSTRAINT fk_diario_instituicao FOREIGN KEY (id_instituicao) REFERENCES tbl_instituicao(id),
    CONSTRAINT ck_diario_marca_pagina CHECK (
        (marca_pagina = 0 AND nome_marca_pagina IS NULL AND cor_marca_pagina IS NULL)
        OR
        (marca_pagina = 1
            AND nome_marca_pagina IS NOT NULL
            AND CHAR_LENGTH(TRIM(nome_marca_pagina)) > 0
            AND cor_marca_pagina IN ('verde', 'lavanda', 'terra-cota', 'lago', 'ambar', 'rosa'))
    ),
    INDEX idx_diario_instituicao_data (id_instituicao, data_hora_registro)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_foto_diario------

create table tbl_foto_diario (
    id          int not null auto_increment primary key,
    id_foto     int not null,
    id_diario   int not null,

    constraint fk_foto_diario_foto
    foreign key (id_foto)
    references tbl_foto(id),

    constraint fk_foto_diario_diario
    foreign key (id_diario)
    references tbl_diario(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_diario_fator_impacto------

create table tbl_diario_fator_impacto (
    id                  int not null auto_increment primary key,
    id_diario           int not null,
    id_fator_impacto    int not null,

    constraint fk_diario_fator_impacto_diario
    foreign key (id_diario)
    references tbl_diario(id),

    constraint fk_diario_fator_impacto_fator_impacto
    foreign key (id_fator_impacto)
    references tbl_fator_impacto(id),
    constraint uq_diario_fator_impacto unique (id_diario, id_fator_impacto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 10. MUSICA
#=======================================================

#--------tbl_musica------

create table tbl_musica (
    id                  int not null auto_increment primary key,
    provedor            varchar(30) not null default 'jamendo',
    id_jamendo          BIGINT UNSIGNED NULL,
    capa                varchar(255),
    id_midia_capa       bigint unsigned,
    titulo              varchar(150) not null,
    artista             varchar(150),
    album               varchar(150) NULL,
    referencia_audio    varchar(255) not null,
    duracao_segundos    INT UNSIGNED NOT NULL DEFAULT 0,
    url_pagina_original VARCHAR(255) NULL,
    licenca_url         VARCHAR(255) NULL,
    licencas            JSON NULL,
    download_permitido  TINYINT NOT NULL DEFAULT 0,
    id_categoria_musica int not null,
    id_aluno            int, -- legado; o catalogo e compartilhado entre estudantes
    atualizado_em       datetime not null default current_timestamp on update current_timestamp,
    constraint uq_musica_aluno_jamendo unique (id_aluno, id_jamendo),
    constraint uq_musica_provedor_externo unique (provedor, id_jamendo),

    constraint fk_musica_categoria_musica
    foreign key (id_categoria_musica)
    references tbl_categoria_musica(id),

    constraint fk_musica_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),
    constraint fk_musica_midia_capa foreign key (id_midia_capa) references tbl_midia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_aluno_musica_favorita------

create table tbl_aluno_musica_favorita (
    id          int not null auto_increment primary key,
    id_musica   int not null,
    id_aluno    int not null,
    id_categoria_musica int,
    criado_em   datetime not null default current_timestamp,

    constraint uq_aluno_musica_favorita unique (id_musica, id_aluno),

    constraint fk_aluno_musica_favorita_musica
    foreign key (id_musica)
    references tbl_musica(id),

    constraint fk_aluno_musica_favorita_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),
    constraint fk_favorita_categoria_musica foreign key (id_categoria_musica) references tbl_categoria_musica(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 11. ANOTACOES
#=======================================================

#--------tbl_categoria_anotacao------

create table tbl_categoria_anotacao (
    id              int not null auto_increment primary key,
    nome            varchar(50) not null,
    descricao       varchar(140),
    url_foto_capa   varchar(255)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_anotacao------

create table tbl_anotacao (
    id                      int not null auto_increment primary key,
    titulo                  varchar(100) not null,
    url_foto_capa           varchar(255),
    texto_conteudo          text,
    ultima_atualizacao      datetime not null,
    id_aluno                int not null,
    id_categoria_anotacao   int not null,

    constraint fk_anotacao_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_anotacao_categoria_anotacao
    foreign key (id_categoria_anotacao)
    references tbl_categoria_anotacao(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 12. EXERCICIOS DE RELAXAMENTO
#=======================================================

#--------tbl_exercicio------

create table tbl_exercicio (
    id                  int not null auto_increment primary key,
    nome                varchar(100) not null,
    descricao           text,
    icone_url           varchar(255),
    duracao_minutos     int,
    url_imagem_fundo    varchar(255)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_etapa------

create table tbl_etapa (
    id              int not null auto_increment primary key,
    ordem           int not null,
    titulo          varchar(60) not null,
    instrucao       text not null,
    dica            varchar(60),
    midia_url       varchar(255),
    id_exercicio    int not null,

    constraint uq_etapa_exercicio_ordem unique (id_exercicio, ordem),

    constraint fk_etapa_exercicio
    foreign key (id_exercicio)
    references tbl_exercicio(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_aluno_exercicio------

create table tbl_aluno_exercicio (
    id              int not null auto_increment primary key,
    data_hora       datetime not null,
    chave_idempotencia VARCHAR(100) NULL,
    id_exercicio    int not null,
    id_aluno        int not null,
    constraint uq_aluno_exercicio_idempotencia unique (id_aluno, chave_idempotencia),


    constraint fk_aluno_exercicio_exercicio
    foreign key (id_exercicio)
    references tbl_exercicio(id),

    constraint fk_aluno_exercicio_aluno
    foreign key (id_aluno)
    references tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 13. CAPIVARA (SKINS, PECAS E ROUPAS)
#=======================================================

#--------tbl_conjunto_capivara------

create table tbl_conjunto_capivara (
    id              int not null auto_increment primary key,
    nome            varchar(100) not null,
    imagem_url      varchar(255),
    id_conquista    int,

    constraint fk_conjunto_capivara_conquista
    foreign key (id_conquista)
    references tbl_conquista(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_peca_capivara------

create table tbl_peca_capivara (
    id                      int not null auto_increment primary key,
    nome                    varchar(100) not null,
    imagem_url              varchar(255),
    id_conjunto_capivara    int,
    id_categoria_peca       int not null,

    constraint fk_peca_capivara_conjunto_capivara
    foreign key (id_conjunto_capivara)
    references tbl_conjunto_capivara(id),

    constraint fk_peca_capivara_categoria_peca
    foreign key (id_categoria_peca)
    references tbl_categoria_peca(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_aluno_peca_equipada------

create table tbl_aluno_peca_equipada (
    id                  int not null auto_increment primary key,
    id_aluno            int not null,
    id_peca_capivara    int not null,
    id_categoria_peca   int not null,

    constraint uq_aluno_peca_equipada_categoria unique (id_aluno, id_categoria_peca),

    constraint fk_aluno_peca_equipada_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_aluno_peca_equipada_peca_capivara
    foreign key (id_peca_capivara)
    references tbl_peca_capivara(id),

    constraint fk_aluno_peca_equipada_categoria_peca
    foreign key (id_categoria_peca)
    references tbl_categoria_peca(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 14. CHATBOT
#=======================================================

#--------tbl_conversa_chatbot------

create table tbl_conversa_chatbot (
    id                  int not null auto_increment primary key,
    data_inicio         datetime not null,
    titulo              varchar(160),
    modo_selecionado    varchar(40),
    status_conversa     enum('aberta', 'encerrada', 'excluida') not null default 'aberta',
    bloqueada           tinyint not null default 0,
    bloqueada_em        datetime,
    motivo_bloqueio     varchar(120),
    provedor_ia         varchar(60),
    modelo_ia           varchar(100),
    atualizado_em       datetime not null default current_timestamp on update current_timestamp,
    id_aluno            int not null,

    constraint fk_conversa_chatbot_aluno
    foreign key (id_aluno)
    references tbl_aluno(id)
    INDEX ix_conversa_chatbot_aluno_status_data (id_aluno, status_conversa, atualizado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_mensagem_chatbot------

create table tbl_mensagem_chatbot (
    id                  int not null auto_increment primary key,
    texto               text not null,
    data_hora           datetime not null,
    enviada_pelo_aluno  tinyint not null, -- legado
    remetente_tipo      enum('estudante', 'assistente', 'sistema') not null default 'estudante',
    moderada            tinyint not null default 0,
    codigo_moderacao    varchar(80),
    id_conversa_chatbot int not null,

    constraint fk_mensagem_chatbot_conversa_chatbot
    foreign key (id_conversa_chatbot)
    references tbl_conversa_chatbot(id)
    INDEX ix_mensagem_chatbot_conversa_data (id_conversa_chatbot, data_hora, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_preview_conversa------

create table tbl_preview_conversa (
    id          int not null auto_increment primary key,
    titulo      varchar(45),
    texto_base  text,
    icone_url   varchar(255),
    descricao   varchar(100)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 15. EVENTOS E COMUNICADOS
#=======================================================

#--------tbl_evento------

create table tbl_evento (
    id              int not null auto_increment primary key,
    nome            varchar(150) not null,
    descricao       text not null,
    observacoes     text,
    custo           decimal(8,2) not null default 0,
    data_evento     date not null,
    horario_inicio  time not null,
    horario_fim     time not null,
    local_do_evento varchar(150),
    recorrencia     varchar(20) not null default 'nao_se_repete',
    url_imagem      varchar(255), -- legado; preferir id_midia_imagem
    status          enum('rascunho', 'publicado', 'cancelado', 'concluido') not null default 'publicado',
    publicado_em    datetime,
    criado_em       datetime not null default current_timestamp,
    id_usuario_autor int,
    id_midia_imagem bigint unsigned,
    id_instituicao  int not null,
    id_sala         int,
    id_tipo_evento  int not null,

    constraint fk_evento_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_evento_sala
    foreign key (id_sala)
    references tbl_sala(id),

    constraint fk_evento_tipo_evento
    foreign key (id_tipo_evento)
    references tbl_tipo_evento(id),
    constraint fk_evento_usuario_autor foreign key (id_usuario_autor) references tbl_usuario(id),
    constraint fk_evento_midia_imagem foreign key (id_midia_imagem) references tbl_midia(id),
    constraint ck_evento_horario check (horario_fim > horario_inicio),
    constraint ck_evento_imagem check (id_midia_imagem is not null or url_imagem is not null)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tag_evento------

create table tbl_tag_evento (
    id          int not null auto_increment primary key,
    id_evento   int not null,
    id_tag      int not null,

    constraint fk_tag_evento_evento
    foreign key (id_evento)
    references tbl_evento(id),

    constraint fk_tag_evento_tag
    foreign key (id_tag)
    references tbl_tag(id),
    CONSTRAINT uq_tag_evento UNIQUE (id_evento, id_tag)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_tipo_comunicado------

CREATE TABLE tbl_tipo_comunicado (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    nome VARCHAR(60) NOT NULL,
    codigo VARCHAR(40) NOT NULL,
    ativo TINYINT NOT NULL DEFAULT 1,
    CONSTRAINT uq_tipo_comunicado_nome UNIQUE (nome),
    CONSTRAINT uq_tipo_comunicado_codigo UNIQUE (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#--------tbl_comunicado------

create table tbl_comunicado (
    id                          int not null auto_increment primary key,
    nome                        varchar(150), -- legado / nome operacional
    titulo                      varchar(150) not null,
    subtitulo                   varchar(255),
    descricao                   text not null, -- resumo/descricao curta
    observacoes                 text,
    url_banner                  varchar(255), -- legado
    tipo                        varchar(30) not null default 'Avisos', -- compatibilidade API V2.4
    id_tipo_comunicado          int not null,
    data_comunicado             date not null,
    horario_inicio              time not null,
    horario_fim                 time not null,
    recorrencia                 varchar(20) not null default 'nao_se_repete',
    url_imagem                  varchar(255), -- legado
    id_midia_imagem             bigint unsigned,
    conteudo                    longtext not null,
    status                      enum('rascunho', 'publicado', 'arquivado', 'cancelado') not null default 'publicado',
    publicado_em                datetime,
    criado_em                   datetime not null default current_timestamp,
    permitir_perguntas_anonimas tinyint not null default 0,
    id_instituicao              int not null,
    id_evento                   int,
    id_usuario_autor            int,
    id_funcionario              int,

    constraint fk_comunicado_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_comunicado_evento
    foreign key (id_evento)
    references tbl_evento(id),

    constraint fk_comunicado_funcionario
    foreign key (id_funcionario)
    references tbl_funcionario(id),
    constraint fk_comunicado_usuario_autor foreign key (id_usuario_autor) references tbl_usuario(id),
    constraint fk_comunicado_tipo foreign key (id_tipo_comunicado) references tbl_tipo_comunicado(id),
    constraint fk_comunicado_midia_imagem foreign key (id_midia_imagem) references tbl_midia(id),
    constraint uq_comunicado_evento unique (id_evento),
    constraint ck_comunicado_horario check (horario_fim > horario_inicio),
    constraint ck_comunicado_imagem check (id_midia_imagem is not null or url_imagem is not null or url_banner is not null)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_comentario------

create table tbl_comentario (
    id                  int not null auto_increment primary key,
    texto               varchar(1000) not null,
    data_hora           datetime not null,
    tipo_interacao      enum('COMENTARIO', 'PERGUNTA') not null default 'COMENTARIO',
    anonimo             tinyint not null default 0,
    status              enum('enviada', 'respondida', 'arquivada', 'removida') not null default 'enviada',
    editado_em          datetime,
    removido_em         datetime,
    id_usuario          int not null,
    id_comunicado       int not null,
    id_comentario_pai   int,

    constraint ck_comentario_anonimo_pergunta
        check (anonimo = 0 or tipo_interacao = 'PERGUNTA'),
    constraint fk_comentario_usuario
    foreign key (id_usuario)
    references tbl_usuario(id),

    constraint fk_comentario_comunicado
    foreign key (id_comunicado)
    references tbl_comunicado(id),

    constraint fk_comentario_comentario_pai
    foreign key (id_comentario_pai)
    references tbl_comentario(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_comentario_favorito------

create table tbl_comentario_favorito (
    id              int not null auto_increment primary key,
    id_comentario   int not null,
    id_aluno        int not null,

    constraint uq_comentario_favorito unique (id_comentario, id_aluno),

    constraint fk_comentario_favorito_comentario
    foreign key (id_comentario)
    references tbl_comentario(id),

    constraint fk_comentario_favorito_aluno
    foreign key (id_aluno)
    references tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_comunicado_curtida------

create table tbl_comunicado_curtida (
    id              int not null auto_increment primary key,
    id_comunicado   int not null,
    id_aluno        int not null,
    data_hora       datetime not null default current_timestamp,

    constraint uq_comunicado_curtida_aluno unique (id_comunicado, id_aluno),
    constraint fk_comunicado_curtida_comunicado
        foreign key (id_comunicado) references tbl_comunicado(id),
    constraint fk_comunicado_curtida_aluno
        foreign key (id_aluno) references tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_reporte_comentario------

create table tbl_reporte_comentario (
    id                  int not null auto_increment primary key,
    data_hora           datetime not null,
    id_comentario       int not null,
    id_aluno            int not null,
    id_motivo_reporte   int not null,

    constraint uq_reporte_comentario unique (id_comentario, id_aluno),

    constraint fk_reporte_comentario_comentario
    foreign key (id_comentario)
    references tbl_comentario(id),

    constraint fk_reporte_comentario_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_reporte_comentario_motivo_reporte
    foreign key (id_motivo_reporte)
    references tbl_motivo_reporte(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 16. REDES DE APOIO
#=======================================================

#--------tbl_rede_de_apoio------
create table tbl_rede_de_apoio (
    id                      int not null auto_increment primary key,
    nome                    varchar(150) not null,
    descricao               text not null,
    telefone                varchar(20) not null,
    email                   varchar(254),
    latitude                decimal(8,6),
    longitude               decimal(9,6),
    osm_tipo                varchar(10),
    osm_id                  bigint unsigned,
    fonte_dados             varchar(30) not null default 'manual',
    url_site_ou_rede_social varchar(255),
    whatsapp_numero        varchar(20),
    especialidade          varchar(150),
    verificada             tinyint not null default 0,
    verificada_em          datetime,
    id_midia_thumb         bigint unsigned,
    id_midia_banner        bigint unsigned,
    endereco                varchar(256) not null,
    cep                     varchar(9) not null,
    id_categoria_rede_apoio int not null,

    constraint uq_rede_apoio_osm unique (osm_tipo, osm_id),
    constraint fk_rede_de_apoio_categoria_rede_apoio
    foreign key (id_categoria_rede_apoio)
    references tbl_categoria_rede_apoio(id),
    constraint fk_rede_apoio_midia_thumb foreign key (id_midia_thumb) references tbl_midia(id),
    constraint fk_rede_apoio_midia_banner foreign key (id_midia_banner) references tbl_midia(id),
    constraint ck_rede_apoio_coordenadas check (
        (latitude is null and longitude is null) or (latitude is not null and longitude is not null)
    ),
    constraint ck_rede_apoio_osm check (
        (osm_tipo is null and osm_id is null) or (osm_tipo is not null and osm_id is not null)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_instituicao_rede_apoio------

create table tbl_instituicao_rede_apoio (
    id              int not null auto_increment primary key,
    id_instituicao  int not null,
    id_rede_de_apoio int not null,

    ativa           tinyint not null default 1,
    criado_em       datetime not null default current_timestamp,
    criado_por      int,
    constraint uq_instituicao_rede_apoio unique (id_instituicao, id_rede_de_apoio),
    constraint fk_instituicao_rede_apoio_criador foreign key (criado_por) references tbl_usuario(id),
    constraint fk_instituicao_rede_apoio_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_instituicao_rede_apoio_rede_de_apoio
    foreign key (id_rede_de_apoio)
    references tbl_rede_de_apoio(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#=======================================================
# 17. DENUNCIAR BULLYING
#=======================================================

#--------tbl_status_denuncia------

CREATE TABLE tbl_status_denuncia (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    codigo VARCHAR(40) NOT NULL,
    nome VARCHAR(80) NOT NULL,
    ordem TINYINT UNSIGNED NOT NULL,
    terminal TINYINT NOT NULL DEFAULT 0,
    ativo TINYINT NOT NULL DEFAULT 1,
    CONSTRAINT uq_status_denuncia_codigo UNIQUE (codigo),
    CONSTRAINT uq_status_denuncia_ordem UNIQUE (ordem)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#--------tbl_local_instituicao------

CREATE TABLE tbl_local_instituicao (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_instituicao INT NOT NULL,
    nome VARCHAR(100) NOT NULL,
    descricao VARCHAR(255),
    ativo TINYINT NOT NULL DEFAULT 1,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_local_instituicao_nome UNIQUE (id_instituicao, nome),
    CONSTRAINT fk_local_instituicao_instituicao FOREIGN KEY (id_instituicao) REFERENCES tbl_instituicao(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#--------tbl_denuncia------

create table tbl_denuncia (
    id                      int not null auto_increment primary key,
    protocolo               varchar(24),
    descricao_do_relato     text not null,
    data_hora               datetime not null default current_timestamp, -- recebimento
    data_ocorrencia         date,
    horario_aproximado      time,
    local                   varchar(100), -- legado / texto complementar
    anonima                 tinyint not null default 1,
    identificada_em         datetime,
    id_usuario_identificacao int,
    id_local_instituicao int,
    id_status_denuncia int,
    id_instituicao int not null,
    id_aluno                int not null,
    id_tipo_denuncia        int, -- legado; fonte oficial: tbl_denuncia_tipo
    id_tipo_envolvido       int, -- legado; fonte oficial: tbl_denuncia_envolvido,

    constraint fk_denuncia_instituicao
    foreign key (id_instituicao)
    references tbl_instituicao(id),

    constraint fk_denuncia_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),

    constraint fk_denuncia_tipo_denuncia_legado
    foreign key (id_tipo_denuncia)
    references tbl_tipo_denuncia(id),

    constraint fk_denuncia_tipo_envolvido
    foreign key (id_tipo_envolvido)
    references tbl_tipo_envolvido(id),
    constraint uq_denuncia_protocolo unique (protocolo),
    constraint fk_denuncia_usuario_identificacao foreign key (id_usuario_identificacao) references tbl_usuario(id),
    constraint fk_denuncia_local_instituicao foreign key (id_local_instituicao) references tbl_local_instituicao(id),
    constraint fk_denuncia_status_atual foreign key (id_status_denuncia) references tbl_status_denuncia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_local_ocorrencia------

create table tbl_local_ocorrencia (
    id              int not null auto_increment primary key,
    nome            varchar(45) not null,
    id_denuncia     int not null,

    constraint fk_local_ocorrencia_denuncia
    foreign key (id_denuncia)
    references tbl_denuncia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_denuncia_evidencia------

create table tbl_denuncia_evidencia (
    id              int not null auto_increment primary key,
    id_denuncia     int not null,
    id_evidencia    int not null,

    constraint fk_denuncia_evidencia_denuncia
    foreign key (id_denuncia)
    references tbl_denuncia(id),

    constraint fk_denuncia_evidencia_evidencia
    foreign key (id_evidencia)
    references tbl_evidencia(id),
    CONSTRAINT uq_denuncia_evidencia UNIQUE (id_denuncia, id_evidencia)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_historico_status_denuncia------

create table tbl_historico_status_denuncia (
    id                  int not null auto_increment primary key,
    data_hora           datetime not null default current_timestamp,
    id_denuncia         int not null,
    nome                varchar(60) not null, -- compatibilidade
    codigo varchar(40),
    id_status_denuncia int,
    observacao varchar(500),
    id_usuario_responsavel int,

    constraint fk_historico_status_denuncia_denuncia
    foreign key (id_denuncia)
    references tbl_denuncia(id),
    constraint fk_historico_denuncia_usuario foreign key (id_usuario_responsavel) references tbl_usuario(id),
    constraint fk_historico_denuncia_status foreign key (id_status_denuncia) references tbl_status_denuncia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_chat_anonimo------

create table tbl_chat_anonimo (
    id                  int not null auto_increment primary key,
    data_de_abertura    datetime not null default current_timestamp,
    ultima_atualizacao  datetime not null default current_timestamp,
    encerrado_em        datetime,
    status_sala         enum('aberta', 'encerrada') not null default 'aberta',
    id_denuncia         int not null unique,
    id_historico_status int,

    constraint fk_chat_anonimo_denuncia
    foreign key (id_denuncia)
    references tbl_denuncia(id),

    constraint fk_chat_anonimo_historico_status
    foreign key (id_historico_status)
    references tbl_historico_status_denuncia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_mensagem_chat------

create table tbl_mensagem_chat (
    id                          int not null auto_increment primary key,
    texto                       varchar(1000) not null,
    data_hora                   datetime not null default current_timestamp,
    enviada_pela_instituicao   tinyint not null, -- legado
    remetente_tipo              enum('estudante', 'instituicao') NULL,
    id_usuario_remetente        int,
    id_chat_anonimo             int not null,
    id_funcionario_remetente    int, -- legado; manter ate migracao dos DAOs
    client_message_id           varchar(100),
    entregue_em                 datetime,
    lida_em                     datetime,
    id_usuario_leitor           int,
    editada_em                  datetime,

    constraint fk_mensagem_chat_chat_anonimo
        foreign key (id_chat_anonimo) references tbl_chat_anonimo(id),
    constraint fk_mensagem_chat_funcionario
        foreign key (id_funcionario_remetente) references tbl_funcionario(id),
    constraint fk_mensagem_chat_usuario foreign key (id_usuario_remetente) references tbl_usuario(id),
    constraint fk_mensagem_chat_leitor foreign key (id_usuario_leitor) references tbl_usuario(id),
    constraint uq_mensagem_chat_idempotencia unique (id_chat_anonimo, client_message_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


#=======================================================
# 18. NOTIFICACOES E PREFERENCIAS
#=======================================================

#--------tbl_notificacao------

create table tbl_notificacao (
    id              int not null auto_increment primary key,
    titulo          varchar(150) not null,
    mensagem        varchar(255) not null,
    imagem_url      varchar(255), -- legado; preferir id_midia
    id_midia        bigint unsigned,
    lida            tinyint not null default 0,
    lida_em         datetime,
    data_hora       datetime not null default current_timestamp,
    tipo            varchar(50),
    referencia_tipo varchar(50),
    referencia_id   bigint unsigned,
    id_instituicao  int,
    id_usuario      int,
    id_comunicado   int,
    id_aluno        int,

    constraint fk_notificacao_comunicado
    foreign key (id_comunicado)
    references tbl_comunicado(id),

    constraint fk_notificacao_aluno
    foreign key (id_aluno)
    references tbl_aluno(id),
    constraint fk_notificacao_usuario foreign key (id_usuario) references tbl_usuario(id),
    constraint fk_notificacao_instituicao foreign key (id_instituicao) references tbl_instituicao(id),
    constraint fk_notificacao_midia foreign key (id_midia) references tbl_midia(id),
    constraint ck_notificacao_destinatario check (id_usuario is not null or id_aluno is not null)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

#--------tbl_preferencia_aluno------

create table tbl_preferencia_aluno (
    id                      int not null auto_increment primary key,
    receber_notificacoes    tinyint not null default 1,
    som_notificacao         tinyint not null default 1,
    notif_conquistas        tinyint not null default 1,
    notif_titulos           tinyint not null default 1,
    notif_skins             tinyint not null default 1,
    notif_tarefas           tinyint not null default 1,
    notif_avaliacao_dia     tinyint not null default 1,
    notif_exercicios        tinyint not null default 1,
    notif_pomodoro          tinyint not null default 1,
    notif_comunicados       tinyint not null default 1,
    notif_eventos           tinyint not null default 1,
    horario_silencio_ativo  tinyint not null default 0,
    horario_silencio_inicio time,
    horario_silencio_fim    time,
    musica_ao_entrar        tinyint not null default 1,
    efeitos_sonoros         tinyint not null default 1,
    volume_musica           tinyint unsigned not null default 70,
    volume_sons             tinyint unsigned not null default 70,
    id_aluno                int not null unique,

    constraint fk_preferencia_aluno_aluno
    foreign key (id_aluno)
    references tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 19. GAMIFICACAO INDEPENDENTE DE MATRICULA
-- Incorporacao da migration 001_gamificacao_independente.sql.
-- ============================================================================

CREATE TABLE tbl_gamificacao_aluno (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    xp_total BIGINT NOT NULL DEFAULT 0,
    nivel SMALLINT NOT NULL DEFAULT 1,
    atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    id_aluno INT NOT NULL,
    CONSTRAINT uq_gamificacao_aluno UNIQUE (id_aluno),
    CONSTRAINT fk_gamificacao_aluno_aluno
        FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_historico_xp (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    codigo_acao VARCHAR(60) NOT NULL,
    quantidade INT NOT NULL,
    chave_idempotencia VARCHAR(100) NOT NULL,
    data_hora DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_aluno INT NOT NULL,
    CONSTRAINT uq_historico_xp_idempotencia UNIQUE (id_aluno, chave_idempotencia),
    CONSTRAINT fk_historico_xp_aluno
        FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_historico_acao_aluno (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    codigo_acao VARCHAR(60) NOT NULL,
    chave_idempotencia VARCHAR(100) NOT NULL,
    data_hora DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_aluno INT NOT NULL,
    CONSTRAINT uq_historico_acao_idempotencia UNIQUE (id_aluno, chave_idempotencia),
    CONSTRAINT fk_historico_acao_aluno
        FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_regra_conquista (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    codigo_acao VARCHAR(60) NOT NULL,
    tipo_regra VARCHAR(30) NOT NULL,
    quantidade_requerida INT NOT NULL,
    ativa TINYINT NOT NULL DEFAULT 1,
    id_conquista INT NOT NULL,
    CONSTRAINT uq_regra_conquista UNIQUE (codigo_acao, id_conquista),
    CONSTRAINT fk_regra_conquista_conquista
        FOREIGN KEY (id_conquista) REFERENCES tbl_conquista(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_aluno_peca_desbloqueada (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    data_desbloqueio DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_aluno INT NOT NULL,
    id_peca_capivara INT NOT NULL,
    CONSTRAINT uq_aluno_peca_desbloqueada UNIQUE (id_aluno, id_peca_capivara),
    CONSTRAINT fk_peca_desbloqueada_aluno
        FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id),
    CONSTRAINT fk_peca_desbloqueada_peca
        FOREIGN KEY (id_peca_capivara) REFERENCES tbl_peca_capivara(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_historico_pomodoro (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    chave_idempotencia VARCHAR(100) NOT NULL,
    data_hora DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_aluno INT NOT NULL,
    id_tarefa INT NOT NULL,
    CONSTRAINT uq_historico_pomodoro_idempotencia UNIQUE (id_aluno, chave_idempotencia),
    CONSTRAINT fk_historico_pomodoro_aluno
        FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id),
    CONSTRAINT fk_historico_pomodoro_tarefa
        FOREIGN KEY (id_tarefa) REFERENCES tbl_tarefa(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ============================================================================
-- RELACIONAMENTOS E CAMPOS COMPLEMENTARES DA API INSTITUICAO V2.4
-- ============================================================================

CREATE TABLE tbl_materia_curso (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_materia INT NOT NULL,
    id_curso INT NOT NULL,
    CONSTRAINT uq_materia_curso UNIQUE (id_materia, id_curso),
    CONSTRAINT fk_materia_curso_materia FOREIGN KEY (id_materia) REFERENCES tbl_materia(id),
    CONSTRAINT fk_materia_curso_curso FOREIGN KEY (id_curso) REFERENCES tbl_curso(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_evento_turma (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_evento INT NOT NULL,
    id_turma INT NOT NULL,
    CONSTRAINT uq_evento_turma UNIQUE (id_evento, id_turma),
    CONSTRAINT fk_evento_turma_evento FOREIGN KEY (id_evento) REFERENCES tbl_evento(id),
    CONSTRAINT fk_evento_turma_turma FOREIGN KEY (id_turma) REFERENCES tbl_turma(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_comunicado_sala (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_comunicado INT NOT NULL,
    id_sala INT NOT NULL,
    CONSTRAINT uq_comunicado_sala UNIQUE (id_comunicado, id_sala),
    CONSTRAINT fk_comunicado_sala_comunicado FOREIGN KEY (id_comunicado) REFERENCES tbl_comunicado(id),
    CONSTRAINT fk_comunicado_sala_sala FOREIGN KEY (id_sala) REFERENCES tbl_sala(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_comunicado_tag (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_comunicado INT NOT NULL,
    id_tag INT NOT NULL,
    CONSTRAINT uq_comunicado_tag UNIQUE (id_comunicado, id_tag),
    CONSTRAINT fk_comunicado_tag_comunicado FOREIGN KEY (id_comunicado) REFERENCES tbl_comunicado(id),
    CONSTRAINT fk_comunicado_tag_tag FOREIGN KEY (id_tag) REFERENCES tbl_tag(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Codigo alfanumerico de 6 caracteres; validade maxima de 15 minutos.
-- codigo_hash recebe HMAC-SHA256 do codigo, nunca o valor em texto puro.
CREATE TABLE tbl_turma_codigo_acesso (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_turma INT NOT NULL,
    id_instituicao INT NOT NULL,
    codigo_hash CHAR(64) NOT NULL, -- HMAC-SHA256 com segredo do servidor; nunca guardar o codigo puro
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expira_em DATETIME NOT NULL,
    utilizado_em DATETIME, -- legado/resumo do primeiro uso
    total_usos INT UNSIGNED NOT NULL DEFAULT 0,
    max_usos INT UNSIGNED, -- NULL permite uso por varios alunos ate expirar
    revogado_em DATETIME,
    ativo TINYINT NOT NULL DEFAULT 1,
    criado_por INT,
    CONSTRAINT uq_turma_codigo_acesso_hash UNIQUE (codigo_hash),
    CONSTRAINT fk_turma_codigo_turma FOREIGN KEY (id_turma) REFERENCES tbl_turma(id),
    CONSTRAINT fk_turma_codigo_instituicao FOREIGN KEY (id_instituicao) REFERENCES tbl_instituicao(id),
    CONSTRAINT fk_turma_codigo_criador FOREIGN KEY (criado_por) REFERENCES tbl_usuario(id),
    CONSTRAINT ck_turma_codigo_expiracao CHECK (expira_em > criado_em AND expira_em <= DATE_ADD(criado_em, INTERVAL 15 MINUTE))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 20. CATALOGOS E REGRAS COMPLEMENTARES
-- ============================================================================

-- ============================================================================
-- 21. RELACIONAMENTOS ACADEMICOS, MATRICULA E ACESSO
-- ============================================================================

CREATE TABLE tbl_turma_codigo_acesso_uso (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_codigo_acesso INT NOT NULL,
    id_aluno INT NOT NULL,
    id_matricula INT,
    utilizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_turma_codigo_uso_aluno UNIQUE (id_codigo_acesso, id_aluno),
    CONSTRAINT fk_turma_codigo_uso_codigo FOREIGN KEY (id_codigo_acesso) REFERENCES tbl_turma_codigo_acesso(id),
    CONSTRAINT fk_turma_codigo_uso_aluno FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id),
    CONSTRAINT fk_turma_codigo_uso_matricula FOREIGN KEY (id_matricula) REFERENCES tbl_matricula(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_preferencia_vinculo_institucional (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_aluno INT NOT NULL,
    id_instituicao INT NOT NULL,
    notificacoes_ativas TINYINT NOT NULL DEFAULT 1,
    atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT uq_preferencia_vinculo_aluno_instituicao UNIQUE (id_aluno, id_instituicao),
    CONSTRAINT fk_preferencia_vinculo_aluno FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id),
    CONSTRAINT fk_preferencia_vinculo_instituicao FOREIGN KEY (id_instituicao) REFERENCES tbl_instituicao(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 22. RECORRENCIA E PARTICIPACAO EM EVENTOS/COMUNICADOS
-- ============================================================================

CREATE TABLE tbl_evento_recorrencia (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_evento INT NOT NULL,
    frequencia ENUM('diaria', 'semanal', 'mensal', 'anual') NOT NULL,
    intervalo_repeticao SMALLINT UNSIGNED NOT NULL DEFAULT 1,
    dias_semana JSON,
    dia_mes TINYINT UNSIGNED,
    data_inicio DATE NOT NULL,
    data_fim DATE,
    quantidade_ocorrencias INT UNSIGNED,
    fuso_horario VARCHAR(60) NOT NULL DEFAULT 'America/Sao_Paulo',
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_evento_recorrencia_evento UNIQUE (id_evento),
    CONSTRAINT fk_evento_recorrencia_evento FOREIGN KEY (id_evento) REFERENCES tbl_evento(id),
    CONSTRAINT ck_evento_recorrencia_intervalo CHECK (intervalo_repeticao > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_comunicado_recorrencia (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_comunicado INT NOT NULL,
    frequencia ENUM('diaria', 'semanal', 'mensal', 'anual') NOT NULL,
    intervalo_repeticao SMALLINT UNSIGNED NOT NULL DEFAULT 1,
    dias_semana JSON,
    dia_mes TINYINT UNSIGNED,
    data_inicio DATE NOT NULL,
    data_fim DATE,
    quantidade_ocorrencias INT UNSIGNED,
    fuso_horario VARCHAR(60) NOT NULL DEFAULT 'America/Sao_Paulo',
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_comunicado_recorrencia UNIQUE (id_comunicado),
    CONSTRAINT fk_comunicado_recorrencia_comunicado FOREIGN KEY (id_comunicado) REFERENCES tbl_comunicado(id),
    CONSTRAINT ck_comunicado_recorrencia_intervalo CHECK (intervalo_repeticao > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_evento_participacao (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_evento INT NOT NULL,
    id_aluno INT NOT NULL,
    status ENUM('inscrito', 'confirmado', 'presente', 'ausente', 'cancelado') NOT NULL DEFAULT 'inscrito',
    inscrito_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT uq_evento_participacao_aluno UNIQUE (id_evento, id_aluno),
    CONSTRAINT fk_evento_participacao_evento FOREIGN KEY (id_evento) REFERENCES tbl_evento(id),
    CONSTRAINT fk_evento_participacao_aluno FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_comunicado_leitura (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_comunicado INT NOT NULL,
    id_aluno INT NOT NULL,
    visualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_comunicado_leitura_aluno UNIQUE (id_comunicado, id_aluno),
    CONSTRAINT fk_comunicado_leitura_comunicado FOREIGN KEY (id_comunicado) REFERENCES tbl_comunicado(id),
    CONSTRAINT fk_comunicado_leitura_aluno FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 23. DENUNCIAS: MULTIPLAS CATEGORIAS, ENVOLVIDOS E AUDITORIA
-- ============================================================================

CREATE TABLE tbl_denuncia_tipo (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_denuncia INT NOT NULL,
    id_tipo_denuncia INT NOT NULL,
    CONSTRAINT uq_denuncia_tipo UNIQUE (id_denuncia, id_tipo_denuncia),
    CONSTRAINT fk_denuncia_tipo_denuncia FOREIGN KEY (id_denuncia) REFERENCES tbl_denuncia(id),
    CONSTRAINT fk_denuncia_tipo_catalogo FOREIGN KEY (id_tipo_denuncia) REFERENCES tbl_tipo_denuncia(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_denuncia_envolvido (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_denuncia INT NOT NULL,
    id_tipo_envolvido INT NOT NULL,
    descricao_outro VARCHAR(255),
    CONSTRAINT uq_denuncia_envolvido UNIQUE (id_denuncia, id_tipo_envolvido),
    CONSTRAINT fk_denuncia_envolvido_denuncia FOREIGN KEY (id_denuncia) REFERENCES tbl_denuncia(id),
    CONSTRAINT fk_denuncia_envolvido_catalogo FOREIGN KEY (id_tipo_envolvido) REFERENCES tbl_tipo_envolvido(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_auditoria_denuncia (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_denuncia INT NOT NULL,
    id_usuario INT,
    acao VARCHAR(60) NOT NULL,
    detalhe JSON,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_auditoria_denuncia_denuncia FOREIGN KEY (id_denuncia) REFERENCES tbl_denuncia(id),
    CONSTRAINT fk_auditoria_denuncia_usuario FOREIGN KEY (id_usuario) REFERENCES tbl_usuario(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 24. BEM-ESTAR: CLASSIFICACAO, HISTORICO AGREGADO E ACESSOS
-- ============================================================================

CREATE TABLE tbl_indicador_tipo (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    codigo VARCHAR(80) NOT NULL,
    nome VARCHAR(120) NOT NULL,
    descricao VARCHAR(255),
    polaridade_positiva TINYINT NOT NULL DEFAULT 1,
    ativo TINYINT NOT NULL DEFAULT 1,
    CONSTRAINT uq_indicador_tipo_codigo UNIQUE (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_indicador_instituicao_snapshot (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_instituicao INT NOT NULL,
    id_indicador INT NOT NULL,
    id_curso INT,
    id_turma INT,
    periodo_tipo ENUM('dia', 'semana', 'mes') NOT NULL,
    periodo_inicio DATE NOT NULL,
    periodo_fim DATE NOT NULL,
    valor DECIMAL(8,3) NOT NULL,
    numerador DECIMAL(14,3),
    denominador DECIMAL(14,3),
    tamanho_amostra INT UNSIGNED NOT NULL DEFAULT 0,
    gerado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_snapshot_instituicao FOREIGN KEY (id_instituicao) REFERENCES tbl_instituicao(id),
    CONSTRAINT fk_snapshot_indicador FOREIGN KEY (id_indicador) REFERENCES tbl_indicador_tipo(id),
    CONSTRAINT fk_snapshot_curso FOREIGN KEY (id_curso) REFERENCES tbl_curso(id),
    CONSTRAINT fk_snapshot_turma FOREIGN KEY (id_turma) REFERENCES tbl_turma(id),
    CONSTRAINT ck_snapshot_periodo CHECK (periodo_fim >= periodo_inicio),
    INDEX ix_snapshot_instituicao_periodo (id_instituicao, periodo_tipo, periodo_inicio),
    INDEX ix_snapshot_curso_periodo (id_curso, periodo_tipo, periodo_inicio),
    INDEX ix_snapshot_turma_periodo (id_turma, periodo_tipo, periodo_inicio)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_historico_acesso_aluno (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_aluno INT NOT NULL,
    data_hora_acesso DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    origem VARCHAR(30) NOT NULL DEFAULT 'aplicativo',
    plataforma VARCHAR(40),
    CONSTRAINT fk_historico_acesso_aluno FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id),
    INDEX ix_historico_acesso_aluno_data (id_aluno, data_hora_acesso)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 25. REDE DE APOIO: AVALIACOES DOS ESTUDANTES
-- ============================================================================


-- Avaliacao de redes de apoio: fonte real para avaliacao_media e total_avaliacoes.
CREATE TABLE tbl_avaliacao_rede_apoio (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_rede_de_apoio INT NOT NULL,
    id_aluno INT NOT NULL,
    nota TINYINT UNSIGNED NOT NULL,
    comentario VARCHAR(1000),
    status ENUM('publicada', 'oculta', 'removida') NOT NULL DEFAULT 'publicada',
    criada_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizada_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT uq_avaliacao_rede_aluno UNIQUE (id_rede_de_apoio, id_aluno),
    CONSTRAINT fk_avaliacao_rede_apoio_rede FOREIGN KEY (id_rede_de_apoio) REFERENCES tbl_rede_de_apoio(id),
    CONSTRAINT fk_avaliacao_rede_apoio_aluno FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id),
    CONSTRAINT ck_avaliacao_rede_nota CHECK (nota BETWEEN 1 AND 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 26. CHATBOT DA CAPIVARA: EXECUCAO DE IA E MODERACAO
-- ============================================================================
-- Definicao duplicada de tbl_conversa_chatbot removida; indices consolidados na declaracao principal.
-- Definicao duplicada de tbl_mensagem_chatbot removida; indices consolidados na declaracao principal.

CREATE TABLE IF NOT EXISTS tbl_execucao_ia (
    id                      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_conversa_chatbot     INT NOT NULL,
    id_mensagem_usuario     INT,
    id_mensagem_assistente  INT,
    provedor                VARCHAR(60) NOT NULL,
    modelo                  VARCHAR(120) NOT NULL,
    id_requisicao_provedor  VARCHAR(180),
    status                  ENUM('iniciada', 'concluida', 'falhou', 'bloqueada') NOT NULL,
    tokens_entrada          INT UNSIGNED,
    tokens_saida            INT UNSIGNED,
    duracao_ms              INT UNSIGNED,
    erro_codigo             VARCHAR(100),
    criada_em               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    concluida_em            DATETIME,

    CONSTRAINT fk_execucao_ia_conversa
        FOREIGN KEY (id_conversa_chatbot)
        REFERENCES tbl_conversa_chatbot(id),

    CONSTRAINT fk_execucao_ia_mensagem_usuario
        FOREIGN KEY (id_mensagem_usuario)
        REFERENCES tbl_mensagem_chatbot(id),

    CONSTRAINT fk_execucao_ia_mensagem_assistente
        FOREIGN KEY (id_mensagem_assistente)
        REFERENCES tbl_mensagem_chatbot(id),

    INDEX ix_execucao_ia_conversa_data
        (id_conversa_chatbot, criada_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tbl_moderacao_chatbot (
    id                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_conversa_chatbot INT NOT NULL,
    id_mensagem_chatbot INT,
    provedor_moderacao  VARCHAR(60) NOT NULL,
    categoria           VARCHAR(80) NOT NULL,
    severidade          DECIMAL(5,2),
    acao                ENUM(
        'permitida',
        'orientada',
        'bloqueada',
        'encaminhada_apoio'
    ) NOT NULL,
    codigo_referencia   VARCHAR(120),
    criada_em           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_moderacao_conversa
        FOREIGN KEY (id_conversa_chatbot)
        REFERENCES tbl_conversa_chatbot(id),

    CONSTRAINT fk_moderacao_mensagem
        FOREIGN KEY (id_mensagem_chatbot)
        REFERENCES tbl_mensagem_chatbot(id),

    INDEX ix_moderacao_conversa_data
        (id_conversa_chatbot, criada_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
-- Definicao duplicada de tbl_preview_conversa removida; indices consolidados na declaracao principal.

CREATE TABLE IF NOT EXISTS tbl_memoria_chatbot (
    id                      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_aluno                INT NOT NULL,
    memoria_ativa           TINYINT NOT NULL DEFAULT 0,
    resumo                  TEXT NULL,
    id_conversa_origem      INT NULL,
    consentimento_em        DATETIME NULL,
    versao_consentimento    VARCHAR(40) NULL,
    criado_em               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT uq_memoria_chatbot_aluno
        UNIQUE (id_aluno),

    CONSTRAINT fk_memoria_chatbot_aluno
        FOREIGN KEY (id_aluno)
        REFERENCES tbl_aluno(id),

    CONSTRAINT fk_memoria_chatbot_conversa
        FOREIGN KEY (id_conversa_origem)
        REFERENCES tbl_conversa_chatbot(id)
        ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tbl_feedback_chatbot (
    id                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_aluno            INT NOT NULL,
    id_conversa_chatbot INT NOT NULL,
    id_mensagem_chatbot INT NOT NULL,
    avaliacao           ENUM('ajudou', 'nao_ajudou', 'inadequada') NOT NULL,
    comentario          VARCHAR(500) NULL,
    criado_em           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT uq_feedback_chatbot_aluno_mensagem
        UNIQUE (id_aluno, id_mensagem_chatbot),

    CONSTRAINT fk_feedback_chatbot_aluno
        FOREIGN KEY (id_aluno)
        REFERENCES tbl_aluno(id),

    CONSTRAINT fk_feedback_chatbot_conversa
        FOREIGN KEY (id_conversa_chatbot)
        REFERENCES tbl_conversa_chatbot(id),

    CONSTRAINT fk_feedback_chatbot_mensagem
        FOREIGN KEY (id_mensagem_chatbot)
        REFERENCES tbl_mensagem_chatbot(id),

    INDEX ix_feedback_chatbot_data
        (id_aluno, criado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tbl_idempotencia_chatbot (
    id                      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_aluno                INT NOT NULL,
    chave_idempotencia      VARCHAR(120) NOT NULL,
    hash_conteudo           CHAR(64) NOT NULL,
    id_conversa_chatbot     INT NOT NULL,
    id_mensagem_usuario     INT NOT NULL,
    id_mensagem_assistente  INT NOT NULL,
    criada_em               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT uq_idempotencia_chatbot_aluno_chave
        UNIQUE (id_aluno, chave_idempotencia),

    CONSTRAINT fk_idempotencia_chatbot_aluno
        FOREIGN KEY (id_aluno)
        REFERENCES tbl_aluno(id),

    CONSTRAINT fk_idempotencia_chatbot_conversa
        FOREIGN KEY (id_conversa_chatbot)
        REFERENCES tbl_conversa_chatbot(id),

    CONSTRAINT fk_idempotencia_chatbot_mensagem_usuario
        FOREIGN KEY (id_mensagem_usuario)
        REFERENCES tbl_mensagem_chatbot(id),

    CONSTRAINT fk_idempotencia_chatbot_mensagem_assistente
        FOREIGN KEY (id_mensagem_assistente)
        REFERENCES tbl_mensagem_chatbot(id),

    INDEX ix_idempotencia_chatbot_data (criada_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tbl_solicitacao_acolhimento_chatbot (
    id                      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_aluno                INT NOT NULL,
    id_conversa_chatbot     INT NULL,
    resumo_compartilhado    TEXT NOT NULL,
    consentimento_em        DATETIME NOT NULL,
    versao_consentimento    VARCHAR(40) NOT NULL DEFAULT 'manoelzinho-acolhimento-v2.0',
    status                  ENUM(
        'pendente_encaminhamento',
        'encaminhada',
        'em_atendimento',
        'concluida',
        'cancelada'
    ) NOT NULL DEFAULT 'pendente_encaminhamento',
    referencia_estudante    VARCHAR(120) NULL,
    criado_em               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT fk_acolhimento_chatbot_aluno
        FOREIGN KEY (id_aluno)
        REFERENCES tbl_aluno(id),

    CONSTRAINT fk_acolhimento_chatbot_conversa
        FOREIGN KEY (id_conversa_chatbot)
        REFERENCES tbl_conversa_chatbot(id),

    INDEX ix_acolhimento_chatbot_status
        (status, criado_em),

    INDEX ix_acolhimento_chatbot_aluno
        (id_aluno, criado_em),

    INDEX ix_acolhimento_chatbot_conversa_status
        (id_conversa_chatbot, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tbl_chatbot_conhecimento (
    id                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    codigo              VARCHAR(100) NOT NULL,
    titulo              VARCHAR(200) NOT NULL,
    conteudo             TEXT NOT NULL,
    categoria           VARCHAR(80) NOT NULL,
    publico             VARCHAR(80) NOT NULL DEFAULT 'adolescentes_e_jovens_adultos',
    fonte_nome          VARCHAR(180) NOT NULL,
    fonte_url           VARCHAR(500) NOT NULL,
    publicado_em        DATE NULL,
    revisado_em         DATE NULL,
    revisado_por         VARCHAR(120) NULL,
    status_revisao      ENUM('pendente_revisao', 'aprovado', 'rejeitado') NOT NULL DEFAULT 'pendente_revisao',
    ativo               TINYINT NOT NULL DEFAULT 0,
    criado_em           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT uq_chatbot_conhecimento_codigo
        UNIQUE (codigo),

    FULLTEXT KEY ft_chatbot_conhecimento (titulo, conteudo),

    INDEX ix_chatbot_conhecimento_status
        (status_revisao, ativo, categoria)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tbl_anexo_mensagem_chatbot (
    id                          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_aluno                    INT NOT NULL,
    id_conversa_chatbot         INT NOT NULL,
    id_mensagem_chatbot         INT NULL,
    id_midia                    BIGINT UNSIGNED NOT NULL,
    tipo_midia                  ENUM('imagem', 'audio', 'video') NOT NULL,
    mime_type                   VARCHAR(120) NOT NULL,
    nome_original               VARCHAR(180) NOT NULL,
    transcricao                 LONGTEXT NULL,
    duracao_ms                  INT UNSIGNED NULL,
    sha256                      CHAR(64) NOT NULL,
    consentimento_processamento_ia TINYINT NOT NULL DEFAULT 0,
    versao_consentimento        VARCHAR(50) NULL,
    estado                      ENUM('pronto', 'rejeitado', 'pendente_exclusao') NOT NULL DEFAULT 'pronto',
    metadados_json              JSON NULL,
    criado_em                   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT uq_anexo_midia_chatbot
        UNIQUE (id_midia),

    CONSTRAINT fk_anexo_chatbot_aluno
        FOREIGN KEY (id_aluno)
        REFERENCES tbl_aluno(id),

    CONSTRAINT fk_anexo_chatbot_conversa
        FOREIGN KEY (id_conversa_chatbot)
        REFERENCES tbl_conversa_chatbot(id),

    CONSTRAINT fk_anexo_chatbot_mensagem
        FOREIGN KEY (id_mensagem_chatbot)
        REFERENCES tbl_mensagem_chatbot(id)
        ON DELETE SET NULL,

    CONSTRAINT fk_anexo_chatbot_midia
        FOREIGN KEY (id_midia)
        REFERENCES tbl_midia(id),

    INDEX ix_anexo_chatbot_conversa_estado
        (id_conversa_chatbot, estado, criado_em),

    INDEX ix_anexo_chatbot_aluno_data
        (id_aluno, criado_em),

    INDEX ix_anexo_chatbot_purge
        (estado, atualizado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tbl_chatbot_outbox (
    id                      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    tipo                    VARCHAR(60) NOT NULL,
    referencia_tipo         VARCHAR(60) NOT NULL,
    referencia_id           BIGINT UNSIGNED NOT NULL,
    id_aluno                INT NOT NULL,
    payload_criptografado   LONGTEXT NOT NULL,
    status                  ENUM('pendente', 'processando', 'enviado', 'falhou', 'cancelado') NOT NULL DEFAULT 'pendente',
    tentativas              SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    proxima_tentativa_em    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    enviado_em              DATETIME NULL,
    ultimo_erro             VARCHAR(100) NULL,
    chave_idempotencia      VARCHAR(120) NOT NULL,
    criado_em               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT uq_chatbot_outbox_idempotencia
        UNIQUE (chave_idempotencia),

    CONSTRAINT fk_chatbot_outbox_aluno
        FOREIGN KEY (id_aluno)
        REFERENCES tbl_aluno(id),

    INDEX ix_chatbot_outbox_status
        (status, proxima_tentativa_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


CREATE TABLE IF NOT EXISTS tbl_chatbot_migracoes (
    arquivo      VARCHAR(180) NOT NULL PRIMARY KEY,
    aplicado_em  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;



-- ============================================================================
-- 27. EMAIL TRANSACIONAL: FILA E RASTREABILIDADE
-- ============================================================================

CREATE TABLE tbl_email_outbox (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_usuario INT,
    tipo_email VARCHAR(60) NOT NULL,
    email_destinatario VARCHAR(254) NOT NULL,
    assunto VARCHAR(255) NOT NULL,
    referencia_tipo VARCHAR(60),
    referencia_id BIGINT UNSIGNED,
    id_provedor VARCHAR(180),
    status ENUM('pendente', 'enviado', 'falhou', 'cancelado') NOT NULL DEFAULT 'pendente',
    tentativas SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    agendado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    enviado_em DATETIME,
    ultimo_erro VARCHAR(1000),
    chave_idempotencia VARCHAR(120) NOT NULL,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_email_outbox_idempotencia UNIQUE (chave_idempotencia),
    CONSTRAINT fk_email_outbox_usuario FOREIGN KEY (id_usuario) REFERENCES tbl_usuario(id),
    INDEX ix_email_outbox_status_agendamento (status, agendado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================

-- ============================================================================
-- 29. INSTITUICAO V4: MODERACAO DE COMENTARIOS E PAGAMENTOS PIX
-- ============================================================================

CREATE TABLE tbl_reporte_comentario_instituicao (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_comentario INT NOT NULL,
    id_comunicado INT NOT NULL,
    id_instituicao INT NOT NULL,
    id_usuario INT NOT NULL,
    id_motivo_reporte INT NOT NULL,
    detalhes VARCHAR(1500),
    status_moderacao ENUM('pendente', 'em_analise', 'resolvido', 'descartado') NOT NULL DEFAULT 'pendente',
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_reporte_comentario_instituicao (id_comentario, id_instituicao),
    KEY ix_reporte_instituicao_status (status_moderacao, criado_em),
    CONSTRAINT fk_reporte_inst_comentario FOREIGN KEY (id_comentario) REFERENCES tbl_comentario(id),
    CONSTRAINT fk_reporte_inst_comunicado FOREIGN KEY (id_comunicado) REFERENCES tbl_comunicado(id),
    CONSTRAINT fk_reporte_inst_instituicao FOREIGN KEY (id_instituicao) REFERENCES tbl_instituicao(id),
    CONSTRAINT fk_reporte_inst_usuario FOREIGN KEY (id_usuario) REFERENCES tbl_usuario(id),
    CONSTRAINT fk_reporte_inst_motivo FOREIGN KEY (id_motivo_reporte) REFERENCES tbl_motivo_reporte(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_evento_pagamento (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_evento INT NOT NULL,
    id_aluno INT NOT NULL,
    valor DECIMAL(8,2) NOT NULL,
    external_reference VARCHAR(120) NOT NULL,
    id_order_mercado_pago VARCHAR(100),
    id_pagamento_mercado_pago VARCHAR(100),
    ticket_url VARCHAR(1000),
    pix_qr_code TEXT,
    pix_qr_code_base64 MEDIUMTEXT,
    status ENUM('criando', 'aguardando_pagamento', 'aprovado', 'reembolso_pendente', 'reembolsado', 'reembolso_falhou', 'cancelado', 'cancelado_sem_reembolso', 'recusado', 'expirado') NOT NULL DEFAULT 'criando',
    status_provedor VARCHAR(60),
    chave_idempotencia VARCHAR(120) NOT NULL,
    chave_idempotencia_reembolso VARCHAR(120) NOT NULL,
    reembolsado_em DATETIME,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_evento_pagamento_idempotencia (id_aluno, id_evento, chave_idempotencia),
    UNIQUE KEY uq_evento_pagamento_external_ref (external_reference),
    UNIQUE KEY uq_evento_pagamento_order (id_order_mercado_pago),
    KEY ix_evento_pagamento_evento_status (id_evento, status),
    KEY ix_evento_pagamento_aluno (id_aluno, id_evento, criado_em),
    CONSTRAINT ck_evento_pagamento_valor CHECK (valor > 0),
    CONSTRAINT fk_evento_pagamento_evento FOREIGN KEY (id_evento) REFERENCES tbl_evento(id),
    CONSTRAINT fk_evento_pagamento_aluno FOREIGN KEY (id_aluno) REFERENCES tbl_aluno(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_evento_pagamento_webhook (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_notificacao VARCHAR(190) NOT NULL,
    data_id VARCHAR(100) NOT NULL,
    tipo VARCHAR(80),
    acao VARCHAR(120),
    payload JSON,
    assinatura_validada TINYINT(1) NOT NULL DEFAULT 0,
    status_processamento ENUM('recebido', 'processado', 'falha') NOT NULL DEFAULT 'recebido',
    erro_processamento VARCHAR(1000),
    recebido_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    processado_em DATETIME,
    UNIQUE KEY uq_evento_pagamento_webhook_notificacao (id_notificacao),
    KEY ix_evento_pagamento_webhook_data (data_id, recebido_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_evento_pagamento_outbox (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_evento_pagamento BIGINT UNSIGNED NOT NULL,
    status ENUM('pendente', 'processando', 'aguardando', 'concluido', 'falha') NOT NULL DEFAULT 'pendente',
    tentativas INT UNSIGNED NOT NULL DEFAULT 0,
    ultimo_erro VARCHAR(1000),
    proxima_tentativa_em DATETIME,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_evento_pagamento_outbox_pagamento (id_evento_pagamento),
    KEY ix_evento_pagamento_outbox_status (status, proxima_tentativa_em),
    CONSTRAINT fk_evento_pagamento_outbox_pagamento FOREIGN KEY (id_evento_pagamento) REFERENCES tbl_evento_pagamento(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- 30. AUTENTICACAO V4: DISPOSITIVOS, DESAFIOS E SESSOES BIOMETRICAS
-- ============================================================================

CREATE TABLE tbl_dispositivo_biometrico (
    uuid CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    id_usuario INT NOT NULL,
    nome_dispositivo VARCHAR(100) NOT NULL,
    plataforma VARCHAR(20) NOT NULL DEFAULT 'android',
    chave_publica MEDIUMTEXT NOT NULL,
    fingerprint_chave CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'ativo',
    login_habilitado TINYINT(1) NOT NULL DEFAULT 1,
    diario_habilitado TINYINT(1) NOT NULL DEFAULT 0,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ultimo_uso_em DATETIME NULL,
    revogado_em DATETIME NULL,
    PRIMARY KEY (uuid),
    UNIQUE KEY uq_biometria_fingerprint (fingerprint_chave),
    KEY idx_biometria_usuario_status (id_usuario, status),
    CONSTRAINT fk_biometria_dispositivo_usuario
        FOREIGN KEY (id_usuario) REFERENCES tbl_usuario (id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_desafio_biometrico (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    id_usuario INT NOT NULL,
    id_dispositivo CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    finalidade VARCHAR(20) NOT NULL,
    desafio CHAR(43) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    contexto_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NULL,
    expira_em DATETIME NOT NULL,
    consumido_em DATETIME NULL,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_biometria_desafio_usuario (id_usuario, finalidade, expira_em),
    KEY idx_biometria_desafio_dispositivo (id_dispositivo, expira_em),
    CONSTRAINT fk_biometria_desafio_usuario
        FOREIGN KEY (id_usuario) REFERENCES tbl_usuario (id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_biometria_desafio_dispositivo
        FOREIGN KEY (id_dispositivo) REFERENCES tbl_dispositivo_biometrico (uuid)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tbl_sessao_biometrica (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    id_usuario INT NOT NULL,
    id_dispositivo CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    refresh_jti_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    expira_em DATETIME NOT NULL,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ultimo_uso_em DATETIME NULL,
    revogada_em DATETIME NULL,
    PRIMARY KEY (id),
    KEY idx_biometria_sessao_usuario (id_usuario, revogada_em, expira_em),
    KEY idx_biometria_sessao_dispositivo (id_dispositivo, revogada_em),
    CONSTRAINT fk_biometria_sessao_usuario
        FOREIGN KEY (id_usuario) REFERENCES tbl_usuario (id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_biometria_sessao_dispositivo
        FOREIGN KEY (id_dispositivo) REFERENCES tbl_dispositivo_biometrico (uuid)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- FIM DO CREATE CONSOLIDADO
-- ============================================================================

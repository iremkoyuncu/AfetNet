-- =====================================================================
--  AfetNet - Afet Sonrasi Ihtiyac-Yardim Eslestirme Sistemi
--  01_tablolar.sql : Veritabani, tablolar, kisitlar (constraint), trigger'lar
--  MySQL 8.0
-- =====================================================================
--  Kisit turleri (hocanin isteri: en az 3 turde en az 5 kisit):
--    PRIMARY KEY  : her tabloda
--    FOREIGN KEY  : tum iliskilerde (ON DELETE kurallari bilincli secildi)
--    UNIQUE       : TC kimlik, e-posta, urun adi, il adi, (il, ilce) cifti
--    CHECK        : miktar > 0, TC formati, koordinat araligi, tarih sirasi
--    NOT NULL / DEFAULT : zorunlu alanlar ve varsayilan durumlar
--    + TRIGGER    : alan kapasitesi asilamaz, kalan miktar otomatik
-- =====================================================================

DROP DATABASE IF EXISTS afetnet;
CREATE DATABASE afetnet
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_turkish_ci;
USE afetnet;

-- ---------------------------------------------------------------------
-- 1) IL  (normalizasyon: il bilgisi ilce tablosunda tekrar etmesin)
-- ---------------------------------------------------------------------
CREATE TABLE il (
    il_id      SMALLINT UNSIGNED NOT NULL,          -- plaka kodu
    il_adi     VARCHAR(50)       NOT NULL,
    CONSTRAINT pk_il       PRIMARY KEY (il_id),
    CONSTRAINT uq_il_adi   UNIQUE (il_adi),
    CONSTRAINT ck_il_plaka CHECK (il_id BETWEEN 1 AND 81)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2) ILCE
-- ---------------------------------------------------------------------
CREATE TABLE ilce (
    ilce_id    INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    il_id      SMALLINT UNSIGNED NOT NULL,
    ilce_adi   VARCHAR(50)       NOT NULL,
    CONSTRAINT pk_ilce       PRIMARY KEY (ilce_id),
    CONSTRAINT uq_ilce_il    UNIQUE (il_id, ilce_adi),
    CONSTRAINT fk_ilce_il    FOREIGN KEY (il_id) REFERENCES il(il_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3) TOPLANMA ALANI
-- ---------------------------------------------------------------------
CREATE TABLE toplanma_alani (
    alan_id          INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    ilce_id          INT UNSIGNED  NOT NULL,
    alan_adi         VARCHAR(100)  NOT NULL,
    adres            VARCHAR(255)  NOT NULL,
    kapasite         INT UNSIGNED  NOT NULL,
    enlem            DECIMAL(9,6)  NULL,
    boylam           DECIMAL(9,6)  NULL,
    durum            ENUM('AKTIF','DOLU','KAPALI') NOT NULL DEFAULT 'AKTIF',
    olusturma_tarihi DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_alan          PRIMARY KEY (alan_id),
    CONSTRAINT uq_alan_ilce_ad  UNIQUE (ilce_id, alan_adi),
    CONSTRAINT fk_alan_ilce     FOREIGN KEY (ilce_id) REFERENCES ilce(ilce_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_alan_kapasite CHECK (kapasite > 0),
    CONSTRAINT ck_alan_enlem    CHECK (enlem  IS NULL OR enlem  BETWEEN -90  AND 90),
    CONSTRAINT ck_alan_boylam   CHECK (boylam IS NULL OR boylam BETWEEN -180 AND 180)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4) AFETZEDE  (hassas veri: TC, telefon, ozel durum -> maskelenecek)
-- ---------------------------------------------------------------------
CREATE TABLE afetzede (
    afetzede_id   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    tc_kimlik     CHAR(11)      NOT NULL,
    ad            VARCHAR(50)   NOT NULL,
    soyad         VARCHAR(50)   NOT NULL,
    dogum_tarihi  DATE          NOT NULL,
    cinsiyet      ENUM('K','E') NOT NULL,
    telefon       VARCHAR(15)   NULL,
    ozel_durum    ENUM('YOK','HAMILE','ENGELLI','KRONIK_HASTA','YARALI')
                  NOT NULL DEFAULT 'YOK',
    alan_id       INT UNSIGNED  NOT NULL,
    kayit_tarihi  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_afetzede      PRIMARY KEY (afetzede_id),
    CONSTRAINT uq_afetzede_tc   UNIQUE (tc_kimlik),
    CONSTRAINT fk_afetzede_alan FOREIGN KEY (alan_id) REFERENCES toplanma_alani(alan_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_afetzede_tc   CHECK (tc_kimlik REGEXP '^[1-9][0-9]{10}$'),
    CONSTRAINT ck_afetzede_tel  CHECK (telefon IS NULL OR telefon REGEXP '^0[0-9]{10}$')
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5) URUN KATEGORISI  (oncelik_puani -> aciliyet skorunda kullanilir)
-- ---------------------------------------------------------------------
CREATE TABLE urun_kategori (
    kategori_id    TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
    kategori_adi   VARCHAR(50)      NOT NULL,
    oncelik_puani  TINYINT UNSIGNED NOT NULL,
    CONSTRAINT pk_kategori        PRIMARY KEY (kategori_id),
    CONSTRAINT uq_kategori_adi    UNIQUE (kategori_adi),
    CONSTRAINT ck_kategori_puan   CHECK (oncelik_puani BETWEEN 1 AND 40)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6) URUN
-- ---------------------------------------------------------------------
CREATE TABLE urun (
    urun_id      INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    kategori_id  TINYINT UNSIGNED NOT NULL,
    urun_adi     VARCHAR(100)     NOT NULL,
    birim        ENUM('ADET','KOLI','PAKET','LITRE','KG') NOT NULL DEFAULT 'ADET',
    CONSTRAINT pk_urun          PRIMARY KEY (urun_id),
    CONSTRAINT uq_urun_adi      UNIQUE (urun_adi),
    CONSTRAINT fk_urun_kategori FOREIGN KEY (kategori_id) REFERENCES urun_kategori(kategori_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7) IHTIYAC TALEBI
-- ---------------------------------------------------------------------
CREATE TABLE ihtiyac_talebi (
    talep_id           INT UNSIGNED NOT NULL AUTO_INCREMENT,
    afetzede_id        INT UNSIGNED NOT NULL,
    urun_id            INT UNSIGNED NOT NULL,
    miktar             INT UNSIGNED NOT NULL,
    karsilanan_miktar  INT UNSIGNED NOT NULL DEFAULT 0,
    durum              ENUM('BEKLIYOR','KISMI','KARSILANDI','IPTAL')
                       NOT NULL DEFAULT 'BEKLIYOR',
    talep_tarihi       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    aciklama           VARCHAR(255) NULL,
    CONSTRAINT pk_talep           PRIMARY KEY (talep_id),
    CONSTRAINT fk_talep_afetzede  FOREIGN KEY (afetzede_id) REFERENCES afetzede(afetzede_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_talep_urun      FOREIGN KEY (urun_id) REFERENCES urun(urun_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_talep_miktar    CHECK (miktar > 0),
    CONSTRAINT ck_talep_karsilanan CHECK (karsilanan_miktar <= miktar)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 8) BAGISCI
-- ---------------------------------------------------------------------
CREATE TABLE bagisci (
    bagisci_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
    bagisci_turu   ENUM('BIREYSEL','KURUMSAL') NOT NULL,
    ad_unvan       VARCHAR(150) NOT NULL,
    kimlik_vergi_no VARCHAR(11) NOT NULL,       -- bireysel: TC (11), kurumsal: VKN (10)
    telefon        VARCHAR(15)  NULL,
    eposta         VARCHAR(100) NULL,
    kayit_tarihi   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_bagisci         PRIMARY KEY (bagisci_id),
    CONSTRAINT uq_bagisci_kimlik  UNIQUE (kimlik_vergi_no),
    CONSTRAINT uq_bagisci_eposta  UNIQUE (eposta),
    CONSTRAINT ck_bagisci_kimlik  CHECK (
        (bagisci_turu = 'BIREYSEL' AND kimlik_vergi_no REGEXP '^[1-9][0-9]{10}$') OR
        (bagisci_turu = 'KURUMSAL' AND kimlik_vergi_no REGEXP '^[0-9]{10}$')),
    CONSTRAINT ck_bagisci_eposta  CHECK (eposta IS NULL OR eposta LIKE '%_@_%._%')
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 9) BAGIS  (kalan_miktar eslestirme yapildikca azalir)
-- ---------------------------------------------------------------------
CREATE TABLE bagis (
    bagis_id            INT UNSIGNED NOT NULL AUTO_INCREMENT,
    bagisci_id          INT UNSIGNED NOT NULL,
    urun_id             INT UNSIGNED NOT NULL,
    miktar              INT UNSIGNED NOT NULL,
    kalan_miktar        INT UNSIGNED NOT NULL,     -- trigger ile miktar'a esitlenir
    bagis_tarihi        DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    son_kullanma_tarihi DATE         NULL,
    CONSTRAINT pk_bagis          PRIMARY KEY (bagis_id),
    CONSTRAINT fk_bagis_bagisci  FOREIGN KEY (bagisci_id) REFERENCES bagisci(bagisci_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_bagis_urun     FOREIGN KEY (urun_id) REFERENCES urun(urun_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_bagis_miktar   CHECK (miktar > 0),
    CONSTRAINT ck_bagis_kalan    CHECK (kalan_miktar <= miktar)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 10) GONULLU
-- ---------------------------------------------------------------------
CREATE TABLE gonullu (
    gonullu_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    tc_kimlik     CHAR(11)     NOT NULL,
    ad            VARCHAR(50)  NOT NULL,
    soyad         VARCHAR(50)  NOT NULL,
    telefon       VARCHAR(15)  NOT NULL,
    uzmanlik      ENUM('SAGLIK','SOFOR','ASCI','ARAMA_KURTARMA','PSIKOLOG','GENEL')
                  NOT NULL DEFAULT 'GENEL',
    aktif         BOOLEAN      NOT NULL DEFAULT TRUE,
    kayit_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_gonullu      PRIMARY KEY (gonullu_id),
    CONSTRAINT uq_gonullu_tc   UNIQUE (tc_kimlik),
    CONSTRAINT ck_gonullu_tc   CHECK (tc_kimlik REGEXP '^[1-9][0-9]{10}$'),
    CONSTRAINT ck_gonullu_tel  CHECK (telefon REGEXP '^0[0-9]{10}$')
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 11) GOREV
-- ---------------------------------------------------------------------
CREATE TABLE gorev (
    gorev_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    gonullu_id  INT UNSIGNED NOT NULL,
    alan_id     INT UNSIGNED NOT NULL,
    gorev_turu  ENUM('DAGITIM','SAGLIK','LOJISTIK','YEMEK','ARAMA_KURTARMA','PSIKOSOSYAL')
                NOT NULL,
    baslangic   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    bitis       DATETIME     NULL,
    durum       ENUM('ATANDI','DEVAM','TAMAMLANDI','IPTAL') NOT NULL DEFAULT 'ATANDI',
    CONSTRAINT pk_gorev          PRIMARY KEY (gorev_id),
    CONSTRAINT fk_gorev_gonullu  FOREIGN KEY (gonullu_id) REFERENCES gonullu(gonullu_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_gorev_alan     FOREIGN KEY (alan_id) REFERENCES toplanma_alani(alan_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_gorev_tarih    CHECK (bitis IS NULL OR bitis > baslangic)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 12) TESLIMAT  (hangi bagistan hangi talebe ne kadar, kim goturdu)
-- ---------------------------------------------------------------------
CREATE TABLE teslimat (
    teslimat_id      INT UNSIGNED NOT NULL AUTO_INCREMENT,
    talep_id         INT UNSIGNED NOT NULL,
    bagis_id         INT UNSIGNED NOT NULL,
    gonullu_id       INT UNSIGNED NULL,
    miktar           INT UNSIGNED NOT NULL,
    teslimat_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    durum            ENUM('YOLDA','TESLIM_EDILDI','IPTAL') NOT NULL DEFAULT 'YOLDA',
    CONSTRAINT pk_teslimat          PRIMARY KEY (teslimat_id),
    CONSTRAINT fk_teslimat_talep    FOREIGN KEY (talep_id) REFERENCES ihtiyac_talebi(talep_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_teslimat_bagis    FOREIGN KEY (bagis_id) REFERENCES bagis(bagis_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_teslimat_gonullu  FOREIGN KEY (gonullu_id) REFERENCES gonullu(gonullu_id)
        ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT ck_teslimat_miktar   CHECK (miktar > 0)
) ENGINE=InnoDB;


-- =====================================================================
--  TRIGGER'LAR  (CHECK ile yazilamayan is kurallari)
-- =====================================================================
DELIMITER $$

-- Bagis eklenirken kalan_miktar verilmezse miktar'a esitlenir
CREATE TRIGGER trg_bagis_kalan_varsayilan
BEFORE INSERT ON bagis
FOR EACH ROW
BEGIN
    IF NEW.kalan_miktar IS NULL THEN
        SET NEW.kalan_miktar = NEW.miktar;
    END IF;
END$$

-- Toplanma alani kapasitesi doluysa yeni afetzede kaydedilemez
CREATE TRIGGER trg_afetzede_kapasite_ekle
BEFORE INSERT ON afetzede
FOR EACH ROW
BEGIN
    DECLARE v_mevcut INT;
    DECLARE v_kapasite INT;
    DECLARE v_durum VARCHAR(10);

    SELECT kapasite, durum INTO v_kapasite, v_durum
    FROM toplanma_alani WHERE alan_id = NEW.alan_id;

    SELECT COUNT(*) INTO v_mevcut
    FROM afetzede WHERE alan_id = NEW.alan_id;

    IF v_durum = 'KAPALI' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Bu toplanma alani kapali, kayit yapilamaz.';
    END IF;

    IF v_mevcut >= v_kapasite THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Toplanma alani kapasitesi dolu!';
    END IF;
END$$

-- Afetzede baska alana tasinirken de kapasite kontrol edilir
CREATE TRIGGER trg_afetzede_kapasite_guncelle
BEFORE UPDATE ON afetzede
FOR EACH ROW
BEGIN
    DECLARE v_mevcut INT;
    DECLARE v_kapasite INT;

    IF NEW.alan_id <> OLD.alan_id THEN
        SELECT kapasite INTO v_kapasite
        FROM toplanma_alani WHERE alan_id = NEW.alan_id;

        SELECT COUNT(*) INTO v_mevcut
        FROM afetzede WHERE alan_id = NEW.alan_id;

        IF v_mevcut >= v_kapasite THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Hedef toplanma alaninin kapasitesi dolu!';
        END IF;
    END IF;
END$$

DELIMITER ;

-- Kontrol: 12 tablo olusmali
SHOW TABLES;

-- =====================================================================
--  AfetNet - 05_prosedurler.sql : Stored procedure'lar
--  (hocanin isteri: en az 2 stored procedure -> burada 5 tane)
--  Not: 03_fonksiyonlar.sql ve 04_viewler.sql once calistirilmis olmali.
-- =====================================================================
--  1) sp_talep_eslestir     : bir talebi stoktaki bagislarla eslestirir
--                             (TRANSACTION + CURSOR + hata olursa ROLLBACK)
--  2) sp_toplu_eslestir     : en acil N talebi sirayla eslestirir
--  3) sp_gonullu_gorev_ata  : uzmanligi uyan, en az yuklu gonulluye gorev verir
--  4) sp_afetzede_kaydet    : kayit yapar; alan doluysa ayni ilcede bos alan onerir
--  5) sp_teslimat_tamamla   : gonullu teslimati "teslim edildi" yapar
-- =====================================================================
USE afetnet;

DROP PROCEDURE IF EXISTS sp_talep_eslestir;
DROP PROCEDURE IF EXISTS sp_toplu_eslestir;
DROP PROCEDURE IF EXISTS sp_gonullu_gorev_ata;
DROP PROCEDURE IF EXISTS sp_afetzede_kaydet;
DROP PROCEDURE IF EXISTS sp_teslimat_tamamla;

DELIMITER $$

-- ---------------------------------------------------------------------
-- 1) TALEP ESLESTIRME
--    - Talebin eksik miktari kadar, ayni urunden kalan bagislar kullanilir.
--    - FEFO: son kullanma tarihi en yakin olan bagis once kullanilir,
--      tarihi gecmis bagis asla verilmez.
--    - Her parca icin teslimat kaydi acilir, bagis.kalan_miktar duser,
--      talep.karsilanan_miktar ve durum guncellenir.
--    - Hepsi tek TRANSACTION; herhangi bir hatada ROLLBACK.
--    - SELECT ... FOR UPDATE: ayni anda iki kisi ayni bagisi veremez.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_talep_eslestir(
    IN  p_talep_id INT UNSIGNED,
    OUT p_verilen  INT
)
BEGIN
    DECLARE v_urun_id  INT UNSIGNED;
    DECLARE v_eksik    INT;
    DECLARE v_durum    VARCHAR(15);
    DECLARE v_bagis_id INT UNSIGNED;
    DECLARE v_kalan    INT;
    DECLARE v_ver      INT;
    DECLARE v_bitti    BOOLEAN DEFAULT FALSE;

    DECLARE cur_bagis CURSOR FOR
        SELECT bagis_id, kalan_miktar
          FROM bagis
         WHERE urun_id = v_urun_id
           AND kalan_miktar > 0
           AND (son_kullanma_tarihi IS NULL OR son_kullanma_tarihi >= CURDATE())
         ORDER BY son_kullanma_tarihi IS NULL,   -- tarihi olanlar once
                  son_kullanma_tarihi,           -- en yakin SKT once (FEFO)
                  bagis_tarihi
           FOR UPDATE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_bitti = TRUE;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SET p_verilen = 0;

    START TRANSACTION;

    SELECT urun_id, miktar - karsilanan_miktar, durum
      INTO v_urun_id, v_eksik, v_durum
      FROM ihtiyac_talebi
     WHERE talep_id = p_talep_id
       FOR UPDATE;

    IF v_urun_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Talep bulunamadi.';
    END IF;

    IF v_durum NOT IN ('BEKLIYOR', 'KISMI') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Sadece BEKLIYOR veya KISMI durumdaki talepler eslestirilebilir.';
    END IF;

    SET v_bitti = FALSE;
    OPEN cur_bagis;

    dongu: LOOP
        IF v_eksik <= 0 THEN
            LEAVE dongu;
        END IF;

        FETCH cur_bagis INTO v_bagis_id, v_kalan;
        IF v_bitti THEN
            LEAVE dongu;
        END IF;

        SET v_ver = LEAST(v_kalan, v_eksik);

        INSERT INTO teslimat (talep_id, bagis_id, miktar, durum)
        VALUES (p_talep_id, v_bagis_id, v_ver, 'YOLDA');

        UPDATE bagis
           SET kalan_miktar = kalan_miktar - v_ver
         WHERE bagis_id = v_bagis_id;

        SET v_eksik    = v_eksik - v_ver;
        SET p_verilen  = p_verilen + v_ver;
    END LOOP;

    CLOSE cur_bagis;

    -- Not: MySQL UPDATE'te SET soldan saga islenir; durum hesaplanirken
    -- karsilanan_miktar'in YENI degeri kullanilir.
    UPDATE ihtiyac_talebi
       SET karsilanan_miktar = karsilanan_miktar + p_verilen,
           durum = CASE
                       WHEN karsilanan_miktar >= miktar THEN 'KARSILANDI'
                       WHEN karsilanan_miktar > 0       THEN 'KISMI'
                       ELSE durum
                   END
     WHERE talep_id = p_talep_id;

    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 2) TOPLU ESLESTIRME : en acil p_adet talebi aciliyet sirasina gore isler
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_toplu_eslestir(
    IN  p_adet            INT,
    OUT p_islenen_talep   INT,
    OUT p_karsilanan      INT,
    OUT p_toplam_verilen  INT
)
BEGIN
    DECLARE v_talep_id INT UNSIGNED;
    DECLARE v_verilen  INT;
    DECLARE v_bitti    BOOLEAN DEFAULT FALSE;

    DECLARE cur_talep CURSOR FOR
        SELECT talep_id
          FROM v_acil_bekleyen_talepler
         ORDER BY aciliyet_skoru DESC, bekleme_saat DESC
         LIMIT p_adet;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_bitti = TRUE;

    SET p_islenen_talep = 0, p_karsilanan = 0, p_toplam_verilen = 0;

    OPEN cur_talep;
    dongu: LOOP
        FETCH cur_talep INTO v_talep_id;
        IF v_bitti THEN
            LEAVE dongu;
        END IF;

        CALL sp_talep_eslestir(v_talep_id, v_verilen);
        SET v_bitti = FALSE;   -- ic prosedurdeki NOT FOUND bu bayragi etkilemesin

        SET p_islenen_talep  = p_islenen_talep + 1;
        SET p_toplam_verilen = p_toplam_verilen + v_verilen;
        IF v_verilen > 0 THEN
            SET p_karsilanan = p_karsilanan + 1;
        END IF;
    END LOOP;
    CLOSE cur_talep;
END$$

-- ---------------------------------------------------------------------
-- 3) GONULLU GOREV ATAMA
--    Gorev turu -> gereken uzmanlik. Saglik, arama-kurtarma ve psikososyal
--    gorevlere SADECE o uzmanliktaki gonullu atanir; diger gorevlerde
--    uzman yoksa GENEL gonullu atanabilir. Aktif gorevi en az olan secilir.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_gonullu_gorev_ata(
    IN  p_alan_id     INT UNSIGNED,
    IN  p_gorev_turu  VARCHAR(20),
    OUT p_gonullu_id  INT UNSIGNED,
    OUT p_gorev_id    INT UNSIGNED
)
BEGIN
    DECLARE v_uzmanlik   VARCHAR(20);
    DECLARE v_alan_durum VARCHAR(10);
    DECLARE v_genel_olur BOOLEAN;

    SET p_gonullu_id = NULL, p_gorev_id = NULL;

    SELECT durum INTO v_alan_durum
      FROM toplanma_alani WHERE alan_id = p_alan_id;

    IF v_alan_durum IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Toplanma alani bulunamadi.';
    ELSEIF v_alan_durum = 'KAPALI' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Kapali alana gorev atanamaz.';
    END IF;

    SET v_uzmanlik = CASE p_gorev_turu
        WHEN 'SAGLIK'         THEN 'SAGLIK'
        WHEN 'ARAMA_KURTARMA' THEN 'ARAMA_KURTARMA'
        WHEN 'PSIKOSOSYAL'    THEN 'PSIKOLOG'
        WHEN 'LOJISTIK'       THEN 'SOFOR'
        WHEN 'YEMEK'          THEN 'ASCI'
        WHEN 'DAGITIM'        THEN 'GENEL'
        ELSE NULL END;

    IF v_uzmanlik IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Gecersiz gorev turu.';
    END IF;

    SET v_genel_olur = p_gorev_turu IN ('DAGITIM', 'YEMEK', 'LOJISTIK');

    SELECT g.gonullu_id INTO p_gonullu_id
      FROM gonullu g
      LEFT JOIN gorev gr
             ON gr.gonullu_id = g.gonullu_id
            AND gr.durum IN ('ATANDI', 'DEVAM')
     WHERE g.aktif = TRUE
       AND (g.uzmanlik = v_uzmanlik OR (v_genel_olur AND g.uzmanlik = 'GENEL'))
     GROUP BY g.gonullu_id, g.uzmanlik
     ORDER BY (g.uzmanlik = v_uzmanlik) DESC,   -- once gercek uzman
              COUNT(gr.gorev_id) ASC,           -- sonra en az yuklu
              g.gonullu_id
     LIMIT 1;

    IF p_gonullu_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Uygun aktif gonullu bulunamadi.';
    END IF;

    INSERT INTO gorev (gonullu_id, alan_id, gorev_turu, durum)
    VALUES (p_gonullu_id, p_alan_id, p_gorev_turu, 'ATANDI');

    SET p_gorev_id = LAST_INSERT_ID();
END$$

-- ---------------------------------------------------------------------
-- 4) AFETZEDE KAYIT
--    Secilen alan dolu/kapaliysa AYNI ILCEDE en bos alani bulur ve oraya
--    kaydeder. Ilcede de yer yoksa hata verir. (Trigger ayrica korur.)
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_afetzede_kaydet(
    IN  p_tc          CHAR(11),
    IN  p_ad          VARCHAR(50),
    IN  p_soyad       VARCHAR(50),
    IN  p_dogum       DATE,
    IN  p_cinsiyet    CHAR(1),
    IN  p_telefon     VARCHAR(15),
    IN  p_ozel_durum  VARCHAR(20),
    IN  p_alan_id     INT UNSIGNED,
    OUT p_afetzede_id INT UNSIGNED,
    OUT p_mesaj       VARCHAR(255)
)
BEGIN
    DECLARE v_hedef_alan INT UNSIGNED;
    DECLARE v_ilce_id    INT UNSIGNED;
    DECLARE v_alan_adi   VARCHAR(100);

    SET p_afetzede_id = NULL;

    IF EXISTS (SELECT 1 FROM afetzede WHERE tc_kimlik = p_tc) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu TC kimlik numarasi zaten kayitli.';
    END IF;

    SELECT ilce_id INTO v_ilce_id FROM toplanma_alani WHERE alan_id = p_alan_id;
    IF v_ilce_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Toplanma alani bulunamadi.';
    END IF;

    -- Istenen alanda yer var mi?
    SELECT ta.alan_id INTO v_hedef_alan
      FROM toplanma_alani ta
     WHERE ta.alan_id = p_alan_id
       AND ta.durum <> 'KAPALI'
       AND ta.kapasite > (SELECT COUNT(*) FROM afetzede a WHERE a.alan_id = ta.alan_id);

    -- Yoksa ayni ilcedeki en bos alan
    IF v_hedef_alan IS NULL THEN
        SELECT ta.alan_id INTO v_hedef_alan
          FROM toplanma_alani ta
         WHERE ta.ilce_id = v_ilce_id
           AND ta.durum <> 'KAPALI'
           AND ta.kapasite > (SELECT COUNT(*) FROM afetzede a WHERE a.alan_id = ta.alan_id)
         ORDER BY fn_alan_doluluk_orani(ta.alan_id) ASC
         LIMIT 1;

        IF v_hedef_alan IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Ilcedeki tum toplanma alanlari dolu veya kapali.';
        END IF;
    END IF;

    INSERT INTO afetzede (tc_kimlik, ad, soyad, dogum_tarihi, cinsiyet,
                          telefon, ozel_durum, alan_id)
    VALUES (p_tc, p_ad, p_soyad, p_dogum, p_cinsiyet,
            p_telefon, COALESCE(p_ozel_durum, 'YOK'), v_hedef_alan);

    SET p_afetzede_id = LAST_INSERT_ID();

    SELECT alan_adi INTO v_alan_adi FROM toplanma_alani WHERE alan_id = v_hedef_alan;

    IF v_hedef_alan = p_alan_id THEN
        SET p_mesaj = CONCAT('Kayit yapildi: ', v_alan_adi);
    ELSE
        SET p_mesaj = CONCAT('Secilen alan dolu. Kisi ayni ilcedeki ', v_alan_adi,
                             ' alanina yonlendirildi.');
    END IF;
END$$

-- ---------------------------------------------------------------------
-- 5) TESLIMAT TAMAMLAMA (gonullu ekranindaki "Teslim edildi" butonu)
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_teslimat_tamamla(
    IN p_teslimat_id INT UNSIGNED,
    IN p_gonullu_id  INT UNSIGNED
)
BEGIN
    DECLARE v_durum VARCHAR(15);

    SELECT durum INTO v_durum FROM teslimat WHERE teslimat_id = p_teslimat_id;

    IF v_durum IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Teslimat bulunamadi.';
    ELSEIF v_durum <> 'YOLDA' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu teslimat zaten tamamlanmis veya iptal edilmis.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM gonullu WHERE gonullu_id = p_gonullu_id AND aktif = TRUE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Gonullu bulunamadi veya aktif degil.';
    END IF;

    UPDATE teslimat
       SET durum = 'TESLIM_EDILDI',
           gonullu_id = p_gonullu_id,
           teslimat_tarihi = NOW()
     WHERE teslimat_id = p_teslimat_id;
END$$

DELIMITER ;

-- =====================================================================
--  TEST / DEMO  (sunumda da bu sirayla gosterilebilir)
-- =====================================================================

-- (a) En acil 5 talep
SELECT talep_id, aciliyet_skoru, urun_adi, eksik_miktar, durum
  FROM v_acil_bekleyen_talepler
 ORDER BY aciliyet_skoru DESC, bekleme_saat DESC
 LIMIT 5;

-- (b) En acil tek talebi eslestir
SET @talep := (SELECT talep_id FROM v_acil_bekleyen_talepler
                ORDER BY aciliyet_skoru DESC, bekleme_saat DESC LIMIT 1);
CALL sp_talep_eslestir(@talep, @verilen);
SELECT @talep AS talep_id, @verilen AS verilen_miktar;
SELECT talep_id, miktar, karsilanan_miktar, durum FROM ihtiyac_talebi WHERE talep_id = @talep;
SELECT * FROM teslimat WHERE talep_id = @talep ORDER BY teslimat_id DESC;

-- (c) Sonraki en acil 20 talebi toplu eslestir
CALL sp_toplu_eslestir(20, @islenen, @karsilanan, @toplam);
SELECT @islenen AS islenen_talep, @karsilanan AS eslesen_talep, @toplam AS toplam_verilen;

-- (d) Gorev atama: 1 numarali alana saglik gorevi
CALL sp_gonullu_gorev_ata(1, 'SAGLIK', @gonullu, @gorev);
SELECT @gonullu AS atanan_gonullu, @gorev AS gorev_id;

-- (e) Dolu bir alana kayit denemesi -> ayni ilcede bos alana yonlendirilir
SET @dolu_alan := (SELECT alan_id FROM v_alan_doluluk
                    WHERE doluluk_durumu = 'DOLU' LIMIT 1);
SET @deneme_tc := CONCAT('1', LPAD(FLOOR(RAND() * 10000000000), 10, '0'));  -- her calistirmada farkli TC
CALL sp_afetzede_kaydet(@deneme_tc, 'Deneme', 'Kisi', '1950-05-05', 'K',
                        '05551234567', 'KRONIK_HASTA', @dolu_alan, @yeni_id, @mesaj);
SELECT @yeni_id AS yeni_afetzede_id, @mesaj AS mesaj;

-- (f) Yoldaki bir teslimati tamamla
SET @tes := (SELECT MIN(teslimat_id) FROM teslimat WHERE durum = 'YOLDA');
CALL sp_teslimat_tamamla(@tes, 1);
SELECT teslimat_id, durum, gonullu_id FROM teslimat WHERE teslimat_id = @tes;
